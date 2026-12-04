extends "res://tests/test_case.gd"
## Board basics, win detection on every size / win length, config validation.


func _b(n: int, xs: Array, os: Array = []) -> Board:
	var b := Board.new(n)
	for c in xs:
		b.owner[c] = 1
	for c in os:
		b.owner[c] = 2
	return b


func test_classic_rows_columns_diagonals() -> void:
	for r in 3:
		eq(WinDetector.check(_b(3, [r * 3, r * 3 + 1, r * 3 + 2]), 3, 1)["winner"], 1, "row %d" % r)
	for c in 3:
		eq(WinDetector.check(_b(3, [c, c + 3, c + 6]), 3, 1)["winner"], 1, "column %d" % c)
	eq(WinDetector.check(_b(3, [0, 4, 8]), 3, 1)["winner"], 1, "main diagonal")
	eq(WinDetector.check(_b(3, [2, 4, 6]), 3, 1)["winner"], 1, "anti diagonal")
	eq(WinDetector.check(_b(3, [], [0, 4, 8]), 3, 1)["winner"], 2, "O diagonal")


func test_no_false_wins() -> void:
	eq(WinDetector.check(_b(3, [0, 1]), 3, 1)["winner"], 0, "two in a row")
	eq(WinDetector.check(_b(3, [0, 1], [2]), 3, 1)["winner"], 0, "blocked row")
	eq(WinDetector.check(_b(3, [0, 2, 4, 6], [1, 3]), 3, 1)["winner"], 1, "anti diagonal 2,4,6")
	eq(WinDetector.check(_b(3, [2, 3, 7]), 3, 1)["winner"], 0, "scattered")
	# a row must not wrap around the edge of the board
	eq(WinDetector.check(_b(4, [2, 3, 4], []), 3, 1)["winner"], 0, "no wrap-around")


func test_every_size_and_win_length() -> void:
	for n in range(3, 8):
		for wl in range(3, mini(5, n) + 1):
			# horizontal on the bottom row, vertical on the last column, both diagonals
			var row: Array = []
			var col: Array = []
			var d1: Array = []
			var d2: Array = []
			for k in wl:
				row.append((n - 1) * n + k)
				col.append(k * n + (n - 1))
				d1.append(k * n + k)
				d2.append(k * n + (n - 1 - k))
			for line in [row, col, d1, d2]:
				var full := WinDetector.check(_b(n, line), wl, 1)
				eq(full["winner"], 1, "n=%d wl=%d line=%s" % [n, wl, str(line)])
				var short: Array = line.duplicate()
				short.pop_back()
				eq(WinDetector.check(_b(n, short), wl, 1)["winner"], 0, "one short n=%d wl=%d" % [n, wl])


func test_longer_runs_count_and_are_returned_whole() -> void:
	var res := WinDetector.check(_b(5, [5, 6, 7, 8]), 3, 1)
	eq(res["winner"], 1, "4 in a row beats win length 3")
	eq(res["cells"].size(), 4, "whole run returned")


func test_simultaneous_lines_acting_player_wins() -> void:
	var b := _b(4, [0, 1, 2], [4, 5, 6])
	eq(WinDetector.check(b, 3, 1)["winner"], 1, "X acting")
	eq(WinDetector.check(b, 3, 2)["winner"], 2, "O acting")


func test_wins_by_placing_leaves_board_untouched() -> void:
	var b := _b(3, [0, 1])
	check(WinDetector.wins_by_placing(b, 2, 1, 3), "placing on 2 wins")
	eq(b.owner[2], 0, "board restored")
	check(not WinDetector.wins_by_placing(b, 5, 1, 3), "placing on 5 does not win")


func test_board_geometry() -> void:
	var b := Board.new(5)
	eq(b.count(), 25, "cell count")
	eq(b.neighbors8(12).size(), 8, "centre has 8 neighbours")
	eq(b.neighbors8(0).size(), 3, "corner has 3")
	eq(b.neighbors8(2).size(), 5, "edge has 5")
	eq(b.idx(3, 2), 13, "idx")
	eq(b.x_of(13), 3, "x_of")
	eq(b.y_of(13), 2, "y_of")


func test_board_swap_moves_shields_with_symbols() -> void:
	var b := Board.new(3)
	b.place(0, 1)
	b.place(1, 2)
	b.shield[0] = 1
	b.swap(0, 1)
	eq(b.owner[0], 2, "owner swapped")
	eq(b.owner[1], 1, "owner swapped")
	eq(b.shield[0], 0, "shield left cell 0")
	eq(b.shield[1], 1, "shield followed the symbol")


func test_board_dict_round_trip() -> void:
	var b := _b(4, [0, 5], [7])
	b.shield[5] = 1
	b.frozen_for[9] = 2
	var b2 := Board.from_dict(b.to_dict())
	eq(b2.owner, b.owner, "owner")
	eq(b2.shield, b.shield, "shield")
	eq(b2.frozen_for, b.frozen_for, "frozen")


func test_config_validation() -> void:
	eq(GameConfig.classic().validate(), "", "classic ok")
	eq(GameConfig.advanced(5, 4).validate(), "", "advanced ok")
	check(GameConfig.advanced(3, 3).validate() != "", "advanced needs >= 4x4")
	check(GameConfig.advanced(8, 3).validate() != "", "advanced max 7x7")
	check(GameConfig.advanced(4, 6).validate() != "", "win length max 5")
	check(GameConfig.advanced(4, 2).validate() != "", "win length min 3")
	check(GameConfig.advanced(4, 5).validate() != "", "win length cannot exceed the board")
	eq(GameConfig.advanced(5, 5).validate(), "", "5 on 5x5 ok")
	var c := GameConfig.classic()
	c.board_size = 4
	check(c.validate() != "", "classic is 3x3 only")


func test_config_dict_round_trip() -> void:
	var c := GameConfig.battle(6, 4)
	c.demon_level = GameConfig.Demon.CHAOS
	c.items_level = GameConfig.Items.LOTS
	var c2 := GameConfig.from_dict(c.to_dict())
	eq(c2.to_dict(), c.to_dict(), "config round trip")


func test_classic_full_game_through_controller() -> void:
	var c := ctrl(GameConfig.classic())
	play(c, [0, 3, 1, 4])
	eq(c.state.status, MatchState.Status.PLAYING, "still playing")
	var r := c.place(2)
	check(r["ok"], "winning move legal")
	eq(c.state.status, MatchState.Status.WON, "X won")
	eq(c.state.winner, 1, "winner is X")
	eq(c.state.win_cells, [0, 1, 2], "winning cells")
	check(has_event(r["events"], "win"), "win event emitted")
	check(not c.place(5)["ok"], "no moves after the match ended")
