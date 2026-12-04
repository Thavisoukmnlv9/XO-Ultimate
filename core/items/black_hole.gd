extends ItemDef
## Opens a black hole on an empty cell: the 4 symbols next to it (up, down, left, right) are
## destroyed, and the hole stays for 2 rounds, blocking the cell and swallowing a neighbour each round.

const ROUNDS := 2


func _init() -> void:
	id = ItemTypes.Item.BLACK_HOLE
	key = "blackhole"
	name = "Black Hole"
	short = "HOLE"
	desc = "Destroys the 4 symbols beside an empty cell, then lingers for 2 rounds."
	category = Category.COLLECTIBLE
	cost = 3
	target_count = 1
	target_hint = "BLACK HOLE: PICK AN EMPTY CELL"
	weight = 5
	rarity = Rarity.RARE
	min_interval = 3
	max_interval = 6
	max_active = 2
	cooldown = 2


func can_target(ctrl: GameController, _p: int, _picked: Array, cell: int) -> bool:
	var b := ctrl.state.board
	return b.owner[cell] == 0 and b.cell_kind[cell] == Obstacles.Kind.NONE


func target_error() -> String:
	return "Black Hole needs an empty cell with no obstacle."


func use(ctrl: GameController, p: int, targets: Array, ev: Array) -> Array:
	var c: int = targets[0]
	ev.append({"type": "black_hole", "cell": c, "player": p})
	for n in ctrl.state.board.neighbors4(c):
		Combat.destroy(ctrl.state, n, p, "black_hole", ev)
	Obstacles.add(ctrl.state, Obstacles.Kind.BLACK_HOLE, c, ROUNDS, ev)
	return []


func simulate(board: Board, _p: int, targets: Array) -> void:
	for n in board.neighbors4(targets[0]):
		if board.shield[n] == 1:
			board.shield[n] = 0
		else:
			board.clear(n)
	board.cell_kind[targets[0]] = Obstacles.Kind.BLACK_HOLE
