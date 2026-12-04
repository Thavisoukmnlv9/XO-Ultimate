class_name SpawnDirector
extends RefCounted
## Party mode: lays out hidden items and obstacles at the start and keeps topping them up as rounds
## pass. Host-only and private (it writes `state.hidden` and `state.spawn`, which never leave core/).
##
## Three independent controls:
##   1. overall density   GameConfig.item_density / obstacle_density: target share of open cells
##   2. weight per kind   relative chance among the kinds that are eligible right now
##   3. active limits     per kind ("cap") and overall (item_limit / obstacle_limit)
## A kind is eligible when it is enabled, has weight > 0, is under its cap and its interval has
## elapsed. Weights are normalised over the eligible kinds only, so zero-weight, disabled and
## capped kinds never spawn and never distort the others.
##
## Fairness: nothing spawns on a cell where any player would complete a line by placing ("hot"
## cells), extra-turn items never spawn next to one, and nothing spawns on symbols, obstacles,
## other hidden things or frozen cells.

const EXTRA_KINDS := [ItemTypes.Item.EXTRA1, ItemTypes.Item.EXTRA2]


static func initial(s: MatchState) -> void:
	s.spawn = {"i": {}, "o": {}}
	var cfg := s.config
	for k in cfg.enabled_obstacles():
		s.spawn["o"][k] = 0
	if cfg.items_enabled:
		for id in cfg.enabled_items():
			s.spawn["i"][id] = 0
	var ev: Array = []
	_fill(s, ev, true)
	# after the opening layout every kind waits its own interval
	for group in ["o", "i"]:
		for k in s.spawn[group]:
			s.spawn[group][k] = s.round_no + _interval(s, group, k)


## A new round: top up toward the targets. Visible obstacles add events; hidden things add none.
static func tick(s: MatchState, ev: Array) -> void:
	if not s.config.is_party() or s.spawn.is_empty():
		return
	_fill(s, ev, false)


static func _fill(s: MatchState, ev: Array, opening: bool) -> void:
	var hot := hot_cells(s)
	var per_round := 999 if opening else 1 + s.players() / 3
	var n := 0
	while n < per_round and active_obstacles(s) < obstacle_target(s):
		var k := _pick(s, "o", opening)
		if k < 0 or not _spawn_obstacle(s, k, hot, ev):
			break
		n += 1
	n = 0
	while n < per_round and active_items(s) < item_target(s):
		var id := _pick(s, "i", opening)
		if id < 0 or not _spawn_hidden(s, id, hot):
			break
		n += 1


## Most hidden items wanted right now.
static func item_target(s: MatchState) -> int:
	if not s.config.items_enabled:
		return 0
	var open := s.board.open_cells().size()
	return mini(s.config.item_limit(), int(round(open * s.config.item_density)))


static func obstacle_target(s: MatchState) -> int:
	if not s.config.obstacles_enabled:
		return 0
	return mini(s.config.obstacle_limit(), int(round(s.board.count() * s.config.obstacle_density)))


static func active_items(s: MatchState) -> int:
	var n := 0
	for c in s.hidden:
		if int(s.hidden[c]) != ItemTypes.Item.TRAP:
			n += 1
	return n


static func active_obstacles(s: MatchState) -> int:
	var n := 0
	for k in Obstacles.kinds():
		n += Obstacles.active_count(s, k)
	return n


static func _count_hidden(s: MatchState, id: int) -> int:
	var n := 0
	for c in s.hidden:
		if int(s.hidden[c]) == id:
			n += 1
	return n


## Pick a kind from `group` ("i" items, "o" obstacles), or -1 if none is eligible.
static func _pick(s: MatchState, group: String, ignore_timers: bool) -> int:
	var weights := {}
	for k in s.spawn.get(group, {}):
		if not ignore_timers and int(s.spawn[group][k]) > s.round_no:
			continue
		var e: Dictionary = _entry(s, group, k)
		var cap := int(e.get("cap", 0))
		var active := _count_hidden(s, k) if group == "i" else Obstacles.active_count(s, k)
		if cap > 0 and active >= cap:
			continue
		var w := float(e.get("w", 0))
		if group == "i":
			w *= float(ItemDef.RARITY_MULT.get(int(e.get("rarity", 0)), 1.0))
		if w > 0.0 and bool(e.get("on", false)):
			weights[k] = w
	return pick_weighted(weights, s.rng)


## Weighted choice: P(k) = w_k / sum(w). Returns -1 for an empty or all-zero table.
static func pick_weighted(weights: Dictionary, rng: RandomNumberGenerator) -> int:
	var keys := weights.keys()
	keys.sort()   # deterministic for a given seed
	var total := 0.0
	for k in keys:
		total += maxf(0.0, float(weights[k]))
	if total <= 0.0:
		return -1
	var r := rng.randf() * total
	for k in keys:
		var w := maxf(0.0, float(weights[k]))
		if w <= 0.0:
			continue
		if r < w:
			return int(k)
		r -= w
	for k in range(keys.size() - 1, -1, -1):
		if float(weights[keys[k]]) > 0.0:
			return int(keys[k])
	return -1


static func _entry(s: MatchState, group: String, k: int) -> Dictionary:
	return s.config.item_pool.get(k, {}) if group == "i" else s.config.obstacle_pool.get(k, {})


static func _interval(s: MatchState, group: String, k: int) -> int:
	var e := _entry(s, group, k)
	var lo := int(e.get("min", 0))
	var hi := maxi(lo, int(e.get("max", lo)))
	return s.rng.randi_range(lo, hi)


## Cells where some active player would complete a line by placing.
static func hot_cells(s: MatchState) -> Dictionary:
	var hot := {}
	var b := s.board
	var seats := s.turn.active()
	for c in b.count():
		if not b.is_open(c):
			continue
		for p in seats:
			if WinDetector.wins_by_placing(b, c, p, s.config.win_length):
				hot[c] = true
				break
	return hot


static func _near_hot(b: Board, c: int, hot: Dictionary) -> bool:
	for n in b.neighbors8(c):
		if hot.has(n):
			return true
	return false


## Free cells for a new hidden thing or obstacle, shuffled; spread-out cells first.
static func _candidates(s: MatchState, hot: Dictionary, avoid_hot_ring: bool) -> Array:
	var b := s.board
	var cells: Array = []
	for c in b.count():
		if b.owner[c] != 0 or b.cell_kind[c] != Obstacles.Kind.NONE or b.zone[c] != 0:
			continue
		if b.frozen_by[c] != 0 or s.hidden.has(c) or hot.has(c):
			continue
		if avoid_hot_ring and _near_hot(b, c, hot):
			continue
		cells.append(c)
	cells = ItemGenerator.shuffled(cells, s.rng)
	var spread: Array = []
	var rest: Array = []
	for c in cells:
		var lonely := true
		for n in b.neighbors8(c):
			if s.hidden.has(n) or b.cell_kind[n] != Obstacles.Kind.NONE:
				lonely = false
				break
		(spread if lonely else rest).append(c)
	return spread + rest


static func _spawn_hidden(s: MatchState, id: int, hot: Dictionary) -> bool:
	var cells := _candidates(s, hot, id in EXTRA_KINDS)
	if cells.is_empty():
		return false
	s.hidden[cells[0]] = id
	var group := "o" if id == ItemTypes.Item.TRAP else "i"
	s.spawn[group][id] = s.round_no + maxi(1, _interval(s, group, id))
	return true


static func _spawn_obstacle(s: MatchState, kind: int, hot: Dictionary, ev: Array) -> bool:
	if kind == Obstacles.Kind.TRAP:
		return _spawn_hidden(s, ItemTypes.Item.TRAP, hot)
	var b := s.board
	var e: Dictionary = _entry(s, "o", kind)
	var timer := maxi(1, int(e.get("timer", 1))) if Obstacles.is_temporary(kind) else 0
	var cell := -1
	if kind == Obstacles.Kind.ZONE:
		# a zone may cover symbols (it is telegraphed), but never overlaps another zone
		var order: Array = []
		for c in b.count():
			order.append(c)
		for c in ItemGenerator.shuffled(order, s.rng):
			var clear := b.zone[c] == 0
			for n in b.neighbors8(c):
				if b.zone[n] != 0:
					clear = false
			if clear:
				cell = c
				break
	else:
		var cells := _candidates(s, hot, false)
		if not cells.is_empty():
			cell = cells[0]
	if cell < 0:
		return false
	Obstacles.add(s, kind, cell, timer, ev)
	s.spawn["o"][kind] = s.round_no + maxi(1, _interval(s, "o", kind))
	return true
