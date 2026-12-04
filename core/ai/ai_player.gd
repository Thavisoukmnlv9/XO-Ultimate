class_name AIPlayer
extends RefCounted
## CPU opponent for the two-player modes. It only ever sees a PublicView, so it cannot cheat by
## reading hidden items. (Party matches with more players or big boards use PartyAI.)
##   EASY   random, sometimes grabs a win or a block
##   NORMAL one-ply heuristic, uses items when they clearly help
##   HARD   perfect minimax on 3x3; two-ply alpha-beta on bigger boards; sharper item use

enum Level { EASY, NORMAL, HARD }

const WEIGHT := [0.0, 1.0, 8.0, 60.0, 500.0, 5000.0, 50000.0]
const WIN_SCORE := 1000000.0

var level: int = Level.NORMAL
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(lvl: int = Level.NORMAL, seed_value: int = 0) -> void:
	level = lvl
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


## {"item": slot or -1, "targets": Array, "cell": int}  - item (if any) is used BEFORE placing.
func choose_action(view: Dictionary) -> Dictionary:
	var board := PublicView.board_of(view)
	var me: int = view["current"]
	var wl: int = view["win_length"]
	var action := {"item": -1, "targets": [], "cell": -1}
	if level >= Level.NORMAL and not view["item_used"]:
		var plan := _choose_item(view, board, me, wl)
		if plan["slot"] >= 0:
			action["item"] = plan["slot"]
			action["targets"] = plan["targets"]
			_simulate_item(board, plan["item"], plan["targets"], me)
	action["cell"] = _choose_cell(board, me, wl)
	return action


# ------------------------------------------------------------------ placement
func _legal(board: Board, me: int) -> Array:
	var out: Array = []
	for i in board.count():
		if board.can_place(i, me):
			out.append(i)
	return out


func _choose_cell(board: Board, me: int, wl: int) -> int:
	var legal := _legal(board, me)
	if legal.is_empty():
		return -1
	var opp := 3 - me
	var take_win := level >= Level.NORMAL or rng.randf() < 0.7
	var do_block := level >= Level.NORMAL or rng.randf() < 0.5
	if take_win:
		for c in legal:
			if WinDetector.wins_by_placing(board, c, me, wl):
				return c
	if do_block:
		for c in legal:
			if board.can_place(c, opp) and WinDetector.wins_by_placing(board, c, opp, wl):
				return c
	if level == Level.EASY:
		return legal[rng.randi_range(0, legal.size() - 1)]
	if level == Level.HARD and board.size == 3:
		return _minimax_root(board, me, wl, legal)
	var scored: Array = []
	for c in legal:
		var s := cell_value(board, c, me, wl) + 1.05 * cell_value(board, c, opp, wl)
		s += _centre_bonus(board, c) + rng.randf() * (0.6 if level == Level.NORMAL else 0.05)
		scored.append([s, c])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	if level == Level.NORMAL:
		return scored[0][1]
	# HARD on big boards: look two plies ahead on the best few candidates.
	var best_c: int = scored[0][1]
	var best_v := -INF
	for k in mini(8, scored.size()):
		var c: int = scored[k][1]
		board.owner[c] = me
		var worst := INF
		var replies := _legal(board, opp)
		var rs: Array = []
		for r in replies:
			rs.append([cell_value(board, r, opp, wl) + 1.05 * cell_value(board, r, me, wl), r])
		rs.sort_custom(func(a, b): return a[0] > b[0])
		for j in mini(8, rs.size()):
			board.owner[rs[j][1]] = opp
			worst = minf(worst, evaluate(board, me, wl))
			board.owner[rs[j][1]] = 0
		if replies.is_empty():
			worst = evaluate(board, me, wl)
		board.owner[c] = 0
		if worst > best_v:
			best_v = worst
			best_c = c
	return best_c


func _centre_bonus(board: Board, c: int) -> float:
	var mid := (board.size - 1) / 2.0
	return 0.5 - 0.1 * (absf(board.x_of(c) - mid) + absf(board.y_of(c) - mid))


func _minimax_root(board: Board, me: int, wl: int, legal: Array) -> int:
	var best_c: int = legal[0]
	var best_v := -INF
	var order := legal.duplicate()
	order.sort_custom(func(a, b): return _centre_bonus(board, a) > _centre_bonus(board, b))
	for c in order:
		board.owner[c] = me
		var v := -_negamax(board, 3 - me, me, wl, -INF, INF, 1)
		board.owner[c] = 0
		if v > best_v:
			best_v = v
			best_c = c
	return best_c


## Score from the viewpoint of `to_move`; `root` is the player the search is for.
func _negamax(board: Board, to_move: int, root: int, wl: int, alpha: float, beta: float, depth: int) -> float:
	var last := 3 - to_move
	if not WinDetector.line_for(board, last, wl).is_empty():
		return -(WIN_SCORE - depth)
	var empties := board.empty_cells()
	if empties.is_empty():
		return 0.0
	var best := -INF
	for c in empties:
		board.owner[c] = to_move
		var v := -_negamax(board, 3 - to_move, root, wl, -beta, -alpha, depth + 1)
		board.owner[c] = 0
		best = maxf(best, v)
		alpha = maxf(alpha, v)
		if alpha >= beta:
			break
	return best


# ------------------------------------------------------------------ evaluation
## Sum of the line potential a stone of `player` on `cell` would add or keep alive.
static func cell_value(board: Board, cell: int, player: int, wl: int) -> float:
	var opp := 3 - player
	var cx := board.x_of(cell)
	var cy := board.y_of(cell)
	var total := 0.0
	for d in WinDetector.DIRS:
		for off in range(wl):
			var sx: int = cx - d.x * off
			var sy: int = cy - d.y * off
			var ex: int = sx + d.x * (wl - 1)
			var ey: int = sy + d.y * (wl - 1)
			if not board.in_bounds(sx, sy) or not board.in_bounds(ex, ey):
				continue
			var mine := 0
			var blocked := false
			for k in range(wl):
				var o := board.owner[board.idx(sx + d.x * k, sy + d.y * k)]
				if o == opp:
					blocked = true
					break
				if o == player:
					mine += 1
			if blocked:
				continue
			total += WEIGHT[mini(mine + 1, WEIGHT.size() - 1)] - WEIGHT[mini(mine, WEIGHT.size() - 1)]
	return total


## Whole-board heuristic from `me`'s viewpoint (positive = good for me).
static func evaluate(board: Board, me: int, wl: int) -> float:
	var opp := 3 - me
	var score := 0.0
	for y in board.size:
		for x in board.size:
			for d in WinDetector.DIRS:
				var ex: int = x + d.x * (wl - 1)
				var ey: int = y + d.y * (wl - 1)
				if not board.in_bounds(ex, ey):
					continue
				var a := 0
				var b := 0
				for k in range(wl):
					var o := board.owner[board.idx(x + d.x * k, y + d.y * k)]
					if o == me:
						a += 1
					elif o == opp:
						b += 1
				if a > 0 and b > 0:
					continue
				if a == wl:
					score += WIN_SCORE
				elif b == wl:
					score -= WIN_SCORE
				elif a > 0:
					score += WEIGHT[mini(a, 6)]
				elif b > 0:
					score -= WEIGHT[mini(b, 6)] * 1.05
	return score


# ------------------------------------------------------------------ items
func _simulate_item(board: Board, item: int, targets: Array, me: int) -> void:
	match item:
		ItemTypes.Item.LASER:
			if board.shield[targets[0]] == 1:
				board.shield[targets[0]] = 0
			else:
				board.clear(targets[0])
		ItemTypes.Item.SHIELD:
			board.shield[targets[0]] = 1
		ItemTypes.Item.SWAP:
			board.swap(targets[0], targets[1])
		ItemTypes.Item.FREEZE:
			board.frozen_by[targets[0]] = me


func _choose_item(view: Dictionary, board: Board, me: int, wl: int) -> Dictionary:
	var none := {"slot": -1, "item": 0, "targets": []}
	var inv: Array = view["inventories"][me]
	if inv.is_empty():
		return none
	var opp := 3 - me
	var base := evaluate(board, me, wl)
	var threshold := 40.0 if level == Level.NORMAL else 12.0
	var best := none
	var best_gain := threshold
	for slot in inv.size():
		var item: int = inv[slot]
		if view["energy_enabled"] and int(view["energy"][me]) < ItemTypes.cost_of(item):
			continue
		match item:
			ItemTypes.Item.LASER:
				for c in board.cells_of(opp):
					var b2 := board.copy()
					_simulate_item(b2, item, [c], me)
					var gain := evaluate(b2, me, wl) - base
					if gain > best_gain:
						best_gain = gain
						best = {"slot": slot, "item": item, "targets": [c]}
			ItemTypes.Item.SWAP:
				for a in board.cells_of(me):
					for c in board.cells_of(opp):
						var b2 := board.copy()
						_simulate_item(b2, item, [a, c], me)
						var gain := evaluate(b2, me, wl) - base
						if gain > best_gain:
							best_gain = gain
							best = {"slot": slot, "item": item, "targets": [a, c]}
			ItemTypes.Item.SHIELD:
				for c in board.cells_of(me):
					if board.shield[c] == 1:
						continue
					# Shield stones that anchor my strongest lines.
					var gain := cell_value(board, c, me, wl) * 0.35
					if gain > best_gain:
						best_gain = gain
						best = {"slot": slot, "item": item, "targets": [c]}
			ItemTypes.Item.FREEZE:
				for c in board.empty_cells():
					if board.frozen_by[c] != 0 or not board.is_open(c):
						continue
					var gain := cell_value(board, c, opp, wl) * 0.7
					if WinDetector.wins_by_placing(board, c, opp, wl):
						gain += 400.0
					if gain > best_gain:
						best_gain = gain
						best = {"slot": slot, "item": item, "targets": [c]}
	return best
