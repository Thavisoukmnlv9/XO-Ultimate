extends "res://tests/test_case.gd"
## AI behaviour, save / load, responsive layout.

const I := ItemTypes.Item


# ------------------------------------------------------------------ AI
func _play_ai_game(cfg: GameConfig, lvl1: int, lvl2: int, seed_value: int) -> GameController:
	var c := GameController.new(_seeded(cfg, seed_value))
	var ais := {
		1: AIPlayer.new(lvl1, seed_value * 2 + 1),
		2: AIPlayer.new(lvl2, seed_value * 2 + 2),
	}
	var guard := 0
	while not c.state.is_over() and guard < 400:
		guard += 1
		var act: Dictionary = ais[c.state.turn.current].choose_action(c.public_view())
		if act["item"] >= 0:
			var ri := c.use_item(act["item"], act["targets"])
			check(ri["ok"], "AI item use must be legal: %s" % ri["error"])
			if c.state.is_over():
				break
		var rp := c.place(act["cell"])
		check(rp["ok"], "AI placement must be legal: %s" % rp["error"])
		if not rp["ok"]:
			break
	return c


func _seeded(cfg: GameConfig, s: int) -> GameConfig:
	cfg.seed_value = s
	return cfg


func test_ai_always_makes_legal_moves_in_every_mode() -> void:
	var cfgs := [
		GameConfig.classic(),
		GameConfig.advanced(4, 3),
		GameConfig.advanced(6, 4),
		GameConfig.battle(5, 4),
		GameConfig.battle(7, 5),
	]
	for cfg in cfgs:
		for lvl in [AIPlayer.Level.EASY, AIPlayer.Level.NORMAL, AIPlayer.Level.HARD]:
			var c := _play_ai_game(
				GameConfig.from_dict(cfg.to_dict()),
				lvl,
				AIPlayer.Level.NORMAL,
				3,
			)
			check(c.state.is_over(), "game finished (mode %d lvl %d)" % [cfg.mode, lvl])


func test_ai_takes_an_immediate_win() -> void:
	var c := ctrl(GameConfig.advanced(5, 4))
	for k in [0, 1, 2]:
		c.state.board.owner[k] = 1
	for k in [10, 11]:
		c.state.board.owner[k] = 2
	var ai := AIPlayer.new(AIPlayer.Level.NORMAL, 4)
	eq(ai.choose_action(c.public_view())["cell"], 3, "completes 4 in a row")


func test_ai_blocks_an_immediate_loss() -> void:
	var c := ctrl(GameConfig.advanced(5, 4))
	c.state.turn.current = 2
	for k in [0, 1, 2]:
		c.state.board.owner[k] = 1
	c.state.board.owner[12] = 2
	var ai := AIPlayer.new(AIPlayer.Level.NORMAL, 4)
	eq(ai.choose_action(c.public_view())["cell"], 3, "blocks the open end")


func test_ai_never_picks_a_frozen_or_occupied_cell() -> void:
	var c := ctrl(GameConfig.classic())
	for k in range(0, 8):
		c.state.board.owner[k] = 1 if k % 2 == 0 else 2
	c.state.board.frozen_by[8] = 2   # frozen against X
	var ai := AIPlayer.new(AIPlayer.Level.HARD, 2)
	eq(ai.choose_action(c.public_view())["cell"], -1, "only cell is frozen for the AI: no move")


func test_hard_ai_never_loses_classic() -> void:
	for s in range(1, 13):
		for side in [1, 2]:
			var lv1 := AIPlayer.Level.HARD if side == 1 else AIPlayer.Level.EASY
			var lv2 := AIPlayer.Level.EASY if side == 1 else AIPlayer.Level.HARD
			var c := _play_ai_game(GameConfig.classic(), lv1, lv2, s)
			check(c.state.winner != 3 - side, "hard AI (side %d) lost seed %d" % [side, s])


func test_hard_vs_hard_is_a_draw() -> void:
	var c := _play_ai_game(GameConfig.classic(), AIPlayer.Level.HARD, AIPlayer.Level.HARD, 5)
	eq(c.state.status, MatchState.Status.DRAW, "perfect play draws tic-tac-toe")


func test_ai_uses_only_the_public_view() -> void:
	var c := GameController.new(GameConfig.battle(5, 4))
	var view := c.public_view()
	check(not view.has("hidden"), "no hidden key to read")
	var ai := AIPlayer.new(AIPlayer.Level.HARD, 1)
	var act := ai.choose_action(view)
	check(act["cell"] >= 0, "AI moves from the public view alone")


func test_ai_uses_a_laser_when_it_clearly_helps() -> void:
	var c := ctrl(GameConfig.advanced(5, 4))
	c.state.turn.current = 2
	for k in [0, 1, 2]:
		c.state.board.owner[k] = 1 # X threatens 4 in a row
	c.state.board.owner[12] = 2
	c.state.inventories[2] = [I.LASER]
	var act := AIPlayer.new(AIPlayer.Level.HARD, 3).choose_action(c.public_view())
	eq(act["item"], 0, "AI shoots when X has three in a row")
	check(act["targets"][0] in [0, 1, 2], "targets the threatening line")


# ------------------------------------------------------------------ save / load
func test_match_state_json_round_trip_continues_identically() -> void:
	var cfg := GameConfig.battle(5, 4)
	cfg.seed_value = 21
	var a := GameController.new(cfg)
	var ai := AIPlayer.new(AIPlayer.Level.NORMAL, 8)
	for i in 14:
		if a.state.is_over():
			break
		var act := ai.choose_action(a.public_view())
		if act["item"] >= 0:
			a.use_item(act["item"], act["targets"])
		a.place(act["cell"])
	var json := JSON.stringify(a.state.to_dict())
	var b := GameController.new(null, MatchState.from_dict(JSON.parse_string(json)))
	eq(b.state.to_dict(), a.state.to_dict(), "state survives JSON")
	# keep playing the very same moves on both: the RNG state was saved so outcomes match
	var ai2 := AIPlayer.new(AIPlayer.Level.NORMAL, 99)
	for i in 10:
		if a.state.is_over():
			break
		var act := ai2.choose_action(a.public_view())
		var ra := a.place(act["cell"])
		var rb := b.place(act["cell"])
		eq(ra["events"], rb["events"], "same events after reload (move %d)" % i)
	eq(b.state.to_dict(), a.state.to_dict(), "still identical")


func test_save_data_file_round_trip() -> void:
	var sd := SaveData.new()
	sd.settings["music_volume"] = 0.25
	sd.add_history({ "mode": 1, "winner": 2, "turns": 11 })
	sd.resume = { "state": GameController.new(GameConfig.advanced(4, 3)).state.to_dict() }
	var path := "user://xo_test_save.json"
	check(sd.write(path), "written")
	var back := SaveData.read(path)
	eq(back.settings["music_volume"], 0.25, "setting survived")
	eq(back.history.size(), 1, "history survived")
	eq(int(back.history[0]["winner"]), 2, "history content")
	check(not back.resume.is_empty(), "resume survived")
	var resumed := MatchState.from_dict(back.resume["state"])
	eq(resumed.config.board_size, 4, "resume state loads")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_save_data_survives_corruption_and_missing_files() -> void:
	var junk := SaveData.from_json("{not json")
	eq(junk.history.size(), 0, "corrupt file gives defaults")
	check(junk.settings.has("music_volume"), "defaults present")
	var partial := SaveData.from_json('{"settings": {"sfx_volume": 0.1}}')
	eq(partial.settings["sfx_volume"], 0.1, "partial data merged")
	check(partial.settings.has("music_volume"), "missing keys filled from defaults")
	eq(SaveData.read("user://definitely_missing_file.json").history.size(), 0, "missing file ok")


func test_history_is_capped() -> void:
	var sd := SaveData.new()
	for i in 80:
		sd.add_history({ "n": i })
	eq(sd.history.size(), SaveData.MAX_HISTORY, "capped")
	eq(int(sd.history[0]["n"]), 79, "newest first")


# ------------------------------------------------------------------ responsive layout
func test_layout_fits_every_window_and_board_size() -> void:
	var windows := [
		Vector2i(1920, 1080),
		Vector2i(1366, 768),
		Vector2i(1280, 720),
		Vector2i(1024, 768),
		Vector2i(800, 600),
		Vector2i(2560, 1080),
		Vector2i(3840, 2160),
		Vector2i(390, 844),
		Vector2i(1170, 2532),
		Vector2i(844, 390),
		Vector2i(2532, 1170),
		Vector2i(768, 1024),
		Vector2i(360, 640),
	]
	for w in windows:
		for n in range(3, 8):
			var L := LayoutCalc.compute(w, n)
			check(L["scale"] >= 1, "integer scale >= 1 for %s" % str(w))
			var vp: Vector2i = L["viewport"]
			check(
				vp.x * L["scale"] <= w.x and vp.y * L["scale"] <= w.y
				and w.x - vp.x * L["scale"] < L["scale"] and w.y - vp.y * L["scale"] < L["scale"],
				"viewport fills the window to within one scaled pixel %s" % str(w),
			)
			check(
				maxi(1, int(floor(minf(float(w.x) / vp.x, float(w.y) / vp.y)))) == L["scale"],
				"the engine would pick the same whole scale for %s" % str(w),
			)
			check(
				L["fits"],
				"board %dx%d fits window %s (board %d, area %s)"
				% [n, n, str(w), L["board_px"], str(L["area"])],
			)
			check(L["cell"] >= 32, "cells stay readable %s n=%d" % [str(w), n])
			var pos: Vector2i = L["board_pos"]
			check(
				pos.x >= 0 and pos.y >= 0 and pos.x + L["board_px"] <= vp.x
				and pos.y + L["board_px"] <= vp.y,
				"board inside the viewport %s n=%d" % [str(w), n],
			)


func test_layout_picks_orientation_and_touch_sizes() -> void:
	check(LayoutCalc.compute(Vector2i(1280, 720), 5)["portrait"] == false, "desktop is landscape")
	check(LayoutCalc.compute(Vector2i(390, 844), 5)["portrait"], "phone is portrait")
	for n in range(3, 8):
		# a phone at 3x pixel density: 44 dp touch targets means 44 game pixels at scale 3
		var L := LayoutCalc.compute(Vector2i(1170, 2532), n)
		eq(L["scale"], 3, "phone scale")
		check(L["cell"] >= 44, "touch target >= 44 dp at n=%d (cell %d)" % [n, L["cell"]])
	eq(LayoutCalc.compute(Vector2i(1280, 720), 5)["scale"], 2, "720p scales x2")
	eq(
		LayoutCalc.compute(Vector2i(1920, 1080), 5)["viewport"],
		Vector2i(640, 360),
		"1080p is exactly 640x360 at x3",
	)
	eq(
		LayoutCalc.compute(Vector2i(3840, 2160), 5)["scale"],
		7,
		"4K scales x7 (largest whole scale that keeps a usable viewport)",
	)
	check(
		LayoutCalc.compute(Vector2i(3840, 2160), 5)["viewport"].x >= LayoutCalc.MIN_LANDSCAPE.x,
		"4K viewport stays usable",
	)


func test_layout_cells_grow_on_small_boards() -> void:
	var small: int = LayoutCalc.compute(Vector2i(1280, 720), 3)["cell"]
	var big: int = LayoutCalc.compute(Vector2i(1280, 720), 7)["cell"]
	check(small > big, "3x3 uses larger cells than 7x7")


func test_ai_decision_time_stays_responsive_on_big_boards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0
	for size in [5, 7]:
		var cfg := GameConfig.battle(size, 4)
		cfg.seed_value = 31
		var c := GameController.new(cfg)
		for i in 18:
			if c.state.is_over():
				break
			var legal := c.legal_cells()
			c.place(legal[rng.randi_range(0, legal.size() - 1)])
		c.state.inventories[c.state.turn.current] = [ItemTypes.Item.LASER, ItemTypes.Item.SWAP, ItemTypes.Item.FREEZE, ItemTypes.Item.SHIELD]
		c.state.energy[c.state.turn.current] = 5
		if c.state.is_over():
			continue
		for level in [AIPlayer.Level.NORMAL, AIPlayer.Level.HARD]:
			var t0 := Time.get_ticks_msec()
			var act := AIPlayer.new(level, 3).choose_action(c.public_view())
			var ms := Time.get_ticks_msec() - t0
			worst = maxi(worst, ms)
			check(act["cell"] >= 0, "AI found a move on %dx%d" % [size, size])
	check(worst < 1500, "the slowest AI decision took %d ms (limit 1500)" % worst)
	print("    ai: slowest decision %d ms" % worst)
