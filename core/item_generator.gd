class_name ItemGenerator
extends RefCounted
## Builds the secret item map for one match: cell -> item.
## Fair by construction: positions are spread out (no two items adjacent where avoidable) and the
## item kinds come from a cycled, shuffled bag, so counts of each kind differ by at most one.


static func pool_for(cfg: GameConfig) -> Array:
	return ItemTypes.BATTLE_POOL.duplicate() if cfg.mode == GameConfig.Mode.BATTLE else ItemTypes.ADVANCED_POOL.duplicate()


static func generate(cfg: GameConfig, rng: RandomNumberGenerator) -> Dictionary:
	var items := {}
	if not cfg.uses_items():
		return items
	var n := cfg.item_count()
	var positions := _spread_positions(cfg.board_size, n, rng)
	var kinds := _balanced_kinds(pool_for(cfg), n, rng)
	for i in positions.size():
		items[positions[i]] = kinds[i]
	return items


static func shuffled(arr: Array, rng: RandomNumberGenerator) -> Array:
	var a := arr.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
	return a


static func _spread_positions(size: int, n: int, rng: RandomNumberGenerator) -> Array:
	var candidates: Array = []
	for i in size * size:
		candidates.append(i)
	candidates = shuffled(candidates, rng)
	var chosen: Array = []
	# First insist on a gap of 2 cells between items, then relax to 1, then anything.
	for min_dist in [2, 1, 0]:
		for c in candidates:
			if chosen.size() >= n:
				break
			if c in chosen:
				continue
			var ok := true
			for o in chosen:
				var d := maxi(absi(c % size - o % size), absi(c / size - o / size))
				if d < min_dist:
					ok = false
					break
			if ok:
				chosen.append(c)
	return chosen


static func _balanced_kinds(pool: Array, n: int, rng: RandomNumberGenerator) -> Array:
	var bag: Array = []
	while bag.size() < n:
		bag.append_array(shuffled(pool, rng))
	bag = bag.slice(0, n)
	return shuffled(bag, rng)
