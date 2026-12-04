extends ItemDef


func _init() -> void:
	id = ItemTypes.Item.LASER
	key = "laser"
	name = "Laser Gun"
	short = "LASER"
	desc = "Destroy one enemy symbol."
	category = Category.COLLECTIBLE
	cost = 2
	target_count = 1
	target_hint = "LASER: PICK AN ENEMY SYMBOL"
	weight = 10


func can_target(ctrl: GameController, p: int, _picked: Array, cell: int) -> bool:
	var o := ctrl.state.board.owner[cell]
	return o != 0 and o != p


func target_error() -> String:
	return "Laser must hit an enemy symbol."


func use(ctrl: GameController, p: int, targets: Array, ev: Array) -> Array:
	ev.append({"type": "laser", "cell": targets[0], "player": p})
	Combat.destroy(ctrl.state, targets[0], p, "laser", ev)
	return []


func simulate(board: Board, _p: int, targets: Array) -> void:
	if board.shield[targets[0]] == 1:
		board.shield[targets[0]] = 0
	else:
		board.clear(targets[0])
