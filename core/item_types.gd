class_name ItemTypes
extends RefCounted
## Item ids and convenience lookups. The definitions themselves (names, costs, targeting, effects,
## spawn defaults) live in core/items/ and are looked up through ItemRegistry.

enum Item { NONE, BOMB, EXTRA1, EXTRA2, LASER, DEMON, SHIELD, SWAP, FREEZE, MYSTERY, BLACK_HOLE, TRAP }

const MAX_INVENTORY := 4

## The fixed pools of the original Advanced and Battle modes (the Party mode uses GameConfig.item_pool).
const ADVANCED_POOL := [Item.BOMB, Item.EXTRA1, Item.EXTRA2, Item.LASER, Item.DEMON, Item.SHIELD]
const BATTLE_POOL := [Item.BOMB, Item.EXTRA1, Item.EXTRA2, Item.LASER, Item.DEMON, Item.SHIELD,
		Item.SWAP, Item.FREEZE, Item.MYSTERY]


static func def(item: int) -> ItemDef:
	return ItemRegistry.get_def(item)


static func is_instant(item: int) -> bool:
	var d := def(item)
	return d != null and d.category == ItemDef.Category.INSTANT


static func is_inventory(item: int) -> bool:
	var d := def(item)
	return d != null and d.category == ItemDef.Category.COLLECTIBLE


static func cost_of(item: int) -> int:
	var d := def(item)
	return d.cost if d != null else 0


static func target_count(item: int) -> int:
	var d := def(item)
	return d.target_count if d != null else 0


static func name_of(item: int) -> String:
	var d := def(item)
	return d.name if d != null else ("Nothing" if item == Item.NONE else "?")


static func short_of(item: int) -> String:
	var d := def(item)
	return d.short if d != null else "?"


static func desc_of(item: int) -> String:
	var d := def(item)
	return d.desc if d != null else ""


static func art_of(item: int) -> String:
	var d := def(item)
	return d.key if d != null else "mystery"


## What a Mystery Box can become in the original modes: the Battle pool minus the box itself.
static func mystery_pool() -> Array:
	var out: Array = []
	for i in BATTLE_POOL:
		if i != Item.MYSTERY:
			out.append(i)
	return out
