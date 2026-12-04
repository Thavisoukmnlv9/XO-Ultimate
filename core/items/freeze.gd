extends ItemDef
## Freezes an empty cell: nobody but the freezer may play there until the freezer's next turn.


func _init() -> void:
	id = ItemTypes.Item.FREEZE
	key = "freeze"
	name = "Freeze"
	short = "FREEZE"
	desc = "Lock an empty cell for everyone else until your next turn."
	category = Category.COLLECTIBLE
	cost = 2
	target_count = 1
	target_hint = "FREEZE: PICK AN EMPTY CELL"
	weight = 8


func can_target(ctrl: GameController, _p: int, _picked: Array, cell: int) -> bool:
	var b := ctrl.state.board
	return b.is_open(cell) and b.frozen_by[cell] == 0


func target_error() -> String:
	return "Freeze needs an empty, unfrozen cell."


func use(ctrl: GameController, p: int, targets: Array, ev: Array) -> Array:
	ctrl.state.board.frozen_by[targets[0]] = p
	ev.append({"type": "frozen", "cell": targets[0], "by": p, "blocked": ctrl.state.turn.next_after(p)})
	return []


func simulate(board: Board, p: int, targets: Array) -> void:
	board.frozen_by[targets[0]] = p
