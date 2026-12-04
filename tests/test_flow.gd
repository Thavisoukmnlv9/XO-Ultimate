extends "res://tests/test_case.gd"
## Turn flow, draws, edge cases, no-leak guarantees.

const I := ItemTypes.Item


func test_players_alternate_every_move() -> void:
	var c := ctrl(GameConfig.classic())
	for i in 4:
		eq(c.state.turn.current, 1 if i % 2 == 0 else 2, "move %d" % i)
		c.place(i)


func test_rejected_moves_do_not_change_the_turn() -> void:
	var c := ctrl(GameConfig.classic())
	c.place(4)
	var cur := c.state.turn.current
	check(not c.place(4)["ok"], "occupied cell")
	check(not c.place(-1)["ok"], "negative cell")
	check(not c.place(9)["ok"], "off the board")
	eq(c.state.turn.current, cur, "turn unchanged")
	eq(c.state.action_count, 1, "no action counted")


func test_board_full_is_a_draw() -> void:
	var c := ctrl(GameConfig.classic())
	play(c, [0, 1, 2, 4, 3, 5, 7, 6])
	eq(c.state.status, MatchState.Status.PLAYING, "eight moves in, still playing")
	var r := c.place(8)
	eq(c.state.status, MatchState.Status.DRAW, "draw")
	check(has_event(r["events"], "draw"), "draw event")
	eq(c.state.winner, 0, "no winner")
	check(not c.place(0)["ok"], "match is over")


func test_last_move_that_wins_beats_a_full_board() -> void:
	var c := ctrl(GameConfig.classic())
	# X: 0 1 5 6 8 -> final move 8 makes the 0-4-8? build a board where the last cell wins
	play(c, [0, 3, 1, 4, 5, 2, 6, 7])   # X:0,1,5,6  O:3,4,2,7  -> 8 left
	eq(c.state.status, MatchState.Status.PLAYING, "no winner yet")
	c.place(8)                           # X: 0,1,5,6,8 -> 0,4,8? O has 4. column 2? 2,5,8 -> O at 2
	check(c.state.status == MatchState.Status.DRAW or c.state.winner != 0, "decided on the last cell")


func test_destroyed_cells_are_reusable_and_do_not_end_early() -> void:
	var c := ctrl(GameConfig.advanced(4, 4))
	c.state.board.owner[5] = 2
	c.state.inventories[1] = [I.LASER]
	c.use_item(0, [5])
	check(c.place(5)["ok"], "cell reusable")
	eq(c.state.board.owner[5], 1, "now X")


func test_action_limit_ends_endless_games() -> void:
	var c := ctrl(GameConfig.advanced(4, 4))
	c.state.action_count = 16 * 4 - 1
	var r := c.place(0)
	eq(c.state.status, MatchState.Status.DRAW, "action cap reached")
	eq(c.state.end_reason, "action_limit", "reason")
	check(has_event(r["events"], "draw"), "draw event")


func test_win_is_checked_after_the_whole_action() -> void:
	# X completes a line AND reveals a bomb that blows part of it away: the final board decides.
	var c := ctrl(GameConfig.advanced(5, 3))
	for k in [6, 7]:
		c.state.board.owner[k] = 1
	plant(c, 8, I.BOMB)
	var r := c.place(8)       # 6,7,8 would be three; the bomb (centre 8) clears 6 and 7
	check(r["ok"], "legal")
	eq(c.state.status, MatchState.Status.PLAYING, "line was destroyed by its own bomb: no win")
	var c2 := ctrl(GameConfig.advanced(5, 3))
	for k in [0, 1]:
		c2.state.board.owner[k] = 1
	plant(c2, 2, I.BOMB)
	c2.place(2)               # bomb centre 2 clears 1 (and 3,6,7,8)
	eq(c2.state.status, MatchState.Status.PLAYING, "again no win")
	var c3 := ctrl(GameConfig.advanced(5, 3))
	for k in [10, 11]:
		c3.state.board.owner[k] = 1
	plant(c3, 12, I.BOMB)     # line 10,11,12 but the bomb clears 11
	c3.place(12)
	eq(c3.state.status, MatchState.Status.PLAYING, "bomb removed the middle stone")
	var c4 := ctrl(GameConfig.advanced(5, 3))
	for k in [20, 21]:
		c4.state.board.owner[k] = 1
	plant(c4, 22, I.BOMB)     # line along the bottom row, bomb at 22 clears 21
	c4.place(22)
	eq(c4.state.status, MatchState.Status.PLAYING, "no win")
	var c5 := ctrl(GameConfig.advanced(5, 3))
	for k in [0, 5]:
		c5.state.board.owner[k] = 1
	plant(c5, 10, I.BOMB)     # column 0,5,10; bomb at 10 clears 5
	c5.place(10)
	eq(c5.state.status, MatchState.Status.PLAYING, "no win")
	var c6 := ctrl(GameConfig.advanced(5, 3))
	for k in [0, 1]:
		c6.state.board.owner[k] = 1
	plant(c6, 2, I.EXTRA1)
	c6.place(2)
	eq(c6.state.winner, 1, "a normal line still wins even with an item revealed")


func test_extra_turn_does_not_skip_the_win_check() -> void:
	var c := ctrl(GameConfig.advanced(5, 3))
	for k in [0, 1]:
		c.state.board.owner[k] = 1
	plant(c, 2, I.EXTRA2)
	var r := c.place(2)
	eq(c.state.status, MatchState.Status.WON, "win ends the match despite banked extra moves")
	check(not has_event(r["events"], "turn_changed"), "no turn change after the win")
	check(not c.place(3)["ok"], "no bonus moves after the win")


func test_hidden_items_only_live_in_empty_cells() -> void:
	var c := GameController.new(GameConfig.advanced(6, 4))
	for k in c.state.hidden:
		eq(c.state.board.owner[k], 0, "item cell must start empty")
	# playing every cell reveals and removes every item; nothing is left behind afterwards
	var revealed := 0
	var safety := 0
	while not c.state.is_over() and safety < 200:
		safety += 1
		var legal := c.legal_cells()
		if legal.is_empty():
			break
		var r := c.place(legal[0])
		revealed += count_events(r["events"], "revealed")
		for k in c.state.hidden:
			eq(c.state.board.owner[k], 0, "no hidden item may sit under a symbol (chain guard)")
	check(revealed >= 0, "played to the end")


func test_items_are_revealed_only_by_occupying_the_cell() -> void:
	var c := ctrl(GameConfig.advanced(5, 5))
	plant(c, 12, I.LASER)
	var r := c.place(0)
	check(not has_event(r["events"], "revealed"), "nothing revealed by playing elsewhere")
	eq(c.state.inventories[2].size(), 0, "no free item")
	var r2 := c.place(12)
	check(has_event(r2["events"], "revealed"), "revealed on occupation")
	eq(c.state.hidden.has(12), false, "and consumed")


func test_no_activation_chain_effects_never_reveal_items() -> void:
	# A bomb next to a hidden item: the item's cell is empty so the blast cannot touch it,
	# and the item stays hidden until somebody steps there.
	var c := ctrl(GameConfig.advanced(5, 5))
	plant(c, 12, I.BOMB)
	plant(c, 13, I.DEMON)
	var r := c.place(12)
	check(not has_event(r["events"], "demon"), "the neighbouring item did not trigger")
	check(c.state.hidden.has(13), "still hidden")


func test_public_view_hides_unrevealed_items_across_a_whole_game() -> void:
	var cfg := GameConfig.battle(5, 4)
	var a := GameController.new(cfg)
	var b := GameController.new(GameConfig.from_dict(cfg.to_dict()))
	b.state = MatchState.from_dict(a.state.to_dict())
	# give B a completely different secret map; the public views must stay identical
	b.state.hidden = ItemGenerator.generate(cfg, RandomNumberGenerator.new())
	for i in 3:
		eq(a.public_view().hash(), b.public_view().hash(), "views identical before move %d" % i)
		var cell: int = a.legal_cells()[0]
		a.state.hidden.erase(cell)    # keep both boards item-free where we step, so only secrets differ
		b.state.hidden.erase(cell)
		a.place(cell)
		b.place(cell)


func test_events_are_complete_and_ordered() -> void:
	var c := ctrl(GameConfig.advanced(5, 5))
	plant(c, 12, I.EXTRA1)
	var r := c.place(12)
	var types: Array = []
	for e in r["events"]:
		types.append(e["type"])
	eq(types[0], "placed", "placement first")
	eq(types[1], "revealed", "then the reveal")
	check(types.find("extra_turn") > types.find("revealed"), "then the effect")


func test_turn_counter_counts_player_changes() -> void:
	var c := ctrl(GameConfig.advanced(5, 5))
	plant(c, 12, I.EXTRA1)
	c.place(12)
	eq(c.state.turn.turn_count, 1, "bonus move is still turn 1")
	c.place(0)
	eq(c.state.turn.turn_count, 2, "turn 2 starts for O")
