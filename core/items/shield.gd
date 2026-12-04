extends ItemDef


func _init() -> void:
	id = ItemTypes.Item.SHIELD
	key = "shield"
	name = "Shield"
	short = "SHIELD"
	desc = "Protect one of your symbols from the next hit."
	category = Category.COLLECTIBLE
	cost = 1
	target_count = 1
	target_hint = "SHIELD: PICK ONE OF YOUR SYMBOLS"
	weight = 10


func can_target(ctrl: GameController, p: int, _picked: Array, cell: int) -> bool:
	var b := ctrl.state.board
	return b.owner[cell] == p and b.shield[cell] == 0


func target_error() -> String:
	return "Shield needs one of your unshielded symbols."


func use(ctrl: GameController, p: int, targets: Array, ev: Array) -> Array:
	ctrl.state.board.shield[targets[0]] = 1
	ev.append({"type": "shield_applied", "cell": targets[0], "player": p})
	return []


func simulate(board: Board, _p: int, targets: Array) -> void:
	board.shield[targets[0]] = 1
