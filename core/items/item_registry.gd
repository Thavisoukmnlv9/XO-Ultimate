class_name ItemRegistry
extends RefCounted
## Every item kind the game knows, by id. Built-ins register on first use; mods or future content
## call register() with their own ItemDef (pick an unused id).

const BUILTIN := [
	"res://core/items/bomb.gd", "res://core/items/extra_turn.gd", "res://core/items/extra_turn2.gd",
	"res://core/items/laser.gd", "res://core/items/demon.gd", "res://core/items/shield.gd",
	"res://core/items/swap.gd", "res://core/items/freeze.gd", "res://core/items/mystery.gd",
	"res://core/items/black_hole.gd", "res://core/items/trap.gd",
]

static var _defs: Dictionary = {}


static func _ensure() -> void:
	if not _defs.is_empty():
		return
	for path in BUILTIN:
		var d: ItemDef = load(path).new()
		_defs[d.id] = d


static func register(d: ItemDef) -> void:
	_ensure()
	_defs[d.id] = d


static func get_def(id: int) -> ItemDef:
	_ensure()
	return _defs.get(id, null)


static func has(id: int) -> bool:
	_ensure()
	return _defs.has(id)


## All ids, ascending.
static func ids() -> Array:
	_ensure()
	var a := _defs.keys()
	a.sort()
	return a


## Ids that can be configured in the ITEM pool (traps belong to the obstacle pool).
static func pool_ids() -> Array:
	var out: Array = []
	for id in ids():
		if _defs[id].category != ItemDef.Category.TRAP:
			out.append(id)
	return out
