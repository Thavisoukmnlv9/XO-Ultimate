class_name ItemTypes
extends RefCounted
## Item catalogue: what exists, what is instant, what goes to the inventory, what it costs.

enum Item { NONE, BOMB, EXTRA1, EXTRA2, LASER, DEMON, SHIELD, SWAP, FREEZE, MYSTERY }

const MAX_INVENTORY := 4

const ADVANCED_POOL := [Item.BOMB, Item.EXTRA1, Item.EXTRA2, Item.LASER, Item.DEMON, Item.SHIELD]
const BATTLE_POOL := [Item.BOMB, Item.EXTRA1, Item.EXTRA2, Item.LASER, Item.DEMON, Item.SHIELD,
		Item.SWAP, Item.FREEZE, Item.MYSTERY]

## Energy cost of using an inventory item (only charged when energy is enabled).
const COST := {Item.LASER: 2, Item.SHIELD: 1, Item.SWAP: 3, Item.FREEZE: 2}

const NAMES := {
	Item.NONE: "Nothing", Item.BOMB: "Bomb", Item.EXTRA1: "Extra Turn +1", Item.EXTRA2: "Extra Turn +2",
	Item.LASER: "Laser Gun", Item.DEMON: "Demon", Item.SHIELD: "Shield", Item.SWAP: "Swap",
	Item.FREEZE: "Freeze", Item.MYSTERY: "Mystery Box",
}

const SHORT := {
	Item.BOMB: "BOMB", Item.EXTRA1: "+1", Item.EXTRA2: "+2", Item.LASER: "LASER", Item.DEMON: "DEMON",
	Item.SHIELD: "SHIELD", Item.SWAP: "SWAP", Item.FREEZE: "FREEZE", Item.MYSTERY: "?",
}

const DESCRIPTIONS := {
	Item.BOMB: "Blasts the 8 cells around it. X and O alike.",
	Item.EXTRA1: "Move once more this turn.",
	Item.EXTRA2: "Move twice more this turn.",
	Item.LASER: "Destroy one enemy symbol.",
	Item.DEMON: "Devours some of YOUR symbols!",
	Item.SHIELD: "Protect one of your symbols from the next hit.",
	Item.SWAP: "Swap an X and an O.",
	Item.FREEZE: "Lock an empty cell for your foe's next turn.",
	Item.MYSTERY: "Becomes a random item.",
}


static func is_instant(item: int) -> bool:
	return item in [Item.BOMB, Item.EXTRA1, Item.EXTRA2, Item.DEMON, Item.MYSTERY]


static func is_inventory(item: int) -> bool:
	return item in [Item.LASER, Item.SHIELD, Item.SWAP, Item.FREEZE]


static func cost_of(item: int) -> int:
	return int(COST.get(item, 0))


static func target_count(item: int) -> int:
	match item:
		Item.LASER, Item.SHIELD, Item.FREEZE:
			return 1
		Item.SWAP:
			return 2
	return 0


static func name_of(item: int) -> String:
	return String(NAMES.get(item, "?"))


## Items a Mystery Box can turn into: everything the mode allows except another box.
static func mystery_pool() -> Array:
	var out: Array = []
	for i in BATTLE_POOL:
		if i != Item.MYSTERY:
			out.append(i)
	return out
