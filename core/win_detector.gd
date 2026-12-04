class_name WinDetector
extends RefCounted
## N-in-a-row detection (rows, columns, both diagonals) for any board size.

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]


## The cells of the first winning run of `player` (empty array when none).
## A run longer than win_len counts and is returned whole.
static func line_for(board: Board, player: int, win_len: int) -> Array:
	for i in board.count():
		if board.owner[i] != player:
			continue
		var x := board.x_of(i)
		var y := board.y_of(i)
		for d in DIRS:
			var px: int = x - d.x
			var py: int = y - d.y
			if board.in_bounds(px, py) and board.owner[board.idx(px, py)] == player:
				continue # not the start of this run
			var run: Array = []
			var cx: int = x
			var cy: int = y
			while board.in_bounds(cx, cy) and board.owner[board.idx(cx, cy)] == player:
				run.append(board.idx(cx, cy))
				cx += d.x
				cy += d.y
			if run.size() >= win_len:
				return run
	return []


## Who has a line after an action by `acting`?
## If both players do (e.g. after a Swap or Bomb), the acting player wins: a fixed, documented tie-break.
static func check(board: Board, win_len: int, acting: int) -> Dictionary:
	var other := 3 - acting
	var mine := line_for(board, acting, win_len)
	if not mine.is_empty():
		return {"winner": acting, "cells": mine}
	var theirs := line_for(board, other, win_len)
	if not theirs.is_empty():
		return {"winner": other, "cells": theirs}
	return {"winner": 0, "cells": []}


## Would `player` have a line if they placed on `cell`? Used by the AI and for tests.
static func wins_by_placing(board: Board, cell: int, player: int, win_len: int) -> bool:
	if board.owner[cell] != 0:
		return false
	board.owner[cell] = player
	var res := not line_for(board, player, win_len).is_empty()
	board.owner[cell] = 0
	return res
