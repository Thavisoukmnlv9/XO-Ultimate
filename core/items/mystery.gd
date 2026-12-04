extends ItemDef
## Turns into a random other item when revealed (never another box, never a trap).


func _init() -> void:
	id = ItemTypes.Item.MYSTERY
	key = "mystery"
	name = "Mystery Box"
	short = "?"
	desc = "Becomes a random item."
	category = Category.INSTANT
	weight = 8


func reveal(ctrl: GameController, cell: int, p: int, ev: Array) -> void:
	var pool := ctrl.mystery_pool()
	if pool.is_empty():
		return
	var became: int = pool[ctrl.state.rng.randi_range(0, pool.size() - 1)]
	ev.append({"type": "mystery", "cell": cell, "became": became, "player": p})
	ItemRegistry.get_def(became).reveal(ctrl, cell, p, ev)   # never another box: recurses at most once
