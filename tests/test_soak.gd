extends "res://tests/test_case.gd"
## Seeded AI-vs-AI soak: thousands of actions checking game invariants.
## Default: ~150 matches. Run the long version with:  godot --headless --path . --script res://tests/run_tests.gd -- soak

const I := ItemTypes.Item


func _soak_count() -> int:
	return 1200 if "soak" in OS.get_cmdline_user_args() else 150


func _invariants(c: GameController, label: String) -> void:
	var s := c.state
	var b := s.board
	for i in b.count():
		check(b.owner[i] >= 0 and b.owner[i] <= 2, "%s owner range" % label)
		check(b.shield[i] == 0 or b.owner[i] != 0, "%s shield only on a symbol" % label)
	for cell in s.hidden:
		check(b.owner[cell] == 0, "%s hidden item under a symbol (chain guard)" % label)
		check(s.hidden[cell] != I.NONE, "%s real hidden item" % label)
	check(s.turn.current == 1 or s.turn.current == 2, "%s current player" % label)
	check(s.turn.extra_moves >= 0 and s.turn.extra_moves <= TurnManager.MAX_EXTRA, "%s extra bank" % label)
	for p in [1, 2]:
		check(s.inventories[p].size() <= ItemTypes.MAX_INVENTORY, "%s inventory cap" % label)
		check(s.energy[p] >= 0 and s.energy[p] <= GameConfig.MAX_ENERGY, "%s energy range" % label)
		check(s.hp[p] >= 0 and s.hp[p] <= s.config.max_hp, "%s hp range" % label)
		for it in s.inventories[p]:
			check(ItemTypes.is_inventory(it), "%s only inventory items are carried" % label)


func test_ai_vs_ai_soak() -> void:
	var cfgs := [GameConfig.classic(), GameConfig.advanced(4, 3), GameConfig.advanced(5, 4),
		GameConfig.advanced(6, 5), GameConfig.advanced(7, 3), GameConfig.battle(5, 4),
		GameConfig.battle(6, 4), GameConfig.battle(7, 5), GameConfig.battle(4, 3, false, true),
		GameConfig.battle(5, 5, true, false)]
	var n := _soak_count()
	var finished := 0
	var wins := {0: 0, 1: 0, 2: 0}
	var total_actions := 0
	for m in n:
		if n > 200 and m % 100 == 0:
			print("    soak progress %d/%d" % [m, n])
		var cfg: GameConfig = GameConfig.from_dict(cfgs[m % cfgs.size()].to_dict())
		cfg.seed_value = 1000 + m
		cfg.items_level = m % 3
		cfg.demon_level = (m / 3) % 3
		var c := GameController.new(cfg)
		var levels := [AIPlayer.Level.EASY, AIPlayer.Level.NORMAL]
		var ais := {1: AIPlayer.new(levels[m % 2], m * 2 + 1), 2: AIPlayer.new(levels[(m / 2) % 2], m * 2 + 2)}
		var limit := cfg.cell_count() * 4 + 8
		var steps := 0
		var seen_view_hash := 0
		while not c.state.is_over() and steps < limit * 3:
			steps += 1
			var act: Dictionary = ais[c.state.turn.current].choose_action(c.public_view())
			if act["item"] >= 0:
				var ri := c.use_item(act["item"], act["targets"])
				check(ri["ok"], "soak %d: AI item must be legal (%s)" % [m, ri["error"]])
				_invariants(c, "soak %d after item" % m)
				if c.state.is_over():
					break
			var rp := c.place(act["cell"])
			check(rp["ok"], "soak %d: AI placement must be legal (%s)" % [m, rp["error"]])
			if not rp["ok"]:
				break
			total_actions += 1
			_invariants(c, "soak %d step %d" % [m, steps])
		check(c.state.is_over(), "soak %d terminates" % m)
		if c.state.is_over():
			finished += 1
			wins[c.state.winner] = int(wins[c.state.winner]) + 1
			check(c.state.action_count <= cfg.cell_count() * 4, "soak %d respects the action cap" % m)
	eq(finished, n, "every soak match terminated")
	check(total_actions > n * 4, "soak played real games (%d actions)" % total_actions)
	check(wins[1] > 0 and wins[2] > 0, "both sides win sometimes: %s" % str(wins))
	print("    soak: %d matches, %d actions, results %s" % [n, total_actions, str(wins)])


func test_item_effects_never_create_wins_for_nobody() -> void:
	# Random legal play (no AI): the match must always end with a clear status.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for m in 60:
		var cfg := GameConfig.battle(5, 4, m % 2 == 0, true)
		cfg.seed_value = 500 + m
		var c := GameController.new(cfg)
		var guard := 0
		while not c.state.is_over() and guard < 300:
			guard += 1
			var inv: Array = c.state.inventories[c.state.turn.current]
			if not inv.is_empty() and rng.randf() < 0.5:
				var slot := rng.randi_range(0, inv.size() - 1)
				var item: int = inv[slot]
				var targets: Array = []
				var picked: Array = []
				for k in ItemTypes.target_count(item):
					var vt := c.valid_targets(item, picked)
					if vt.is_empty():
						break
					var t: int = vt[rng.randi_range(0, vt.size() - 1)]
					targets.append(t)
					picked.append(t)
				var r := c.use_item(slot, targets)
				if r["ok"] == false and targets.size() == ItemTypes.target_count(item):
					check(r["error"] == "Not enough energy.", "only energy may refuse a valid target: %s" % r["error"])
			if c.state.is_over():
				break
			var legal := c.legal_cells()
			if legal.is_empty():
				break
			check(c.place(legal[rng.randi_range(0, legal.size() - 1)])["ok"], "random legal move accepted")
			_invariants(c, "random %d" % m)
		check(c.state.is_over(), "random game %d ended" % m)
