class_name ItemDef
extends RefCounted
## One kind of item. Built-in items live in core/items/*.gd and register in ItemRegistry; a new item
## is a new file that extends this class and fills in the fields and the hooks it needs.
##
## Categories:
##   INSTANT      works the moment it is revealed (Bomb, Extra Turn, Demon, Mystery Box)
##   COLLECTIBLE  goes to the inventory and is used later, before a placement (Laser, Shield, ...)
##   TRAP         a hidden obstacle: revealed like an item, configured in the obstacle pool

enum Category { INSTANT, COLLECTIBLE, TRAP }
enum Rarity { COMMON, RARE, EPIC }

const RARITY_MULT := {Rarity.COMMON: 1.0, Rarity.RARE: 0.5, Rarity.EPIC: 0.2}
const RARITY_NAMES := {Rarity.COMMON: "COMMON", Rarity.RARE: "RARE", Rarity.EPIC: "EPIC"}

var id: int = 0
var key: String = ""          # art sheet and sound name
var name: String = ""
var short: String = ""
var desc: String = ""
var category: int = Category.INSTANT
var cost: int = 0             # energy, when energy is on
var target_count: int = 0
var target_hint: String = ""  # "LASER: PICK AN ENEMY SYMBOL"
# spawn defaults for the item pool editor
var weight: int = 10
var min_interval: int = 1     # rounds between spawns of this kind
var max_interval: int = 3
var max_active: int = 0       # hidden at once (0 = no limit)
var rarity: int = Rarity.COMMON
var cooldown: int = 0         # own turns before the same player may use this kind again


## Can `cell` be the next target, given the targets already picked?
func can_target(_ctrl: GameController, _p: int, _picked: Array, _cell: int) -> bool:
	return false


func target_error() -> String:
	return "Invalid target."


## Revealed by `p` placing on `cell`.
func reveal(ctrl: GameController, _cell: int, p: int, ev: Array) -> void:
	if category == Category.COLLECTIBLE:
		ctrl.give(p, id, ev)


## Used from the inventory (targets already validated). Returns cells whose symbols changed
## owner, so the win check can look at lines through them.
func use(_ctrl: GameController, _p: int, _targets: Array, _ev: Array) -> Array:
	return []


## The AI's guess at the board after using this item (no hidden information involved).
func simulate(_board: Board, _p: int, _targets: Array) -> void:
	pass


func spawn_defaults() -> Dictionary:
	return {"on": true, "w": weight, "min": min_interval, "max": max_interval, "cap": max_active,
		"rarity": rarity, "cd": cooldown}
