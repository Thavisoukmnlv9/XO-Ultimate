extends ItemDef
## Trap Cell (a hidden obstacle): the symbol placed on it is destroyed. A wasted move, no HP lost.


func _init() -> void:
	id = ItemTypes.Item.TRAP
	key = "trap"
	name = "Trap Cell"
	short = "TRAP"
	desc = "Hidden. The symbol placed on it is destroyed."
	category = Category.TRAP
	weight = 6


func reveal(ctrl: GameController, cell: int, p: int, ev: Array) -> void:
	ev.append({"type": "trap", "cell": cell, "player": p})
	var b := ctrl.state.board
	b.shield[cell] = 0
	Combat.destroy(ctrl.state, cell, p, "trap", ev)
