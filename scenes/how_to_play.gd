extends ScreenBase
## Three pages: the goal, the items (with their art), the controls.

var page: int = 0

const ITEM_ROWS := [
	["bomb", ItemTypes.Item.BOMB], ["extra", ItemTypes.Item.EXTRA1], ["laser", ItemTypes.Item.LASER],
	["demon", ItemTypes.Item.DEMON], ["shield", ItemTypes.Item.SHIELD], ["swap", ItemTypes.Item.SWAP],
	["freeze", ItemTypes.Item.FREEZE], ["mystery", ItemTypes.Item.MYSTERY],
]


func on_back() -> void:
	Router.go("main_menu")


func build_content(v: Vector2i) -> void:
	add_back()
	add_title("HOW TO PLAY", 8)
	var pw := mini(440, v.x - 16)
	var ph := v.y - 52 - UIKit.th(24) - 22
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), 52))
	content.add_child(panel)
	match page:
		0:
			_page_goal(panel, pw, ph)
		1:
			_page_items(panel, pw, ph)
		2:
			_page_controls(panel, pw, ph)
	var bw := 60
	var prev := add_button("PREV", Vector2(center_x(bw * 2 + 40), v.y - UIKit.th(24) - 12), bw, func():
		page = (page + 2) % 3
		_relayout())
	var nxt := add_button("NEXT", Vector2(center_x(bw * 2 + 40) + bw + 40, v.y - UIKit.th(24) - 12), bw, func():
		page = (page + 1) % 3
		_relayout())
	var pg := UIKit.label("%d/3" % (page + 1), "light", HORIZONTAL_ALIGNMENT_CENTER)
	pg.size = Vector2(40, 12)
	pg.position = Vector2(center_x(40), v.y - UIKit.th(24) / 2 - 18)
	content.add_child(pg)
	nxt.call_deferred("grab_focus")


func _text(panel: Control, text: String, y: int, w: int, kind: String = "dark") -> int:
	var l := UIKit.label(text, kind, HORIZONTAL_ALIGNMENT_LEFT, w - 24)
	l.position = Vector2(12, y)
	panel.add_child(l)
	return y + int(l.get_minimum_size().y) + 8


func _page_goal(panel: Control, pw: int, ph: int) -> void:
	var y := _text(panel, "THE GOAL", 10, pw, "dark2")
	y = _text(panel, "PLACE YOUR SYMBOL ON AN EMPTY CELL EACH TURN. MAKE THE CHOSEN NUMBER OF SYMBOLS IN A ROW (ACROSS, DOWN OR DIAGONAL) TO WIN.", y, pw)
	y = _text(panel, "DARUMA IS X AND MOVES FIRST. MOCHI IS O. IF THE BOARD FILLS UP WITH NO LINE, IT IS A DRAW.", y, pw)
	y = _text(panel, "IN ADVANCED AND BATTLE, ITEMS ARE HIDDEN UNDER RANDOM CELLS. NOBODY CAN SEE THEM. STEP ON A CELL TO FIND OUT WHAT IS THERE!", y, pw)
	y = _text(panel, "A LINE IS CHECKED AFTER EVERYTHING HAS HAPPENED. IF BOTH PLAYERS END UP WITH A LINE, THE PLAYER WHO ACTED WINS.", y, pw)
	var d := AnimSprite.new().play_sheet("res://assets/chars/daruma_cheer.png", 4, 5.0)
	d.position = Vector2(pw - 76, ph - 40)
	panel.add_child(d)
	var m := AnimSprite.new().play_sheet("res://assets/chars/mochi_cheer.png", 4, 5.0, true, 0.5)
	m.position = Vector2(pw - 40, ph - 40)
	panel.add_child(m)


func _page_items(panel: Control, pw: int, ph: int) -> void:
	_text(panel, "ITEMS", 6, pw, "dark2")
	var cols := 2 if pw >= 400 else 1
	var rows_per_col := ceili(ITEM_ROWS.size() / float(cols))
	var rh := mini(34, (ph - 34) / rows_per_col)
	for i in ITEM_ROWS.size():
		var col := i / rows_per_col
		var row := i % rows_per_col
		var x := 8 + col * (pw / cols)
		var y := 28 + row * rh
		var a := AnimSprite.new().play_sheet("res://assets/items/%s_idle.png" % ITEM_ROWS[i][0], 4, 4.0, true, randf())
		a.position = Vector2(x, y)
		panel.add_child(a)
		var item: int = ITEM_ROWS[i][1]
		var name_txt := ItemTypes.name_of(item).to_upper()
		if item == ItemTypes.Item.EXTRA1:
			name_txt = "EXTRA TURN +1/+2"
		var l := UIKit.label(name_txt, "dark")
		l.position = Vector2(x + 36, y + 2)
		panel.add_child(l)
		var dt := UIKit.label(ItemTypes.DESCRIPTIONS[item].to_upper(), "dark", HORIZONTAL_ALIGNMENT_LEFT, pw / cols - 52)
		dt.position = Vector2(x + 36, y + 12)
		panel.add_child(dt)


func _page_controls(panel: Control, pw: int, _ph: int) -> void:
	var y := _text(panel, "CONTROLS", 10, pw, "dark2")
	y = _text(panel, "MOUSE / TOUCH: TAP A CELL TO PLACE. TAP AN ITEM, THEN TAP ITS TARGET.", y, pw)
	y = _text(panel, "KEYBOARD: ARROWS OR WASD MOVE THE CURSOR. ENTER OR SPACE PLACES. KEYS 1-4 PICK AN ITEM. ESC PAUSES OR CANCELS.", y, pw)
	y = _text(panel, "GAMEPAD: D-PAD MOVES, A PLACES, START PAUSES.", y, pw)
	y = _text(panel, "ONE ITEM PER MOVE, USED BEFORE YOU PLACE. LASER AND SWAP ASK FOR CONFIRMATION (CAN BE TURNED OFF IN SETTINGS).", y, pw)
	y = _text(panel, "BATTLE: EACH ATTACK THAT DESTROYS YOUR SYMBOL COSTS 1 HEALTH. ITEMS COST ENERGY, WHICH GROWS BY 1 EACH TURN.", y, pw)
