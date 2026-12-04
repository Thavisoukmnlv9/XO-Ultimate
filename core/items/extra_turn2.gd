extends ItemDef


func _init() -> void:
	id = ItemTypes.Item.EXTRA2
	key = "extra"
	name = "Extra Turn +2"
	short = "+2"
	desc = "Move twice more this turn."
	category = Category.INSTANT
	weight = 6
	rarity = Rarity.RARE
	min_interval = 2
	max_interval = 5
	max_active = 2


func reveal(ctrl: GameController, _cell: int, p: int, ev: Array) -> void:
	ctrl.grant_extra(p, 2, ev)
