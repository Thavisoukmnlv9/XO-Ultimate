extends ScreenBase
## Names, opponent (human / CPU) and CPU difficulty. X (Daruma) always moves first.

var cfg_dict: Dictionary = {}
var p1_name: String = "PLAYER 1"
var p2_name: String = "PLAYER 2"
var p2_cpu: bool = true
var cpu_level: int = 1


func setup(args: Dictionary) -> void:
	cfg_dict = args.get("config", GameConfig.classic().to_dict())
	p1_name = str(Settings.get_value("p1_name"))
	p2_name = str(Settings.get_value("p2_name"))
	p2_cpu = bool(Settings.get_value("p2_is_cpu"))
	cpu_level = int(Settings.get_value("cpu_level"))


func on_back() -> void:
	var mode := int(cfg_dict.get("mode", 0))
	if mode == GameConfig.Mode.CLASSIC:
		Router.go("mode_select")
	else:
		Router.go("advanced_settings", {"mode": mode})


func build_content(v: Vector2i) -> void:
	add_back("mode_select")
	add_title("WHO IS PLAYING?", 8)
	var bh := UIKit.th(20)
	var pw := mini(400, v.x - 16)
	var ph := 24 + (bh + 18) + (bh + 20) + (bh + 8) + 22
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), 54))
	content.add_child(panel)

	# player 1
	var y := 8
	var d := AnimSprite.new().play_sheet("res://assets/chars/daruma_idle.png", 4, 3.0, true, 0.0)
	d.position = Vector2(10, y)
	panel.add_child(d)
	var l1 := UIKit.label("PLAYER 1 - X - MOVES FIRST", "dark")
	l1.position = Vector2(48, y + 2)
	panel.add_child(l1)
	var e1 := _name_edit(p1_name, pw - 60, func(t): p1_name = t)
	e1.position = Vector2(48, y + 14)
	panel.add_child(e1)
	y += bh + 18

	# opponent
	var m := AnimSprite.new().play_sheet("res://assets/chars/mochi_idle.png", 4, 2.6, true, 0.3)
	m.position = Vector2(10, y + 6)
	panel.add_child(m)
	var l2 := UIKit.label("PLAYER 2 - O", "dark")
	l2.position = Vector2(48, y + (bh - 8) / 2 + 2)
	panel.add_child(l2)
	var who := SegRow.new(["HUMAN", "CPU"], [false, true], p2_cpu, 52, 20, 4)
	who.position = Vector2(pw - who.size.x - 10, y)
	who.value_changed.connect(func(val):
		p2_cpu = val
		_relayout())
	panel.add_child(who)
	y += bh + 10
	if p2_cpu:
		var ll := UIKit.label("CPU LEVEL", "dark")
		ll.position = Vector2(48, y + (bh - 8) / 2)
		panel.add_child(ll)
		var lv := SegRow.new(["EASY", "NORMAL", "HARD"], [0, 1, 2], cpu_level, 52, 20, 4)
		lv.position = Vector2(pw - lv.size.x - 10, y)
		lv.value_changed.connect(func(val): cpu_level = val)
		panel.add_child(lv)
	else:
		var e2 := _name_edit(p2_name, pw - 60, func(t): p2_name = t)
		e2.position = Vector2(48, y)
		panel.add_child(e2)
	var hint := UIKit.label("HOT-SEAT: PASS THE DEVICE BETWEEN TURNS." if not p2_cpu else "THE CPU ONLY SEES WHAT YOU SEE.", "dark",
			HORIZONTAL_ALIGNMENT_CENTER)
	hint.size = Vector2(pw, 10)
	hint.position = Vector2(0, ph - 18)
	panel.add_child(hint)
	var go := add_button("START!", Vector2(center_x(150), 54 + ph + 10), 150, _start)
	go.call_deferred("grab_focus")


func _name_edit(initial: String, w: int, cb: Callable) -> LineEdit:
	var e := LineEdit.new()
	e.text = initial
	e.max_length = 10
	var eh := UIKit.th(20)
	e.custom_minimum_size = Vector2(w, eh)
	e.size = Vector2(w, eh)
	e.add_theme_font_override("font", UIKit.font("dark"))
	e.add_theme_font_size_override("font_size", UIKit.FONT_SIZES["dark"])
	e.add_theme_color_override("font_color", Color.WHITE)
	e.add_theme_color_override("caret_color", Color("93592f"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fff6e3")
	sb.set_border_width_all(2)
	sb.border_color = Color("93592f")
	sb.content_margin_left = 6
	sb.content_margin_top = 4
	var sbf: StyleBoxFlat = sb.duplicate()
	sbf.border_color = Color("e8b23f")
	e.add_theme_stylebox_override("normal", sb)
	e.add_theme_stylebox_override("focus", sbf)
	e.text_changed.connect(func(t: String):
		var up := t.to_upper()
		if up != t:
			var caret := e.caret_column
			e.text = up
			e.caret_column = caret
		cb.call(up))
	return e


func _start() -> void:
	var n1 := p1_name.strip_edges()
	var n2 := p2_name.strip_edges()
	if n1 == "":
		n1 = "PLAYER 1"
	if n2 == "":
		n2 = "PLAYER 2"
	Settings.set_value("p1_name", n1)
	Settings.set_value("p2_name", n2)
	Settings.set_value("p2_is_cpu", p2_cpu)
	Settings.set_value("cpu_level", cpu_level)
	Router.go("game_screen", {
		"config": cfg_dict,
		"p1": {"name": n1, "cpu": false},
		"p2": {"name": "CPU" if p2_cpu else n2, "cpu": p2_cpu, "level": cpu_level},
	})
