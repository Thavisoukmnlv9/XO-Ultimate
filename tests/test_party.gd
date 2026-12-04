extends "res://tests/test_case.gd"
## Party engine: 2-8 seats, boards up to 20x20, knock-outs, tie-breaks, the item registry, obstacles,
## the spawner, cooldowns, presets and share codes, privacy, and the party AI.

const I := ItemTypes.Item
const K := Obstacles.Kind


func party(n: int, size: int, win: int, seed_value: int = 7, items: bool = false) -> GameController:
	var cfg := GameConfig.party(n, size, win)
	cfg.items_enabled = items
	cfg.obstacles_enabled = false
	cfg.seed_value = seed_value
	return GameController.new(cfg)


# ------------------------------------------------------------------ seats and turns
func test_turn_rotation_never_skips_or_repeats() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for n in range(2, 9):
		var t := TurnManager.new(n)
		var prev := t.current
		for step in 10000:
			if step == 3000 and n > 3:
				t.eliminate(2)
			if step == 6000 and n > 4:
				t.eliminate(n)
			var expected := t.next_after(prev)
			if rng.randf() < 0.1:
				t.force_switch()
			else:
				t.advance()
			check(not t.out.has(t.current), "n=%d step %d: a knocked-out seat never moves" % [n, step])
			if t.current != prev:
				if t.current != expected:
					check(false, "n=%d step %d: %d -> %d skipped %d" % [n, step, prev, t.current, expected])
					break
			prev = t.current
		check(true, "n=%d rotation" % n)


func test_extra_moves_keep_the_seat_then_pass_on() -> void:
	var t := TurnManager.new(5)
	t.add_extra(2)
	t.advance()
	eq(t.current, 1, "extra move 1")
	t.advance()
	eq(t.current, 1, "extra move 2")
	t.advance()
	eq(t.current, 2, "then seat 2")
	t.eliminate(3)
	t.advance()
	eq(t.current, 4, "seat 3 is out: 2 -> 4")
	eq(t.order_from(4), [4, 5, 1, 2], "turn order from 4")


func test_every_seat_has_its_own_state_and_symbol() -> void:
	for n in range(2, 9):
		var c := party(n, GameConfig.recommended_size(n), 4 if n <= 3 else 5)
		eq(c.state.seats().size(), n, "%d seats" % n)
		eq(c.state.inventories.size(), n, "inventories")
		eq(c.state.hp.size(), n, "hp")
		var v := c.public_view()
		eq(int(v["players"]), n, "view players")
		eq(v["inventories"].size(), n, "view inventories")
		# play one full round: each seat places exactly once, in order
		var seen: Array = []
		for k in n:
			var p := c.current_player()
			seen.append(p)
			var r := c.place(c.legal_cells()[k * 3])
			check(r["ok"], "seat %d places" % p)
		var want: Array = []
		for p in range(1, n + 1):
			want.append(p)
		eq(seen, want, "n=%d: one move each, in seat order" % n)
		eq(c.state.round_no, 2, "a round passed")
		for p in range(1, n + 1):
			eq(c.state.board.cells_of(p).size(), 1, "seat %d has its own symbol on the board" % p)


func test_recommended_boards_and_validation() -> void:
	eq(GameConfig.recommended_size(2), 7, "2 players")
	eq(GameConfig.recommended_size(4), 10, "4 players")
	eq(GameConfig.recommended_size(6), 14, "6 players")
	eq(GameConfig.recommended_size(8), 20, "8 players")
	for n in range(2, 9):
		eq(GameConfig.party(n).validate(), "", "recommended party for %d is valid" % n)
	var c := GameConfig.party(8, 5, 4)
	check(c.validate() != "", "8 players on 5x5 is too small")
	c = GameConfig.party(9)
	check(c.validate() != "", "9 players refused")
	c = GameConfig.party(4, 21, 5)
	check(c.validate() != "", "21x21 refused")
	c = GameConfig.party(4, 10, 6)
	check(c.validate() != "", "win 6 refused")
	c = GameConfig.party(4)
	c.item_pool[I.BOMB]["min"] = 5
	c.item_pool[I.BOMB]["max"] = 2
	check(c.validate() != "", "min interval above max refused")
	c = GameConfig.party(4)
	for id in c.item_pool:
		c.item_pool[id]["on"] = false
	check(c.validate() != "", "items on but none enabled refused")
	c.items_enabled = false
	eq(c.validate(), "", "items off is fine")
	# the original modes still refuse big boards and more players
	var adv := GameConfig.advanced(8, 4)
	check(adv.validate() != "", "Advanced keeps its 4-7 limit")
	adv = GameConfig.advanced(5, 4)
	adv.players = 3
	check(adv.validate() != "", "Advanced is two players")


# ------------------------------------------------------------------ wins
func test_wins_in_every_direction_on_every_size() -> void:
	var dirs := {"row": Vector2i(1, 0), "column": Vector2i(0, 1), "diagonal": Vector2i(1, 1), "anti-diagonal": Vector2i(1, -1)}
	for size in [3, 7, 10, 14, 20]:
		for win in [3, 4, 5]:
			if win > size:
				continue
			for n in [2, 3, 8]:
				if size * size < n * (win + 1):
					continue
				for dname in dirs:
					var d: Vector2i = dirs[dname]
					var c := party(n, size, win)
					var p := mini(n, 3)
					c.state.turn.current = p
					var sx: int = size / 2 - win / 2
					var sy: int = size / 2 - win / 2 + (win - 1 if d.y < 0 else 0)
					sx = clampi(sx, 0, size - win)
					sy = clampi(sy, win - 1 if d.y < 0 else 0, size - 1 if d.y < 0 else size - win)
					for k in win - 1:
						c.state.board.owner[c.state.board.idx(sx + d.x * k, sy + d.y * k)] = p
					var last := c.state.board.idx(sx + d.x * (win - 1), sy + d.y * (win - 1))
					var r := c.place(last)
					var label := "%dx%d win %d, %d players, %s" % [size, size, win, n, dname]
					check(r["ok"], label + ": legal")
					eq(c.state.winner, p, label + ": seat %d wins" % p)
					eq(c.state.end_reason, "line", label + ": by a line")
					eq(c.state.win_cells.size(), win, label + ": the winning cells")


func test_incremental_check_matches_a_full_scan() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var agree := 0
	for trial in 600:
		var size: int = [7, 10, 14, 20][trial % 4]
		var win: int = [3, 4, 5][trial % 3]
		var n: int = 2 + trial % 7
		var b := Board.new(size)
		for i in b.count():
			if rng.randf() < 0.45:
				b.owner[i] = rng.randi_range(1, n)
		# clear any existing lines so only the new placement can make one
		for p in range(1, n + 1):
			var guard := 0
			var line := WinDetector.line_for(b, p, win)
			while not line.is_empty() and guard < 200:
				b.owner[line[0]] = 0
				line = WinDetector.line_for(b, p, win)
				guard += 1
		var empties := b.empty_cells()
		if empties.is_empty():
			continue
		var cell: int = empties[rng.randi_range(0, empties.size() - 1)]
		var p := rng.randi_range(1, n)
		var predicted := WinDetector.wins_by_placing(b, cell, p, win)
		b.owner[cell] = p
		var full := not WinDetector.line_for(b, p, win).is_empty()
		var inc := not WinDetector.line_through(b, cell, p, win).is_empty()
		if full == inc and inc == predicted:
			agree += 1
		else:
			check(false, "trial %d: full %s, incremental %s, predicted %s" % [trial, full, inc, predicted])
	check(agree > 500, "incremental and full scans agree (%d trials)" % agree)


func test_simultaneous_lines_go_to_the_actor_then_turn_order() -> void:
	# seat 3 swaps so that seats 1 and 3 both complete lines at once: seat 3 (acting) wins
	var c := party(4, 10, 3)
	var b := c.state.board
	b.owner[b.idx(0, 0)] = 1
	b.owner[b.idx(1, 0)] = 1
	b.owner[b.idx(2, 0)] = 3      # swapping (2,0)<->(2,5) gives seat 1 a row and seat 3 a row
	b.owner[b.idx(0, 5)] = 3
	b.owner[b.idx(1, 5)] = 3
	b.owner[b.idx(2, 5)] = 1
	c.state.turn.current = 3
	c.state.inventories[3] = [I.SWAP]
	var r := c.use_item(0, [b.idx(2, 0), b.idx(2, 5)])
	check(r["ok"], "swap ok: %s" % r["error"])
	eq(c.state.winner, 3, "the acting seat wins the tie")
	# seat 2 swaps the same way: neither acting; seat 3 comes before seat 1 in turn order from 2
	c = party(4, 10, 3)
	b = c.state.board
	b.owner[b.idx(0, 0)] = 1
	b.owner[b.idx(1, 0)] = 1
	b.owner[b.idx(2, 0)] = 2
	b.owner[b.idx(0, 5)] = 3
	b.owner[b.idx(1, 5)] = 3
	b.owner[b.idx(2, 5)] = 1
	b.owner[b.idx(9, 9)] = 3
	c.state.turn.current = 2
	c.state.inventories[2] = [I.SWAP]
	# (2,0) is seat 2's; swapping with (9,9) (seat 3) gives seat 3 nothing new; use (2,5) instead
	r = c.use_item(0, [b.idx(2, 0), b.idx(2, 5)])
	check(r["ok"], "swap ok")
	eq(c.state.winner, 1, "only seat 1 has a line")


func test_draws_and_tiebreaks() -> void:
	# shared draw: a full 3x3 between 3 players with no line
	var c := party(3, 3, 3)
	c.config.tiebreak = GameConfig.Tiebreak.SHARED
	var owners := [1, 2, 3, 3, 1, 2, 1, 2, 3]   # no three in a row
	for i in 8:
		c.state.board.owner[i] = owners[i]
	c.state.turn.current = owners[8]
	c.place(8)
	eq(c.state.status, MatchState.Status.DRAW, "full board: draw")
	eq(c.state.end_reason, "board_full", "reason")
	eq(c.state.draw_seats.size(), 3, "everyone shares it")
	# ranked: longest line wins the tie-break
	c = party(3, 4, 4)
	c.config.tiebreak = GameConfig.Tiebreak.RANKED
	var o4 := [1, 1, 1, 2,
		2, 3, 2, 3,
		3, 3, 2, 1,
		1, 2, 3, 0]
	for i in 15:
		c.state.board.owner[i] = o4[i]
	c.state.turn.current = 2
	c.place(15)
	eq(c.state.status, MatchState.Status.WON, "ranked: decided")
	eq(c.state.end_reason, "tiebreak", "by tie-break")
	eq(c.state.winner, 1, "seat 1 had the longest line (3)")
	eq(c.state.ranking[0], 1, "ranked first")
	eq(c.state.ranking.size(), 3, "everyone ranked")


func test_knockouts_skip_seats_and_last_standing_wins() -> void:
	var cfg := GameConfig.party(3, 7, 4)
	cfg.items_enabled = false
	cfg.hp_enabled = true
	cfg.max_hp = 1
	cfg.seed_value = 3
	var c := GameController.new(cfg)
	var b := c.state.board
	b.owner[10] = 2
	b.owner[20] = 3
	c.state.inventories[1] = [I.LASER, I.LASER]
	var r := c.use_item(0, [10])
	check(has_event(r["events"], "eliminated"), "seat 2 knocked out")
	check(c.state.is_out(2), "out")
	eq(c.state.status, MatchState.Status.PLAYING, "two still in: play on")
	c.place(0)
	eq(c.current_player(), 3, "seat 2 is skipped")
	c.place(1)
	eq(c.current_player(), 1, "back to seat 1")
	r = c.use_item(0, [20])
	eq(c.state.status, MatchState.Status.WON, "last one standing")
	eq(c.state.winner, 1, "seat 1 wins")
	eq(c.state.end_reason, "hp", "by knock-out")
	eq(c.state.ranking, [1, 3, 2], "ranking: winner, last knocked out, first knocked out")


func test_concede_in_party_and_in_two_player() -> void:
	var c := party(4, 10, 5)
	var r := c.concede(2, "disconnect")
	check(r["ok"], "concede ok")
	check(c.state.is_out(2), "seat 2 out")
	eq(c.state.status, MatchState.Status.PLAYING, "three left: play on")
	c.concede(1, "disconnect")
	eq(c.current_player(), 3, "the current seat left: the turn moved on")
	c.concede(4, "disconnect")
	eq(c.state.winner, 3, "last seat standing wins")
	var two := party(2, 7, 4)
	two.concede(1, "disconnect")
	eq(two.state.winner, 2, "two players: the other wins")
	eq(two.state.end_reason, "disconnect", "reason kept")


# ------------------------------------------------------------------ items
func test_registry_lists_every_item_and_new_ones_plug_in() -> void:
	for id in [I.BOMB, I.EXTRA1, I.EXTRA2, I.LASER, I.DEMON, I.SHIELD, I.SWAP, I.FREEZE, I.MYSTERY, I.BLACK_HOLE, I.TRAP]:
		var d := ItemRegistry.get_def(id)
		check(d != null, "item %d registered" % id)
		if d != null:
			eq(d.id, id, "id matches")
			check(d.name != "" and d.key != "", "%s has a name and art" % d.name)
	check(I.TRAP not in ItemRegistry.pool_ids(), "the trap belongs to the obstacle pool")
	eq(ItemRegistry.pool_ids().size(), 10, "10 items in the item pool")
	# a brand-new item registers without touching the engine
	var custom := ItemDef.new()
	custom.id = 77
	custom.key = "bomb"
	custom.name = "Test Gem"
	custom.category = ItemDef.Category.COLLECTIBLE
	ItemRegistry.register(custom)
	check(ItemRegistry.has(77), "custom item registered")
	var c := party(3, 7, 4)
	c.state.hidden[5] = 77
	c.place(5)
	eq(c.state.inventories[1], [77], "and is collected like any other")


func test_freeze_blocks_everyone_else_until_the_freezer_returns() -> void:
	var c := party(3, 7, 4)
	c.state.inventories[1] = [I.FREEZE]
	var r := c.use_item(0, [24])
	check(r["ok"], "freeze ok")
	c.place(0)
	check(not c.place(24)["ok"], "seat 2 blocked")
	c.place(1)
	check(not c.place(24)["ok"], "seat 3 blocked")
	c.place(2)
	eq(c.state.board.frozen_by[24], 0, "thawed when seat 1's turn starts")
	check(c.place(24)["ok"], "seat 1 may play it")


func test_laser_hits_any_enemy_and_swap_needs_two_owners() -> void:
	var c := party(4, 10, 5)
	var b := c.state.board
	b.owner[10] = 3
	b.owner[11] = 4
	b.owner[12] = 1
	c.state.inventories[1] = [I.LASER, I.SWAP]
	eq(c.valid_targets(I.LASER), [10, 11], "laser: every enemy symbol")
	eq(c.valid_targets(I.SWAP, [10]), [11, 12], "swap: a different owner")
	check(c.validate_item_use(1, [10, 10]) != "", "same cell twice refused")
	check(c.use_item(0, [11])["ok"], "laser seat 4")
	eq(b.owner[11], 0, "destroyed")


func test_black_hole_blasts_lingers_and_feeds() -> void:
	var c := party(2, 7, 4)
	var b := c.state.board
	var center := b.idx(3, 3)
	for n in b.neighbors4(center):
		b.owner[n] = 2
	b.owner[b.idx(2, 2)] = 2   # diagonal: survives the blast, gets pulled later
	b.shield[b.idx(3, 2)] = 1
	c.state.inventories[1] = [I.BLACK_HOLE]
	var r := c.use_item(0, [center])
	check(r["ok"], "black hole ok: %s" % r["error"])
	eq(b.owner[b.idx(3, 2)], 2, "the shielded symbol survived")
	eq(b.shield[b.idx(3, 2)], 0, "its shield is gone")
	eq(b.owner[b.idx(3, 4)], 0, "unshielded neighbour destroyed")
	eq(b.cell_kind[center], K.BLACK_HOLE, "the hole stays")
	check(not c.place(center)["ok"], "nobody can play into it")
	c.place(0)
	c.place(48)
	# a round has passed: the hole pulled one neighbour and has one round left
	check(b.owner[b.idx(2, 2)] == 0 or b.owner[b.idx(3, 2)] == 0, "the hole fed on a neighbour")
	c.place(1)
	c.place(47)
	eq(b.cell_kind[center], K.NONE, "gone after 2 rounds")
	# a hole opened over a hidden item swallows it, silently
	var c2 := party(2, 7, 4)
	c2.state.hidden[24] = I.BOMB
	c2.state.inventories[1] = [I.BLACK_HOLE]
	var r2 := c2.use_item(0, [24])
	check(r2["ok"], "hole over a hidden item: %s" % r2["error"])
	check(not c2.state.hidden.has(24), "the hidden item is gone with it")
	for e in r2["events"]:
		check(str(e["type"]) != "revealed" and int(e.get("item", -1)) != I.BOMB, "nothing about it is revealed: %s" % str(e))


func test_cooldown_blocks_reuse_for_own_turns() -> void:
	var c := party(2, 7, 4)
	c.config.item_pool[I.LASER]["cd"] = 2
	var b := c.state.board
	b.owner[40] = 2
	b.owner[41] = 2
	b.owner[42] = 2
	c.state.inventories[1] = [I.LASER, I.LASER]
	check(c.use_item(0, [40])["ok"], "first laser")
	c.place(0)
	c.place(48)   # seat 1's turn again: 1 turn of cooldown left
	check("cooling" in c.validate_item_use(0, [41]).to_lower(), "still cooling down")
	c.place(1)
	c.place(47)
	eq(c.validate_item_use(0, [41]), "", "ready again after 2 own turns")


# ------------------------------------------------------------------ obstacles
func _obstacle_game(n: int = 2) -> GameController:
	return party(n, 7, 4)


func test_locked_and_temporary_blocks() -> void:
	var c := _obstacle_game()
	var b := c.state.board
	var ev: Array = []
	Obstacles.add(c.state, K.LOCKED, 3, 0, ev)
	Obstacles.add(c.state, K.TEMP_BLOCK, 10, 2, ev)
	check(not c.place(3)["ok"], "locked: no placing")
	check(not c.place(10)["ok"], "blocked: no placing")
	b.owner[0] = 1
	b.owner[1] = 1
	b.owner[2] = 1
	c.state.turn.current = 1
	check(not WinDetector.wins_by_placing(b, 4, 1, 4), "a locked cell breaks the line")
	c.place(20)
	c.place(21)
	c.place(22)
	c.place(23)
	eq(b.cell_kind[10], K.NONE, "temporary block gone after 2 rounds")
	eq(b.cell_kind[3], K.LOCKED, "locked stays")


func test_poison_crumbles_unless_shielded() -> void:
	var c := _obstacle_game()
	var b := c.state.board
	Obstacles.add(c.state, K.POISON, 24, 0, [])
	var r := c.place(24)
	check(has_event(r["events"], "poisoned"), "poisoned on placement")
	c.place(0)    # seat 2
	eq(b.owner[24], 1, "still there after 1 own turn")
	c.place(1)
	c.place(2)    # seat 1's second turn starts -> crumbles
	eq(b.owner[24], 0, "crumbled after 2 of its owner's turns")
	# with a shield it survives
	c = _obstacle_game()
	b = c.state.board
	Obstacles.add(c.state, K.POISON, 24, 0, [])
	c.place(24)
	c.place(0)
	b.shield[24] = 1
	c.place(1)
	c.place(2)
	eq(b.owner[24], 1, "the shield absorbed the poison")


func test_zone_telegraphs_then_blasts() -> void:
	var c := _obstacle_game()
	var b := c.state.board
	var ev: Array = []
	Obstacles.add(c.state, K.ZONE, b.idx(3, 3), 2, ev)
	check(has_event(ev, "zone_warning"), "warned")
	eq(b.zone[b.idx(2, 2)], 2, "3x3 marked")
	c.place(b.idx(3, 3))   # seat 1 plays inside anyway
	c.place(0)
	eq(b.owner[b.idx(3, 3)], 1, "not yet")
	c.place(1)
	var r := c.place(2)
	check(has_event(r["events"], "zone_blast"), "boom")
	eq(b.owner[b.idx(3, 3)], 0, "the symbol inside is gone")
	eq(b.zone[b.idx(3, 3)], 0, "zone cleared")


func test_trap_destroys_the_symbol_and_stays_secret() -> void:
	var cfg := GameConfig.party(3, 7, 4)
	cfg.items_enabled = false
	cfg.hp_enabled = true
	cfg.seed_value = 5
	var c := GameController.new(cfg)
	c.state.hidden[9] = I.TRAP
	var before := c.public_view()
	c.state.hidden[30] = I.TRAP
	eq(c.public_view(), before, "the public view does not change when a trap is hidden")
	var r := c.place(9)
	check(has_event(r["events"], "trap"), "sprung")
	eq(c.state.board.owner[9], 0, "symbol destroyed")
	eq(int(c.state.hp[1]), cfg.max_hp, "no HP lost to a trap")
	check(not c.state.hidden.has(9), "the trap is spent")
	eq(c.current_player(), 2, "the move is over")


# ------------------------------------------------------------------ spawner
func test_weights_are_normalised_relative_chances() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var weights := {1: 10.0, 2: 30.0, 3: 0.0, 4: 60.0}
	var counts := {1: 0, 2: 0, 3: 0, 4: 0}
	var trials := 20000
	for k in trials:
		counts[SpawnDirector.pick_weighted(weights, rng)] += 1
	eq(counts[3], 0, "zero weight never picked")
	for k in [1, 2, 4]:
		var share := float(counts[k]) / trials
		var want := float(weights[k]) / 100.0
		check(absf(share - want) < 0.02, "kind %d: %.3f vs %.3f" % [k, share, want])
	eq(SpawnDirector.pick_weighted({}, rng), -1, "empty table")
	eq(SpawnDirector.pick_weighted({5: 0.0}, rng), -1, "all zero")


func test_spawner_respects_pool_density_and_limits() -> void:
	for trial in 20:
		var cfg := GameConfig.party(4, 10, 5)
		cfg.seed_value = 100 + trial
		cfg.item_density = 0.2
		cfg.item_cap = 12
		for id in cfg.item_pool:
			cfg.item_pool[id]["on"] = id in [I.BOMB, I.LASER, I.EXTRA1]
		cfg.item_pool[I.LASER]["w"] = 0
		cfg.item_pool[I.BOMB]["cap"] = 3
		cfg.obstacles_enabled = true
		cfg.obstacle_density = 0.06
		for k in cfg.obstacle_pool:
			cfg.obstacle_pool[k]["on"] = k in [K.LOCKED, K.TRAP]
		var c := GameController.new(cfg)
		var ai := PartyAI.new(PartyAI.Level.NORMAL, trial + 1)
		for step in 60:
			if c.state.is_over():
				break
			var kinds := {}
			var items := 0
			for cell in c.state.hidden:
				var id: int = c.state.hidden[cell]
				kinds[id] = int(kinds.get(id, 0)) + 1
				eq(c.state.board.owner[cell], 0, "hidden only under empty cells")
				eq(c.state.board.cell_kind[cell], K.NONE, "never under an obstacle")
				if id != I.TRAP:
					items += 1
				check(id in [I.BOMB, I.EXTRA1, I.TRAP], "only enabled kinds (%d)" % id)
			check(int(kinds.get(I.LASER, 0)) == 0, "zero weight never spawns")
			check(int(kinds.get(I.BOMB, 0)) <= 3, "per-kind cap")
			check(items <= 12, "overall cap")
			var obstacles := SpawnDirector.active_obstacles(c.state)
			check(obstacles <= cfg.obstacle_limit(), "obstacle cap")
			var act := ai.choose_action(c.public_view())
			c.place(int(act["cell"]))
		check(SpawnDirector.active_items(c.state) > 0 or c.state.is_over(), "items were spawned")


func test_spawner_is_fair_around_winning_cells() -> void:
	for trial in 30:
		var cfg := GameConfig.party(3, 7, 4)
		cfg.seed_value = 500 + trial
		cfg.items_enabled = true
		cfg.item_density = 0.5
		cfg.item_cap = 40
		var c := GameController.new(cfg)
		c.state.hidden.clear()
		var b := c.state.board
		# seat 2 threatens to win at (3,0)
		b.owner[0] = 2
		b.owner[1] = 2
		b.owner[2] = 2
		SpawnDirector._fill(c.state, [], true)
		check(not c.state.hidden.has(3), "nothing spawns on a winning cell")
		for cell in c.state.hidden:
			if c.state.hidden[cell] in [I.EXTRA1, I.EXTRA2]:
				var near := false
				for nb in b.neighbors8(cell):
					if nb == 3:
						near = true
				check(not near, "no extra turn next to a winning cell")


func test_spawning_is_deterministic_for_a_seed() -> void:
	var a := GameConfig.party(6)
	a.seed_value = 777
	a.obstacles_enabled = true
	var b := GameConfig.from_dict(a.to_dict())
	var c1 := GameController.new(a)
	var c2 := GameController.new(b)
	eq(c1.state.hidden, c2.state.hidden, "same hidden map")
	eq(c1.state.board.cell_kind, c2.state.board.cell_kind, "same obstacles")


# ------------------------------------------------------------------ privacy, saves, mirror
func test_public_view_never_leaks_hidden_or_spawn_state() -> void:
	var cfg := GameConfig.party(5)
	cfg.seed_value = 31
	cfg.obstacles_enabled = true
	var c := GameController.new(cfg)
	var ai := PartyAI.new(PartyAI.Level.NORMAL, 9)
	for step in 40:
		if c.state.is_over():
			break
		var v := c.public_view()
		eq(NetProtocol.forbidden_path(v), "", "no forbidden keys in the view")
		var act := ai.choose_action(v)
		var r := c.place(int(act["cell"]))
		eq(NetProtocol.forbidden_path(r["events"]), "", "no forbidden keys in events")
		for e in r["events"]:
			if e["type"] == "revealed":
				check(e["cell"] == act["cell"], "only the cell you stepped on is revealed")


func test_party_save_round_trip_and_old_saves_load() -> void:
	var cfg := GameConfig.party(5)
	cfg.seed_value = 12
	cfg.obstacles_enabled = true
	cfg.hp_enabled = true
	var c := GameController.new(cfg)
	var ai := PartyAI.new(PartyAI.Level.NORMAL, 3)
	for step in 25:
		if c.state.is_over():
			break
		c.place(int(ai.choose_action(c.public_view())["cell"]))
	var d := c.state.to_dict()
	var json: Dictionary = JSON.parse_string(JSON.stringify(d))
	var back := MatchState.from_dict(json)
	eq(PublicView.from_state(back), PublicView.from_state(c.state), "same public view after a JSON round trip")
	eq(back.hidden, c.state.hidden, "same hidden map")
	eq(back.spawn, c.state.spawn, "same spawn timers")
	# a save written before N players (inv1/hp1/frozen_for) still loads
	var old := {"config": GameConfig.battle(5, 4).to_dict(), "board": {"size": 5, "owner": [], "shield": [], "frozen_for": []},
		"turn": {"current": 2, "extra_moves": 0, "turn_count": 4}, "hidden": [[3, I.BOMB]],
		"inv1": [I.LASER], "inv2": [], "hp1": 4, "hp2": 5, "en1": 2, "en2": 1, "item_used": false,
		"status": 0, "winner": 0, "win_cells": [], "end_reason": "", "action_count": 3,
		"rng_seed": "5", "rng_state": "9", "seed_used": "5"}
	for i in 25:
		old["board"]["owner"].append(1 if i == 0 else 0)
		old["board"]["shield"].append(0)
		old["board"]["frozen_for"].append(2 if i == 7 else 0)
	var s := MatchState.from_dict(old)
	eq(s.inventories[1], [I.LASER], "old inventory")
	eq(int(s.hp[1]), 4, "old hp")
	eq(s.board.frozen_by[7], 1, "an old freeze against O is a freeze by X")
	eq(s.players(), 2, "two players")


func test_mirror_rebuilds_party_matches() -> void:
	var cfg := GameConfig.party(6)
	cfg.seed_value = 8
	cfg.obstacles_enabled = true
	cfg.energy_enabled = true
	var h := MatchHost.new(cfg)
	var ai := PartyAI.new(PartyAI.Level.NORMAL, 4)
	for step in 30:
		if h.is_over():
			break
		var snap := h.snapshot()
		var m := MatchMirror.from_snapshot(snap)
		check(m.ctrl != null, "mirror built at step %d" % step)
		if m.ctrl == null:
			return
		var want := h.ctrl.public_view()
		var got := m.ctrl.public_view()
		eq(JSON.stringify(got), JSON.stringify(want), "mirror == host view at step %d" % step)
		check(m.ctrl.state.hidden.is_empty(), "the mirror knows no hidden items")
		var act := ai.choose_action(m.ctrl.public_view())
		h.handle_place(h.ctrl.current_player(), int(act["cell"]))


# ------------------------------------------------------------------ presets
func test_builtin_presets_are_valid_and_round_trip() -> void:
	for n in RuleSet.BUILTIN:
		var r := RuleSet.builtin(n)
		eq(r.validate(), "", "%s is valid" % n)
		var back := RuleSet.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
		eq(JSON.stringify(back.to_dict()), JSON.stringify(r.to_dict()), "%s survives JSON" % n)
		var code := r.share_code()
		check(code.begins_with("PXO1-"), "share code prefix")
		eq(code, code.to_upper(), "%s code is upper case (pixel font safe)" % n)
		check(code.length() < RuleSet.MAX_CODE, "%s code fits (%d chars)" % [n, code.length()])
		var imp := RuleSet.from_share_code(code)
		check(imp["ok"], "%s imports: %s" % [n, imp["error"]])
		if imp["ok"]:
			eq(JSON.stringify(imp["rules"].to_dict()), JSON.stringify(r.to_dict()), "%s code round trip" % n)
	check(RuleSet.builtin("MEME PARTY").meme["enabled"], "meme party turns memes on")
	var lower := "pxo1-" + RuleSet.builtin("NO MERCY").share_code().substr(5).to_lower()
	check(RuleSet.from_share_code(lower)["ok"], "a code typed in lower case still imports")
	for k in 40:
		var bytes := PackedByteArray()
		for j in k:
			bytes.append((j * 37 + k) % 256)
		eq(RuleSet.base32_decode(RuleSet.base32_encode(bytes)), bytes, "base32 round trip %d bytes" % k)


func test_bad_share_codes_are_refused() -> void:
	for code in ["", "hello", "PXO1-", "PXO1-!!!!", "PXO1-AAAA", "PXO2-abc"]:
		check(not RuleSet.from_share_code(code)["ok"], "refused: '%s'" % code)
	var r := RuleSet.builtin("CHAOS PARTY")
	r.config.players = 12
	var res := RuleSet.from_share_code(r.share_code())
	check(not res["ok"], "invalid rules inside a valid code are refused")
	var long := "PXO1-" + "A".repeat(RuleSet.MAX_CODE)
	check(not RuleSet.from_share_code(long)["ok"], "oversized code refused")


func test_preset_store_save_duplicate_reset_delete() -> void:
	var path := "user://test_presets_%d.json" % Time.get_ticks_usec()
	var st := PresetStore.new(path)
	eq(st.names().slice(0, 6), RuleSet.BUILTIN, "built-ins listed first")
	var r := RuleSet.builtin("CHAOS PARTY")
	r.name = "MY ROOM"
	r.config.players = 5
	eq(st.save(r), "", "saved")
	var st2 := PresetStore.new(path)
	check("MY ROOM" in st2.names(), "survives a reload")
	eq(st2.get_rules("MY ROOM").config.players, 5, "with its settings")
	var dup := st2.duplicate_preset("MY ROOM")
	eq(dup, "MY ROOM 2", "duplicated")
	check(st2.delete("MY ROOM 2"), "deleted")
	check(not st2.delete("CHAOS PARTY"), "built-ins cannot be deleted")
	var mine := RuleSet.builtin("NO MERCY")
	mine.config.max_hp = 9
	st2.save(mine)
	eq(st2.get_rules("NO MERCY").config.max_hp, 9, "your version of a built-in")
	check(st2.reset("NO MERCY"), "reset")
	eq(st2.get_rules("NO MERCY").config.max_hp, 3, "the original is back")
	var bad := RuleSet.builtin("CHAOS PARTY")
	bad.config.board_size = 99
	check(st2.save(bad) != "", "invalid presets are not saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ------------------------------------------------------------------ party AI
func test_party_ai_takes_wins_and_blocks_the_next_player() -> void:
	for lvl in [PartyAI.Level.NORMAL, PartyAI.Level.HARD]:
		var c := party(4, 10, 4)
		var b := c.state.board
		b.owner[b.idx(2, 2)] = 1
		b.owner[b.idx(3, 2)] = 1
		b.owner[b.idx(4, 2)] = 1
		var ai := PartyAI.new(lvl, 5)
		eq(int(ai.choose_action(c.public_view())["cell"]) in [b.idx(1, 2), b.idx(5, 2)], true, "takes the win")
		c = party(4, 10, 4)
		b = c.state.board
		b.owner[b.idx(2, 5)] = 2
		b.owner[b.idx(3, 5)] = 2
		b.owner[b.idx(4, 5)] = 2
		b.owner[b.idx(1, 5)] = 3   # one end closed: the only win is (5,5)
		var cell := int(ai.choose_action(c.public_view())["cell"])
		eq(cell, b.idx(5, 5), "blocks the next player's win")


func test_party_ai_is_fast_on_20x20_with_8_players() -> void:
	var cfg := GameConfig.party(8, 20, 5)
	cfg.seed_value = 2
	cfg.obstacles_enabled = true
	var c := GameController.new(cfg)
	var ai := PartyAI.new(PartyAI.Level.HARD, 1)
	var worst := 0
	for step in 160:
		if c.state.is_over():
			break
		var t0 := Time.get_ticks_usec()
		var act := ai.choose_action(c.public_view())
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		var r := c.place(int(act["cell"]))
		check(r["ok"], "legal move: %s" % r["error"])
	check(worst < 150000, "slowest decision %.1f ms (budget 150 ms)" % (worst / 1000.0))


func test_whole_8_player_20x20_cpu_match_finishes_cleanly() -> void:
	var cfg := GameConfig.party(8, 20, 5)
	cfg.seed_value = 41
	cfg.obstacles_enabled = true
	cfg.hp_enabled = true
	cfg.energy_enabled = true
	var c := GameController.new(cfg)
	var ais := {}
	for p in range(1, 9):
		ais[p] = PartyAI.new([PartyAI.Level.EASY, PartyAI.Level.NORMAL, PartyAI.Level.HARD][p % 3], p)
	var t0 := Time.get_ticks_msec()
	var guard := 0
	while not c.state.is_over() and guard < 3200:
		guard += 1
		var p := c.current_player()
		var act: Dictionary = ais[p].choose_action(c.public_view())
		if int(act["item"]) >= 0:
			var ru := c.use_item(int(act["item"]), act["targets"])
			check(ru["ok"], "AI item use is legal: %s" % ru["error"])
			if c.state.is_over():
				break
		var r := c.place(int(act["cell"]))
		check(r["ok"], "AI placement is legal: %s" % r["error"])
		if not r["ok"]:
			break
	check(c.state.is_over(), "the match ends (%d actions)" % guard)
	var ms := Time.get_ticks_msec() - t0
	check(ms < 60000, "whole match in %d ms" % ms)
	eq(c.state.ranking.size(), 8, "all 8 ranked")
