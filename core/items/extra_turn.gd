extends ItemDef


func _init() -> void:
	id = ItemTypes.Item.EXTRA1
	key = "extra"
	name = "Extra Turn +1"
	short = "+1"
	desc = "Move once more this turn."
	category = Category.INSTANT
	weight = 12


func reveal(ctrl: GameController, _cell: int, p: int, ev: Array) -> void:
	ctrl.grant_extra(p, 1, ev)
