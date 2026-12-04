extends ItemDef


func _init() -> void:
	id = ItemTypes.Item.BOMB
	key = "bomb"
	name = "Bomb"
	short = "BOMB"
	desc = "Blasts the 8 cells around it. Every symbol alike."
	category = Category.INSTANT
	weight = 12
	max_interval = 3


func reveal(ctrl: GameController, cell: int, p: int, ev: Array) -> void:
	ev.append({"type": "bomb", "cell": cell, "player": p})
	for n in ctrl.state.board.neighbors8(cell):
		Combat.destroy(ctrl.state, n, p, "bomb", ev)
