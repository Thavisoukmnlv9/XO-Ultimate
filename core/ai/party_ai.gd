class_name PartyAI
extends RefCounted
## CPU player for Party matches (2-8 players, boards up to 20x20, obstacles). Like AIPlayer it only
## reads a PublicView, so it never knows where items or traps are hidden.
##
## One pass over every "window" (win_length cells in a row, any direction) builds, for every seat:
##   value[p][c]  how much a symbol of p on empty cell c would add to p's open windows
##   wins[p]      cells where p completes a line right now
##   weight[c]    how much the symbol already on c matters to its owner's open windows
## That is linear in the board size, so a decision on 20x20 with 8 players takes a few ms.
## Opponents are weighted by how soon they move: the next seat matters most.

enum Level { EASY, NORMAL, HARD }

const WEIGHT := [0.0, 1.0, 8.0, 60.0, 500.0, 5000.0, 50000.0]

var level: int = Level.NORMAL
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(lvl: int = Level.NORMAL, seed_value: int = 0) -> void:
	level = lvl
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


## {"item": slot or -1, "targets": Array, "cell": int} - the item (if any) is used BEFORE placing.
func choose_action(view: Dictionary) -> Dictionary:
	var board := PublicView.board_of(view)
	var me: int = int(view["current"])
	var wl: int = int(view["win_length"])
	var seats := _order(view, me)
	var action := {"item": -1, "targets": [], "cell": -1}
	var maps := analyse(board, wl, seats)
	if level >= Level.NORMAL and not bool(view.get("item_used", false)):
		var plan := _choose_item(view, board, me, wl, seats, maps)
		if int(plan["slot"]) >= 0:
			action["item"] = plan["slot"]
			action["targets"] = plan["targets"]
			ItemRegistry.get_def(int(plan["item"])).simulate(board, me, plan["targets"])
			maps = analyse(board, wl, seats)
	action["cell"] = _choose_cell(board, me, seats, maps)
	return action


## Active seats starting with `me`, in turn order.
static func _order(view: Dictionary, me: int) -> Array:
	var n := int(view.get("players", 2))
	var out := {}
	for s in view.get("out", []):
		out[int(s)] = true
	var o: Array = []
	for k in n:
		var s := (me - 1 + k) % n + 1
		if not out.has(s):
			o.append(s)
	return o


## The window pass. Returns {"value": {p: Array}, "wins": {p: Array},
## "weight": Array, "near": {p: Array}} where near[p] are cells that would give p
## (win_length - 1) in an open window (a threat).
static func analyse(board: Board, wl: int, seats: Array) -> Dictionary:
	var n := board.count()
	var value := {}
	var wins := {}
	var near := {}
	var idx := {}
	for p in seats:
		var v: Array = []
		v.resize(n)
		v.fill(0.0)
		value[p] = v
		wins[p] = {}
		near[p] = {}
		idx[p] = true
	var weight: Array = []
	weight.resize(n)
	weight.fill(0.0)
	var base: Array = []
	base.resize(n)
	base.fill(0.0)
	var w_max := WEIGHT.size() - 1
	var cells := PackedInt32Array()
	cells.resize(wl)
	for y in board.size:
		for x in board.size:
			for d in WinDetector.DIRS:
				var ex: int = x + d.x * (wl - 1)
				var ey: int = y + d.y * (wl - 1)
				if not board.in_bounds(ex, ey):
					continue
				var who := 0
				var mixed := false
				var stones := 0
				var empty := 0
				var last_empty := -1
				for k in wl:
					var c := board.idx(x + d.x * k, y + d.y * k)
					cells[k] = c
					var o := board.owner[c]
					if o == 0:
						if Obstacles.blocks(board.cell_kind[c]):
							mixed = true
							break
						empty += 1
						last_empty = c
					elif who == 0 or who == o:
						who = o
						stones += 1
					else:
						mixed = true
						break
				if mixed:
					continue
				if who == 0:
					for k in wl:
						base[cells[k]] += WEIGHT[1]
					continue
				if not idx.has(who):
					continue   # a knocked-out seat's stones only block
				var gain: float = WEIGHT[mini(stones + 1, w_max)] - WEIGHT[mini(stones, w_max)]
				var v: Array = value[who]   # Arrays are shared references: no copy
				for k in wl:
					var c := cells[k]
					if board.owner[c] == 0:
						v[c] += gain
					else:
						weight[c] += WEIGHT[mini(stones, w_max)]
				if empty == 1:
					wins[who][last_empty] = true
				elif empty == 2 and stones == wl - 2:
					for k in wl:
						if board.owner[cells[k]] == 0:
							near[who][cells[k]] = true
	for p in seats:
		var v: Array = value[p]
		for c in n:
			v[c] += base[c] * 0.15
	return {"value": value, "wins": wins, "weight": weight, "near": near}


# ------------------------------------------------------------------ placement
func _choose_cell(board: Board, me: int, seats: Array, maps: Dictionary) -> int:
	var legal: Array = []
	for i in board.count():
		if board.can_place(i, me):
			legal.append(i)
	if legal.is_empty():
		return -1
	var take_win := level >= Level.NORMAL or rng.randf() < 0.6
	var do_block := level >= Level.NORMAL or rng.randf() < 0.4
	if take_win:
		for c in _sorted_keys(maps["wins"][me]):
			if board.can_place(c, me):
				return c
	if do_block:
		# The next opponents' wins, nearest first (later seats may still be blocked by others).
		var reach := 1 if level == Level.EASY else (2 if level == Level.NORMAL else 3)
		for k in range(1, mini(seats.size(), reach + 1)):
			var q: int = seats[k]
			for c in _sorted_keys(maps["wins"][q]):
				if board.can_place(c, me) and board.can_place(c, q):
					return c
	var cands := _candidates(board, me, legal)
	if level == Level.EASY and rng.randf() < 0.5:
		return cands[rng.randi_range(0, cands.size() - 1)]
	var best := -1
	var best_s := -INF
	var noise := 0.35 if level == Level.NORMAL else (0.05 if level == Level.HARD else 1.0)
	for c in cands:
		var s := score_cell(board, c, me, seats, maps, level == Level.HARD)
		s *= 1.0 + rng.randf() * noise * 0.2
		s += rng.randf() * noise
		if s > best_s:
			best_s = s
			best = c
	return best if best >= 0 else legal[0]


static func score_cell(board: Board, c: int, me: int, seats: Array, maps: Dictionary, sharp: bool) -> float:
	var s: float = maps["value"][me][c]
	var w := 1.0
	for k in range(1, seats.size()):
		w *= 0.8
		s += maps["value"][seats[k]][c] * w * (1.1 if k == 1 else 1.0)
		if sharp and maps["near"][seats[k]].has(c):
			s += WEIGHT[3] * w
	if sharp and maps["near"][me].has(c):
		s += WEIGHT[3] * 0.8
	# environment: poisoned cells crumble, zones about to blow, black holes nearby
	if board.cell_kind[c] == Obstacles.Kind.POISON:
		s *= 0.5
	if board.zone[c] > 0:
		s *= 0.25 if board.zone[c] <= 1 else 0.6
	for nb in board.neighbors8(c):
		if board.cell_kind[nb] == Obstacles.Kind.BLACK_HOLE:
			s *= 0.6
			break
	var mid := (board.size - 1) / 2.0
	s += 0.3 - 0.02 * (absf(board.x_of(c) - mid) + absf(board.y_of(c) - mid))
	return s


## Legal cells near the action (within 2 of any symbol); the centre area on an empty board.
static func _candidates(board: Board, me: int, legal: Array) -> Array:
	var near := {}
	for i in board.count():
		if board.owner[i] == 0:
			continue
		var x := board.x_of(i)
		var y := board.y_of(i)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if board.in_bounds(x + dx, y + dy):
					var c := board.idx(x + dx, y + dy)
					if board.can_place(c, me):
						near[c] = true
	if not near.is_empty():
		return _sorted_keys(near)
	var mid := (board.size - 1) / 2.0
	var out := legal.duplicate()
	out.sort_custom(func(a, b):
		return absf(board.x_of(a) - mid) + absf(board.y_of(a) - mid) < absf(board.x_of(b) - mid) + absf(board.y_of(b) - mid))
	return out.slice(0, mini(9, out.size()))


static func _sorted_keys(d: Dictionary) -> Array:
	var k := d.keys()
	k.sort()
	return k


# ------------------------------------------------------------------ items
func _choose_item(view: Dictionary, board: Board, me: int, wl: int, seats: Array, maps: Dictionary) -> Dictionary:
	var none := {"slot": -1, "item": 0, "targets": []}
	var inv: Array = _side(view.get("inventories", {}), me, [])
	if inv.is_empty():
		return none
	var energy := int(_side(view.get("energy", {}), me, 0))
	var cds: Dictionary = _side(view.get("cooldowns", {}), me, {})
	var best := none
	var best_gain: float = WEIGHT[mini(maxi(wl - 1, 1), WEIGHT.size() - 1)] * (0.9 if level == Level.NORMAL else 0.6)
	var my_wins: Dictionary = maps["wins"][me]
	var next_wins: Dictionary = maps["wins"][seats[1]] if seats.size() > 1 else {}
	for slot in inv.size():
		var item := int(inv[slot])
		var d := ItemRegistry.get_def(item)
		if d == null or d.category != ItemDef.Category.COLLECTIBLE:
			continue
		if bool(view.get("energy_enabled", false)) and energy < d.cost:
			continue
		if int(cds.get(item, cds.get(str(item), 0))) > 0:
			continue
		if not my_wins.is_empty() and item != ItemTypes.Item.SHIELD:
			continue   # just win instead
		var plan := {}
		match item:
			ItemTypes.Item.LASER:
				plan = _best_enemy_cell(board, me, seats, maps)
			ItemTypes.Item.SHIELD:
				var t := -1
				var tv := 0.0
				for c in board.cells_of(me):
					if board.shield[c] == 0 and maps["weight"][c] > tv:
						tv = maps["weight"][c]
						t = c
				if t >= 0:
					plan = {"targets": [t], "gain": tv * 0.5}
			ItemTypes.Item.FREEZE:
				# two winning cells for the next player: freeze one, block the other by placing
				if next_wins.size() >= 2:
					var ks := _sorted_keys(next_wins)
					if board.frozen_by[ks[1]] == 0 and board.is_open(ks[1]):
						plan = {"targets": [ks[1]], "gain": WEIGHT[5]}
			ItemTypes.Item.BLACK_HOLE:
				plan = _best_hole(board, me, maps)
			ItemTypes.Item.SWAP:
				plan = _winning_swap(board, me, wl, maps)
		if not plan.is_empty() and float(plan["gain"]) > best_gain:
			# never waste a target the definition would refuse
			var ok := true
			for t in plan["targets"]:
				if t < 0 or t >= board.count():
					ok = false
			if ok:
				best_gain = float(plan["gain"])
				best = {"slot": slot, "item": item, "targets": plan["targets"]}
	return best


static func _best_enemy_cell(board: Board, me: int, seats: Array, maps: Dictionary) -> Dictionary:
	var rank := {}
	for k in range(1, seats.size()):
		rank[seats[k]] = pow(0.8, k - 1)
	var best := -1
	var bv := 0.0
	for c in board.count():
		var o := board.owner[c]
		if o == 0 or o == me or not rank.has(o):
			continue
		var v: float = maps["weight"][c] * float(rank[o]) * (0.4 if board.shield[c] == 1 else 1.0)
		if v > bv:
			bv = v
			best = c
	return {"targets": [best], "gain": bv} if best >= 0 else {}


static func _best_hole(board: Board, me: int, maps: Dictionary) -> Dictionary:
	var best := -1
	var bv := 0.0
	for c in board.count():
		if board.owner[c] != 0 or board.cell_kind[c] != Obstacles.Kind.NONE:
			continue
		var v := 0.0
		for nb in board.neighbors4(c):
			if board.owner[nb] == 0:
				continue
			var w: float = maps["weight"][nb] * (0.4 if board.shield[nb] == 1 else 1.0)
			v += -w * 1.5 if board.owner[nb] == me else w
		if v > bv:
			bv = v
			best = c
	return {"targets": [best], "gain": bv * 0.8} if best >= 0 else {}


## A swap that completes one of my lines right away: an enemy symbol sits in a window that is
## otherwise all mine; trade it for my least useful symbol outside that window.
static func _winning_swap(board: Board, me: int, wl: int, maps: Dictionary) -> Dictionary:
	for y in board.size:
		for x in board.size:
			for d in WinDetector.DIRS:
				var ex: int = x + d.x * (wl - 1)
				var ey: int = y + d.y * (wl - 1)
				if not board.in_bounds(ex, ey):
					continue
				var mine := 0
				var foe := -1
				var bad := false
				var win_cells := {}
				for k in wl:
					var c := board.idx(x + d.x * k, y + d.y * k)
					win_cells[c] = true
					var o := board.owner[c]
					if o == me:
						mine += 1
					elif o != 0 and foe < 0:
						foe = c
					else:
						bad = true
						break
				if bad or foe < 0 or mine != wl - 1:
					continue
				var give := -1
				var gv := INF
				for c in board.cells_of(me):
					if not win_cells.has(c) and maps["weight"][c] < gv:
						gv = maps["weight"][c]
						give = c
				if give >= 0:
					return {"targets": [give, foe], "gain": WEIGHT[6]}
	return {}


static func _side(d, p: int, fallback):
	if typeof(d) != TYPE_DICTIONARY:
		return fallback
	if d.has(p):
		return d[p]
	return d.get(str(p), fallback)
