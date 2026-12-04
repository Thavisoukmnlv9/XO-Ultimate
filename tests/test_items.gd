extends "res://tests/test_case.gd"
## Hidden-item generation and every item's rules.

const I := ItemTypes.Item


func _adv(n: int = 5, wl: int = 5) -> GameController:
	return ctrl(GameConfig.advanced(n, wl))


func _ring_of_pairs(c: GameController) -> void:
	# O X O / X . X / O X O around the centre of a 5x5 (cells 6,7,8,11,13,16,17,18), no accidental lines
	var vals := {6: 2, 7: 1, 8: 2, 11: 1, 13: 1, 16: 2, 17: 1, 18: 2}
	for k in vals:
		c.state.board.owner[k] = vals[k]
	c.state.board.owner[0] = 1
	c.state.board.owner[24] = 2


# ------------------------------------------------------------------ generation
func test_generation_counts_and_bounds() -> void:
	for mode in [GameConfig.Mode.ADVANCED, GameConfig.Mode.BATTLE]:
		for n in range(4, 8):
			for lvl in [GameConfig.Items.FEW, GameConfig.Items.NORMAL, GameConfig.Items.LOTS]:
				var cfg := GameConfig.advanced(n, 3)
				cfg.mode = mode
				cfg.items_level = lvl
				var rng := RandomNumberGenerator.new()
				rng.seed = 11
				var items := ItemGenerator.generate(cfg, rng)
				eq(items.size(), cfg.item_count(), "count n=%d mode=%d lvl=%d" % [n, mode, lvl])
				check(items.size() >= 1, "at least one item")
				for cell in items:
					check(cell >= 0 and cell < n * n, "cell in bounds")
					check(items[cell] != I.NONE, "real item")


func test_classic_has_no_items() -> void:
	var c := GameController.new(GameConfig.classic())
	eq(c.state.hidden.size(), 0, "classic has no hidden items")


func test_generation_is_seed_deterministic_and_varies() -> void:
	var a := GameConfig.battle(6, 4)
	var rng1 := RandomNumberGenerator.new()
	var rng2 := RandomNumberGenerator.new()
	rng1.seed = 5
	rng2.seed = 5
	eq(ItemGenerator.generate(a, rng1), ItemGenerator.generate(a, rng2), "same seed, same map")
	var maps := {}
	for s in range(1, 21):
		var r := RandomNumberGenerator.new()
		r.seed = s
		maps[str(ItemGenerator.generate(a, r))] = true
	check(maps.size() >= 15, "different matches get different item maps (%d distinct)" % maps.size())


func test_new_match_generates_separately_each_time() -> void:
	var seen := {}
	for i in 12:
		var c := GameController.new(GameConfig.advanced(5, 4))
		seen[str(c.state.hidden)] = true
	check(seen.size() >= 8, "fresh item map per match")


func test_items_are_spread_out() -> void:
	for n in range(5, 8):
		for s in range(1, 16):
			var cfg := GameConfig.advanced(n, 3)
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var cells: Array = ItemGenerator.generate(cfg, rng).keys()
			for i in cells.size():
				for j in range(i + 1, cells.size()):
					var d := maxi(absi(cells[i] % n - cells[j] % n), absi(cells[i] / n - cells[j] / n))
					check(d >= 2, "items too close on %dx%d seed %d" % [n, n, s])


func test_item_kinds_are_balanced() -> void:
	var cfg := GameConfig.battle(7, 4)
	cfg.items_level = GameConfig.Items.LOTS
	for s in range(1, 11):
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var items := ItemGenerator.generate(cfg, rng)
		var counts := {}
		for k in items.values():
			counts[k] = int(counts.get(k, 0)) + 1
		var lo := 99
		var hi := 0
		for kind in ItemGenerator.pool_for(cfg):
			var n := int(counts.get(kind, 0))
			lo = mini(lo, n)
			hi = maxi(hi, n)
		check(hi - lo <= 1, "kind counts differ by more than one (seed %d: %s)" % [s, str(counts)])


func test_advanced_pool_excludes_battle_items() -> void:
	var pool := ItemGenerator.pool_for(GameConfig.advanced(5, 3))
	for bad in [I.SWAP, I.FREEZE, I.MYSTERY]:
		check(bad not in pool, "advanced must not contain %d" % bad)
	check(I.MYSTERY in ItemGenerator.pool_for(GameConfig.battle(5, 3)), "battle contains mystery")


func test_nothing_hidden_in_public_view() -> void:
	var a := GameController.new(GameConfig.advanced(5, 4))
	var view := a.public_view()
	for key in view.keys():
		check(not String(key).contains("hidden") and not String(key).contains("item_map"), "key %s" % key)
	# two matches that differ ONLY in their secret items must look identical to the UI/AI
	var b := GameController.new(GameConfig.advanced(5, 4))
	b.state.hidden = {0: I.BOMB, 24: I.DEMON}
	a.state.hidden = {3: I.LASER, 11: I.SHIELD}
	eq(a.public_view(), b.public_view(), "hidden items must not influence the public view")


# ------------------------------------------------------------------ bomb
func test_bomb_destroys_all_eight_neighbours_x_and_o() -> void:
	var c := _adv()
	_ring_of_pairs(c)
	plant(c, 12, I.BOMB)
	var r := c.place(12)
	check(r["ok"], "placing on the bomb is legal")
	eq(count_events(r["events"], "destroyed"), 8, "eight symbols destroyed")
	for k in [6, 7, 8, 11, 13, 16, 17, 18]:
		eq(c.state.board.owner[k], 0, "neighbour %d cleared" % k)
	eq(c.state.board.owner[12], 1, "centre symbol stays")
	eq(c.state.board.owner[0], 1, "far symbol untouched")
	eq(c.state.board.owner[24], 2, "far symbol untouched")
	check(has_event(r["events"], "bomb"), "bomb event for the animation")


func test_bomb_clips_at_corner_and_edge() -> void:
	var c := _adv()
	for k in [1, 5, 6, 2, 10]:
		c.state.board.owner[k] = 2
	plant(c, 0, I.BOMB)
	var r := c.place(0)
	eq(count_events(r["events"], "destroyed"), 3, "corner bomb hits 3 neighbours")
	eq(c.state.board.owner[2], 2, "cell two away survives")
	var c2 := _adv()
	for k in [1, 3, 6, 7, 8]:
		c2.state.board.owner[k] = 1
	plant(c2, 2, I.BOMB)
	eq(count_events(c2.place(2)["events"], "destroyed"), 5, "edge bomb hits 5 neighbours")


func test_bomb_cells_become_reusable() -> void:
	var c := _adv()
	_ring_of_pairs(c)
	plant(c, 12, I.BOMB)
	c.place(12)
	var r := c.place(7)   # P2 plays on a cell the bomb just cleared
	check(r["ok"], "cleared cell can be played again")
	eq(c.state.board.owner[7], 2, "owned by the new player")


func test_bomb_respects_shield() -> void:
	var c := _adv()
	_ring_of_pairs(c)
	c.state.board.shield[6] = 1
	plant(c, 12, I.BOMB)
	var r := c.place(12)
	eq(count_events(r["events"], "destroyed"), 7, "shielded symbol survives")
	eq(count_events(r["events"], "shield_absorbed"), 1, "absorbed")
	eq(c.state.board.owner[6], 2, "still there")
	eq(c.state.board.shield[6], 0, "shield used up")


# ------------------------------------------------------------------ laser
func test_laser_target_validation() -> void:
	var c := _adv()
	c.state.board.owner[0] = 1
	c.state.board.owner[3] = 2
	c.state.inventories[1] = [I.LASER]
	check(not c.use_item(0, [0])["ok"], "cannot shoot own symbol")
	check(not c.use_item(0, [1])["ok"], "cannot shoot empty cell")
	check(not c.use_item(0, [99])["ok"], "cannot shoot off the board")
	check(not c.use_item(0, [])["ok"], "needs a target")
	check(not c.use_item(0, [3, 4])["ok"], "needs exactly one target")
	check(not c.use_item(5, [3])["ok"], "no such inventory slot")
	eq(c.state.inventories[1].size(), 1, "failed attempts cost nothing")
	var r := c.use_item(0, [3])
	check(r["ok"], "shooting an enemy symbol works")
	eq(c.state.board.owner[3], 0, "target destroyed")
	eq(c.state.inventories[1].size(), 0, "laser consumed")
	eq(c.state.turn.current, 1, "using an item does not end the move")
	check(c.place(3)["ok"], "destroyed cell is reusable straight away")


func test_one_item_per_move() -> void:
	var c := _adv()
	c.state.board.owner[3] = 2
	c.state.board.owner[4] = 2
	c.state.inventories[1] = [I.LASER, I.LASER]
	check(c.use_item(0, [3])["ok"], "first item")
	var r := c.use_item(0, [4])
	check(not r["ok"], "second item in the same move is refused")
	c.place(10)
	c.place(11)   # opponent
	check(c.use_item(0, [4])["ok"], "next move allows an item again")


func test_laser_respects_shield() -> void:
	var c := _adv()
	c.state.board.owner[3] = 2
	c.state.board.shield[3] = 1
	c.state.inventories[1] = [I.LASER]
	var r := c.use_item(0, [3])
	check(r["ok"], "shot is allowed")
	eq(c.state.board.owner[3], 2, "shield absorbed the laser")
	check(has_event(r["events"], "shield_absorbed"), "absorb event")
	eq(c.state.board.shield[3], 0, "shield gone")


# ------------------------------------------------------------------ demon
func _demon_setup(level: int, seed_value: int = 7) -> GameController:
	var cfg := GameConfig.advanced(5, 5)
	cfg.demon_level = level
	var c := ctrl(cfg, seed_value)
	for k in [0, 1, 5, 20]:
		c.state.board.owner[k] = 1
	for k in [3, 4, 9]:
		c.state.board.owner[k] = 2
	plant(c, 12, I.DEMON)
	return c


func test_demon_destroys_only_the_triggering_players_symbols() -> void:
	for level in [GameConfig.Demon.MILD, GameConfig.Demon.WICKED, GameConfig.Demon.CHAOS]:
		for s in range(1, 11):
			var c := _demon_setup(level, s)
			var r := c.place(12)
			for e in r["events"]:
				if e["type"] == "destroyed":
					eq(e["owner"], 1, "demon only eats the triggerer's own symbols")
					check(e["cell"] != 12, "never the symbol just placed")
			eq(c.state.board.owner[3], 2, "enemy untouched")
			eq(c.state.board.owner[4], 2, "enemy untouched")
			eq(c.state.board.owner[12], 1, "placed symbol stays")


func test_demon_count_follows_difficulty() -> void:
	for s in range(1, 8):
		eq(count_events(_demon_setup(GameConfig.Demon.MILD, s).place(12)["events"], "destroyed"), 1, "mild eats 1")
		eq(count_events(_demon_setup(GameConfig.Demon.WICKED, s).place(12)["events"], "destroyed"), 2, "wicked eats 2")
	var seen := {}
	for s in range(1, 41):
		seen[count_events(_demon_setup(GameConfig.Demon.CHAOS, s).place(12)["events"], "destroyed")] = true
	check(seen.has(1) and seen.has(2) and seen.size() == 2, "chaos eats 1 or 2 (saw %s)" % str(seen.keys()))


func test_demon_choice_is_random_but_seeded() -> void:
	var picks := {}
	for s in range(1, 31):
		var r := _demon_setup(GameConfig.Demon.MILD, s).place(12)
		for e in r["events"]:
			if e["type"] == "destroyed":
				picks[e["cell"]] = true
	check(picks.size() >= 3, "different cells get eaten across seeds (%s)" % str(picks.keys()))
	var a = _demon_setup(GameConfig.Demon.WICKED, 9).place(12)["events"]
	var b = _demon_setup(GameConfig.Demon.WICKED, 9).place(12)["events"]
	eq(a, b, "same seed, same outcome")


func test_demon_with_few_symbols_eats_what_exists() -> void:
	var cfg := GameConfig.advanced(5, 5)
	cfg.demon_level = GameConfig.Demon.WICKED
	var c := ctrl(cfg)
	c.state.board.owner[0] = 1
	plant(c, 12, I.DEMON)
	eq(count_events(c.place(12)["events"], "destroyed"), 1, "only one other symbol existed")
	var c2 := ctrl(cfg)
	plant(c2, 12, I.DEMON)
	var r := c2.place(12)
	check(r["ok"], "demon with nothing to eat is harmless")
	eq(count_events(r["events"], "destroyed"), 0, "nothing destroyed")


func test_demon_respects_shield() -> void:
	var cfg := GameConfig.advanced(5, 5)
	cfg.demon_level = GameConfig.Demon.WICKED
	var c := ctrl(cfg)
	c.state.board.owner[0] = 1
	c.state.board.owner[1] = 1
	c.state.board.shield[0] = 1
	c.state.board.shield[1] = 1
	plant(c, 12, I.DEMON)
	var r := c.place(12)
	eq(count_events(r["events"], "destroyed"), 0, "both shielded")
	eq(count_events(r["events"], "shield_absorbed"), 2, "both absorbed")


# ------------------------------------------------------------------ extra turns
func test_extra_turn_plus_one() -> void:
	var c := _adv()
	plant(c, 12, I.EXTRA1)
	var r := c.place(12)
	check(has_event(r["events"], "extra_turn"), "extra turn event")
	eq(c.state.turn.current, 1, "same player moves again")
	eq(c.state.turn.extra_moves, 0, "bank spent by the bonus move being available")
	var r2 := c.place(0)
	eq(c.state.turn.current, 2, "turn passes after the bonus move")
	check(has_event(r2["events"], "turn_changed"), "turn changed")


func test_extra_turn_plus_two() -> void:
	var c := _adv()
	plant(c, 12, I.EXTRA2)
	c.place(12)
	eq(c.state.turn.current, 1, "bonus move 1")
	c.place(0)
	eq(c.state.turn.current, 1, "bonus move 2")
	c.place(1)
	eq(c.state.turn.current, 2, "then it is O's turn")
	eq(c.state.board.cells_of(1).size(), 3, "X played three times in a row")


func test_extra_turn_bank_is_capped_and_never_duplicates_turns() -> void:
	var t := TurnManager.new()
	eq(t.add_extra(2), 2, "bank 2")
	eq(t.add_extra(2), 1, "capped at 3")
	eq(t.extra_moves, 3, "bank is 3")
	var switches := 0
	var moves := 0
	for i in 10:
		var adv := t.advance()
		moves += 1
		if adv["switched"]:
			switches += 1
			break
	eq(moves, 4, "3 banked moves + the base move = 4 moves before the turn changes")
	eq(switches, 1, "exactly one switch")
	eq(t.current, 2, "now O")


func test_extra_turn_chain_between_players_is_clean() -> void:
	var c := _adv()
	plant(c, 12, I.EXTRA1)
	plant(c, 0, I.EXTRA1)
	c.place(12)          # X, +1
	c.place(1)           # X bonus move; turn passes
	eq(c.state.turn.current, 2, "O's turn")
	c.place(0)           # O reveals its own +1
	eq(c.state.turn.current, 2, "O has a bonus move")
	c.place(2)
	eq(c.state.turn.current, 1, "back to X exactly once")


# ------------------------------------------------------------------ shield
func test_shield_protects_against_one_attack() -> void:
	var c := _adv()
	c.state.board.owner[0] = 1
	c.state.board.owner[4] = 2
	c.state.inventories[1] = [I.SHIELD]
	c.state.inventories[2] = [I.LASER, I.LASER]
	check(not c.use_item(0, [4])["ok"], "cannot shield an enemy symbol")
	check(c.use_item(0, [0])["ok"], "shield own symbol")
	eq(c.state.board.shield[0], 1, "shield applied")
	c.place(10)
	check(c.use_item(0, [0])["ok"], "O fires at the shielded symbol")
	eq(c.state.board.owner[0], 1, "survived the first hit")
	c.place(11)
	c.place(12)
	check(c.use_item(0, [0])["ok"], "second shot")
	eq(c.state.board.owner[0], 0, "second hit destroys it")


func test_cannot_shield_twice_or_empty() -> void:
	var c := _adv()
	c.state.board.owner[0] = 1
	c.state.board.shield[0] = 1
	c.state.inventories[1] = [I.SHIELD]
	check(not c.use_item(0, [0])["ok"], "already shielded")
	check(not c.use_item(0, [7])["ok"], "empty cell")


# ------------------------------------------------------------------ swap
func test_swap_exchanges_symbols_and_validates() -> void:
	var c := _adv()
	c.state.board.owner[0] = 1
	c.state.board.owner[1] = 1
	c.state.board.owner[2] = 2
	c.state.inventories[1] = [I.SWAP]
	check(not c.use_item(0, [0, 1])["ok"], "two X cannot be swapped")
	check(not c.use_item(0, [0, 7])["ok"], "empty cell cannot be swapped")
	check(not c.use_item(0, [0, 0])["ok"], "same cell twice")
	check(not c.use_item(0, [0])["ok"], "needs two targets")
	check(c.use_item(0, [0, 2])["ok"], "X and O swap")
	eq(c.state.board.owner[0], 2, "swapped")
	eq(c.state.board.owner[2], 1, "swapped")


func test_swap_can_win_and_shields_travel() -> void:
	var c := ctrl(GameConfig.advanced(4, 3))
	for k in [0, 1, 7]:
		c.state.board.owner[k] = 1
	c.state.board.owner[2] = 2
	c.state.board.shield[7] = 1
	c.state.inventories[1] = [I.SWAP]
	var r := c.use_item(0, [2, 7])    # O at 2 <-> X at 7  =>  X X X in the top row
	check(r["ok"], "swap legal")
	eq(c.state.status, MatchState.Status.WON, "swap created a winning line")
	eq(c.state.winner, 1, "the acting player wins")
	eq(c.state.board.shield[2], 1, "shield moved with its symbol")
	eq(c.state.board.shield[7], 0, "and left the old cell")


func test_swap_acting_player_wins_when_both_have_lines() -> void:
	var c := ctrl(GameConfig.advanced(4, 3))
	for k in [0, 1, 9]:
		c.state.board.owner[k] = 1
	for k in [2, 4, 5, 6]:
		c.state.board.owner[k] = 2   # O already has 4,5,6 on the board (bypassing the rules)
	c.state.inventories[1] = [I.SWAP]
	var r := c.use_item(0, [2, 9])    # X now has 0,1,2 ; O still has 4,5,6
	check(r["ok"], "swap legal")
	eq(c.state.winner, 1, "simultaneous lines: acting player wins")


func test_swap_that_only_helps_the_opponent_loses() -> void:
	var c := ctrl(GameConfig.advanced(4, 3))
	for k in [0, 5, 9]:
		c.state.board.owner[k] = 1
	for k in [1, 2, 8]:
		c.state.board.owner[k] = 2
	c.state.inventories[1] = [I.SWAP]
	var r := c.use_item(0, [0, 8])    # gives O the 0,1,2 row; X gets nothing
	check(r["ok"], "swap legal")
	eq(c.state.winner, 2, "a swap that builds only the opponent's line makes the opponent win")


# ------------------------------------------------------------------ freeze
func test_freeze_blocks_the_opponent_for_one_full_turn() -> void:
	var c := _adv()
	c.state.inventories[1] = [I.FREEZE]
	check(c.use_item(0, [12])["ok"], "freeze an empty cell")
	check(c.state.board.frozen_by[12] == 1, "frozen by X (against O)")
	c.place(0)                                  # X ends the move
	var r := c.place(12)
	check(not r["ok"], "O cannot use the frozen cell")
	check(c.place(1)["ok"], "O plays elsewhere")
	eq(c.state.board.frozen_by[12], 0, "freeze expired after O's turn")
	check(c.place(12)["ok"], "X may now play there")


func test_freeze_lasts_through_extra_moves() -> void:
	var c := _adv()
	c.state.inventories[1] = [I.FREEZE]
	plant(c, 0, I.EXTRA1)
	c.use_item(0, [12])
	c.place(24)             # X
	c.place(0)              # O reveals +1
	check(not c.place(12)["ok"], "still frozen during O's bonus move")
	check(c.place(1)["ok"], "bonus move elsewhere")
	eq(c.state.turn.current, 1, "X's turn again")
	eq(c.state.board.frozen_by[12], 0, "freeze gone")


func test_freeze_target_validation() -> void:
	var c := _adv()
	c.state.board.owner[0] = 2
	c.state.inventories[1] = [I.FREEZE]
	check(not c.use_item(0, [0])["ok"], "cannot freeze an occupied cell")
	c.state.board.frozen_by[5] = 1   # frozen against O
	check(not c.use_item(0, [5])["ok"], "cannot freeze twice")
	check(c.use_item(0, [6])["ok"], "free empty cell")


func test_player_with_only_frozen_cells_passes() -> void:
	var c := ctrl(GameConfig.advanced(4, 4))
	# 4x4 filled except 14 and 15, with no 4-in-a-row anywhere
	var layout := [1, 1, 2, 2,   2, 2, 1, 1,   2, 2, 1, 1,   2, 2, 0, 0]
	for k in 16:
		c.state.board.owner[k] = layout[k]
	c.state.inventories[1] = [I.FREEZE]
	check(c.use_item(0, [14])["ok"], "freeze 14")
	var r := c.place(15)
	check(r["ok"], "X takes 15")
	check(has_event(r["events"], "pass"), "O has no legal cell and passes")
	eq(c.state.turn.current, 1, "turn returns to X")
	eq(c.state.board.frozen_by[14], 0, "freeze cleared by the pass")


# ------------------------------------------------------------------ mystery box
func test_mystery_box_never_becomes_another_box() -> void:
	var seen := {}
	for s in range(1, 61):
		var cfg := GameConfig.battle(5, 4, false, false)
		var c := ctrl(cfg, s)
		plant(c, 12, I.MYSTERY)
		var r := c.place(12)
		check(r["ok"], "legal")
		for e in r["events"]:
			if e["type"] == "mystery":
				check(e["became"] != I.MYSTERY and e["became"] != I.NONE, "became a real item")
				seen[e["became"]] = true
	check(seen.size() >= 6, "mystery box produces a variety (%d kinds)" % seen.size())


func test_mystery_box_effect_is_applied() -> void:
	for s in range(1, 40):
		var c := ctrl(GameConfig.battle(5, 4, false, false), s)
		plant(c, 12, I.MYSTERY)
		var r := c.place(12)
		for e in r["events"]:
			if e["type"] == "mystery":
				if ItemTypes.is_inventory(e["became"]):
					check(e["became"] in c.state.inventories[1], "inventory item landed in the inventory")
				if e["became"] == I.EXTRA1 or e["became"] == I.EXTRA2:
					check(has_event(r["events"], "extra_turn"), "extra turn applied")


# ------------------------------------------------------------------ inventory items
func test_revealed_inventory_items_go_to_the_inventory() -> void:
	var c := _adv()
	plant(c, 3, I.LASER)
	plant(c, 4, I.SHIELD)
	c.place(3)
	c.place(4)
	eq(c.state.inventories[1], [I.LASER], "X holds the laser")
	eq(c.state.inventories[2], [I.SHIELD], "O holds the shield")


func test_full_inventory_loses_new_items() -> void:
	var c := _adv()
	c.state.inventories[1] = [I.LASER, I.LASER, I.LASER, I.LASER]
	plant(c, 3, I.SHIELD)
	var r := c.place(3)
	check(has_event(r["events"], "item_lost"), "item lost event")
	eq(c.state.inventories[1].size(), 4, "inventory capped")


# ------------------------------------------------------------------ battle: energy and health
func test_energy_gates_items_and_regenerates() -> void:
	var c := ctrl(GameConfig.battle(5, 4, true, true))
	eq(c.state.energy[1], 1, "P1 starts with 1")
	eq(c.state.energy[2], 0, "P2 starts with 0")
	c.state.board.owner[3] = 2
	c.state.inventories[1] = [I.LASER]
	var r := c.use_item(0, [3])
	check(not r["ok"], "laser costs 2")
	eq(r["error"], "Not enough energy.", "clear error message")
	c.place(0)
	eq(c.state.energy[2], 1, "O gains 1 when its turn starts")
	c.place(1)
	eq(c.state.energy[1], 2, "X gains 1 when its turn starts")
	check(c.use_item(0, [3])["ok"], "now affordable")
	eq(c.state.energy[1], 0, "energy spent")


func test_energy_is_capped() -> void:
	var c := ctrl(GameConfig.battle(5, 4, false, true))
	c.state.energy[1] = 5
	c.state.energy[2] = 5
	c.place(0)
	c.place(1)
	eq(c.state.energy[1], 5, "capped at 5")


func test_health_only_drops_from_opponent_attacks() -> void:
	var c := ctrl(GameConfig.battle(5, 5, true, false))
	c.state.board.owner[3] = 2
	c.state.inventories[1] = [I.LASER]
	c.use_item(0, [3])
	eq(c.state.hp[2], 4, "laser hit costs the victim 1 HP")
	eq(c.state.hp[1], 5, "attacker unharmed")
	# own bomb: neighbours of both colours are destroyed, but only the enemy's cost HP
	var c2 := ctrl(GameConfig.battle(5, 5, true, false))
	for k in [6, 7, 8]:
		c2.state.board.owner[k] = 1
	for k in [11, 13]:
		c2.state.board.owner[k] = 2
	plant(c2, 12, I.BOMB)
	c2.place(12)
	eq(c2.state.hp[1], 5, "own symbols lost to own bomb cost nothing")
	eq(c2.state.hp[2], 3, "two enemy symbols lost")


func test_zero_health_ends_the_match() -> void:
	var cfg := GameConfig.battle(5, 5, true, false)
	cfg.max_hp = 1
	var c := ctrl(cfg)
	c.state.board.owner[3] = 2
	c.state.inventories[1] = [I.LASER]
	var r := c.use_item(0, [3])
	eq(c.state.status, MatchState.Status.WON, "match over")
	eq(c.state.winner, 1, "attacker wins")
	eq(c.state.end_reason, "hp", "by health")
	check(has_event(r["events"], "win"), "win event")
