extends ItemDef
## Devours 1 (Mild), 2 (Wicked) or 1-2 (Chaos) of the revealer's OTHER symbols.


func _init() -> void:
	id = ItemTypes.Item.DEMON
	key = "demon"
	name = "Demon"
	short = "DEMON"
	desc = "Devours some of YOUR symbols!"
	category = Category.INSTANT
	weight = 8


func reveal(ctrl: GameController, cell: int, p: int, ev: Array) -> void:
	var state := ctrl.state
	var own: Array = []
	for c in state.board.cells_of(p):
		if c != cell:
			own.append(c)
	var want := 1
	match ctrl.config.demon_level:
		GameConfig.Demon.WICKED:
			want = 2
		GameConfig.Demon.CHAOS:
			want = state.rng.randi_range(1, 2)
	var n := mini(want, own.size())
	ev.append({"type": "demon", "cell": cell, "player": p, "count": n})
	own = ItemGenerator.shuffled(own, state.rng)
	for i in n:
		Combat.destroy(state, own[i], p, "demon", ev)
