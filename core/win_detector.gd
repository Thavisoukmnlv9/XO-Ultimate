class_name WinDetector
extends RefCounted
## N-in-a-row detection (rows, columns, both diagonals) for any board size and any number of players.
##
## Two ways to look:
##  * line_for(): a full scan for one player (small boards, tests, the reference answer).
##  * line_through(): only the 4 lines through one cell. A line can only APPEAR where a symbol
##    arrived (a placement or a Swap), so checking the changed cells is enough and is what big boards
##    use. Tests check the two always agree.

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
## Boards up to this size are always scanned in full (cheap, and identical to the original rules).
const FULL_SCAN_MAX := 7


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


## The run of `player` through `cell` that is at least win_len long (first direction found), or [].
static func line_through(board: Board, cell: int, player: int, win_len: int) -> Array:
	if board.owner[cell] != player:
		return []
	for d in DIRS:
		var run := _run(board, cell, player, d)
		if run.size() >= win_len:
			return run
	return []


## Length of the longest run through `cell` for `player` (0 if the cell is not theirs).
static func longest_through(board: Board, cell: int, player: int) -> int:
	if board.owner[cell] != player:
		return 0
	var best := 0
	for d in DIRS:
		best = maxi(best, _run(board, cell, player, d).size())
	return best


## The whole run of `player` through `cell` along `d`, ordered from its start.
static func _run(board: Board, cell: int, player: int, d: Vector2i) -> Array:
	var x := board.x_of(cell)
	var y := board.y_of(cell)
	var sx := x
	var sy := y
	while board.in_bounds(sx - d.x, sy - d.y) and board.owner[board.idx(sx - d.x, sy - d.y)] == player:
		sx -= d.x
		sy -= d.y
	var run: Array = []
	while board.in_bounds(sx, sy) and board.owner[board.idx(sx, sy)] == player:
		run.append(board.idx(sx, sy))
		sx += d.x
		sy += d.y
	return run


## Longest run anywhere on the board for `player`: {"length": int, "cells": Array}.
static func longest_run(board: Board, player: int) -> Dictionary:
	var best: Array = []
	for i in board.count():
		if board.owner[i] != player:
			continue
		for d in DIRS:
			var px: int = board.x_of(i) - d.x
			var py: int = board.y_of(i) - d.y
			if board.in_bounds(px, py) and board.owner[board.idx(px, py)] == player:
				continue
			var run := _run(board, i, player, d)
			if run.size() > best.size():
				best = run
	return {"length": best.size(), "cells": best}


## Who has a line after an action? `order` lists the seats to consider, the ACTING seat first, then
## the others in turn order: if several players hold a line at once (after a Swap or a Bomb), the
## first one in that order wins - a fixed, documented tie-break. `touched` are the cells whose
## symbols changed; on big boards only lines through them are checked.
## (Two-player callers may pass just `acting`; the other seat is 3 - acting.)
static func check(board: Board, win_len: int, acting: int, order: Array = [], touched: Array = []) -> Dictionary:
	if order.is_empty():
		order = [acting, 3 - acting]
	var full := touched.is_empty() or board.size <= FULL_SCAN_MAX
	for p in order:
		var cells: Array = []
		if full:
			cells = line_for(board, p, win_len)
		else:
			for c in touched:
				cells = line_through(board, c, p, win_len)
				if not cells.is_empty():
					break
		if not cells.is_empty():
			return {"winner": p, "cells": cells}
	return {"winner": 0, "cells": []}


## Would `player` have a line if they placed on `cell`? Used by the AI, the spawner and tests.
## (Only the lines through `cell` are checked: a line elsewhere would already have ended the match.)
static func wins_by_placing(board: Board, cell: int, player: int, win_len: int) -> bool:
	if board.owner[cell] != 0:
		return false
	board.owner[cell] = player
	var res := false
	for d in DIRS:
		if _run_len(board, cell, player, d) >= win_len:
			res = true
			break
	board.owner[cell] = 0
	return res


static func _run_len(board: Board, cell: int, player: int, d: Vector2i) -> int:
	var x := board.x_of(cell)
	var y := board.y_of(cell)
	var n := 1
	for sgn in [1, -1]:
		var cx: int = x + d.x * sgn
		var cy: int = y + d.y * sgn
		while board.in_bounds(cx, cy) and board.owner[board.idx(cx, cy)] == player:
			n += 1
			cx += d.x * sgn
			cy += d.y * sgn
	return n
