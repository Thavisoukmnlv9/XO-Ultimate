extends ItemDef


func _init() -> void:
	id = ItemTypes.Item.SWAP
	key = "swap"
	name = "Swap"
	short = "SWAP"
	desc = "Swap two different players' symbols."
	category = Category.COLLECTIBLE
	cost = 3
	target_count = 2
	target_hint = "SWAP: PICK TWO DIFFERENT SYMBOLS"
	weight = 7


func can_target(ctrl: GameController, _p: int, picked: Array, cell: int) -> bool:
	var b := ctrl.state.board
	return b.owner[cell] != 0 and (picked.is_empty() or b.owner[cell] != b.owner[picked[0]])


func target_error() -> String:
	return "Swap needs two different players' symbols."


func use(ctrl: GameController, p: int, targets: Array, ev: Array) -> Array:
	ctrl.state.board.swap(targets[0], targets[1])
	ev.append({"type": "swapped", "a": targets[0], "b": targets[1], "player": p})
	return [targets[0], targets[1]]


func simulate(board: Board, _p: int, targets: Array) -> void:
	board.swap(targets[0], targets[1])
