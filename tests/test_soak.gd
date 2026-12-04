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


# ------------------------------------------------------------------ party
func _party_invariants(c: GameController, label: String) -> void:
	var s := c.state
	var b := s.board
	var n := s.players()
	for i in b.count():
		check(b.owner[i] >= 0 and b.owner[i] <= n, "%s owner range" % label)
		check(b.shield[i] == 0 or b.owner[i] != 0, "%s shield only on a symbol" % label)
		check(b.frozen_by[i] >= 0 and b.frozen_by[i] <= n, "%s freezer range" % label)
		check(not Obstacles.blocks(b.cell_kind[i]) or b.owner[i] == 0, "%s nothing stands on a blocking obstacle" % label)
		check(b.zone[i] >= 0, "%s zone countdown" % label)
	for cell in s.hidden:
		check(b.owner[cell] == 0, "%s hidden thing under a symbol" % label)
		check(not Obstacles.blocks(b.cell_kind[cell]), "%s hidden thing under a blocking obstacle" % label)
	if not s.is_over():
		check(s.turn.current >= 1 and s.turn.current <= n and not s.is_out(s.turn.current), "%s current seat" % label)
	check(SpawnDirector.active_items(s) <= s.config.item_limit(), "%s item limit" % label)
	check(SpawnDirector.active_obstacles(s) <= s.config.obstacle_limit() + 1, "%s obstacle limit" % label)
	for p in s.seats():
		check(s.inventories[p].size() <= ItemTypes.MAX_INVENTORY, "%s inventory cap" % label)
		check(s.energy[p] >= 0 and s.energy[p] <= GameConfig.MAX_ENERGY, "%s energy range" % label)
		check(s.hp[p] >= 0 and s.hp[p] <= s.config.max_hp, "%s hp range" % label)
	var view := c.public_view()
	for k in view:
		check(not (str(k).begins_with("hidden") or str(k).begins_with("spawn") or str(k).begins_with("rng")),
				"%s public view leaks %s" % [label, k])


func test_party_ai_soak() -> void:
	var long := "soak" in OS.get_cmdline_user_args()
	var n := 240 if long else 36
	var finished := 0
	var reasons := {}
	var actions := 0
	var t0 := Time.get_ticks_msec()
	for m in n:
		var preset: String = RuleSet.BUILTIN[m % RuleSet.BUILTIN.size()]
		var r := RuleSet.builtin(preset)
		var cfg := r.config
		var players := 2 + (m * 5) % 7
		cfg.players = players
		# mostly the recommended board; every 12th match the full 8-player 20x20
		var size := GameConfig.recommended_size(players)
		if m % 12 == 11:
			cfg.players = 8
			size = 20
		elif not long and size > 10:
			size = 10
		cfg.board_size = size
		cfg.win_length = GameConfig.recommended_win(size)
		if cfg.validate() != "":
			cfg.board_size = GameConfig.recommended_size(cfg.players)
		cfg.obstacles_enabled = m % 3 != 0
		cfg.seed_value = 4000 + m
		check(cfg.validate() == "", "soak %d config valid: %s" % [m, cfg.validate()])
		var c := GameController.new(cfg)
		var ais := {}
		for p in range(1, cfg.players + 1):
			ais[p] = PartyAI.new([PartyAI.Level.EASY, PartyAI.Level.NORMAL, PartyAI.Level.HARD][(m + p) % 3], m * 16 + p)
		var guard := cfg.cell_count() * 6 + 20
		var steps := 0
		while not c.state.is_over() and steps < guard:
			steps += 1
			var me := c.current_player()
			var act: Dictionary = ais[me].choose_action(c.public_view())
			if int(act["item"]) >= 0:
				var ri := c.use_item(int(act["item"]), act["targets"])
				check(ri["ok"], "party soak %d (%s): AI item legal (%s)" % [m, preset, ri["error"]])
				_party_invariants(c, "party %d item" % m)
				if c.state.is_over() or c.current_player() != me:
					continue
			var rp := c.place(int(act["cell"]))
			check(rp["ok"], "party soak %d (%s): AI placement legal (%s)" % [m, preset, rp["error"]])
			if not rp["ok"]:
				break
			actions += 1
			if steps % 3 == 0 or cfg.board_size <= 10:
				_party_invariants(c, "party %d step %d" % [m, steps])
		check(c.state.is_over(), "party soak %d (%s, %dp %dx%d) terminates" % [m, preset, cfg.players, cfg.board_size, cfg.board_size])
		if c.state.is_over():
			finished += 1
			reasons[c.state.end_reason] = int(reasons.get(c.state.end_reason, 0)) + 1
			var ranked: Array = c.state.ranking.duplicate()
			ranked.sort()
			eq(ranked, c.state.seats(), "party soak %d ranks every seat exactly once" % m)
	eq(finished, n, "every party soak match terminated")
	check(reasons.get("line", 0) > 0, "lines get made: %s" % str(reasons))
	print("    party soak: %d matches, %d actions, endings %s (%.1fs)" % [n, actions, str(reasons),
			(Time.get_ticks_msec() - t0) / 1000.0])
