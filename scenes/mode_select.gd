extends ScreenBase
## Choose Classic, Advanced or Battle.

const MODES := [
	{"title": "CLASSIC", "text": "PURE XO ON 3X3. THREE IN A ROW WINS. NO ITEMS, NO TRICKS.",
		"icons": ["chars/daruma_idle", "chars/mochi_idle"], "mode": GameConfig.Mode.CLASSIC},
	{"title": "ADVANCED", "text": "4X4 TO 7X7 BOARDS, LONGER LINES AND ITEMS HIDDEN UNDER THE CELLS.",
		"icons": ["items/bomb_idle", "items/laser_idle", "items/shield_idle"], "mode": GameConfig.Mode.ADVANCED},
	{"title": "BATTLE", "text": "ADVANCED PLUS HEALTH, ENERGY, SWAP, FREEZE AND MYSTERY BOXES.",
		"icons": ["items/swap_idle", "items/freeze_idle", "items/mystery_idle"], "mode": GameConfig.Mode.BATTLE},
]


var opponent: String = ""   # "human" / "cpu" from the play menu ("" = ask on the players screen)


func setup(args: Dictionary) -> void:
	opponent = str(args.get("opponent", ""))


func on_back() -> void:
	Router.go("play_menu")


func build_content(v: Vector2i) -> void:
	add_back("play_menu")
	add_title("CHOOSE YOUR GAME", 8)
	var wide := v.x > v.y
	var gap := 10
	var cw := mini(176, (v.x - 24 - 2 * gap) / 3) if wide else mini(300, v.x - 24)
	var ch := 196 if wide else 90 + UIKit.th(24)
	var total_w := 3 * cw + 2 * gap if wide else cw
	var x0 := center_x(total_w)
	var y0 := 56
	for i in 3:
		var m: Dictionary = MODES[i]
		var pos := Vector2(x0 + i * (cw + gap), y0) if wide else Vector2(x0, y0 + i * (ch + gap))
		_card(m, pos, cw, ch, wide)


func _card(m: Dictionary, pos: Vector2, w: int, h: int, wide: bool) -> void:
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = pos
	content.add_child(p)
	var title := UIKit.label(m["title"], "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(w, 16)
	title.position = Vector2(0, 10)
	p.add_child(title)
	var txt := UIKit.label(m["text"], "dark", HORIZONTAL_ALIGNMENT_CENTER, w - 20)
	txt.position = Vector2(10, 32 if wide else 30)
	p.add_child(txt)
	var icons: Array = m["icons"]
	var ix := (w - icons.size() * 34) / 2.0
	var iy := h - 76 if wide else h - 70
	if wide:
		for k in icons.size():
			var a := AnimSprite.new().play_sheet("res://assets/%s.png" % icons[k], 4, 3.0, true, randf())
			a.position = UIKit.snap(Vector2(ix + k * 34, iy))
			p.add_child(a)
	var bh := UIKit.th(24)
	var btn := PixelButton.new("PLAY", w - 24, bh)
	btn.position = Vector2(12, h - bh - 10)
	btn.pressed.connect(_choose.bind(int(m["mode"])))
	p.add_child(btn)
	if int(m["mode"]) == GameConfig.Mode.ADVANCED:
		btn.call_deferred("grab_focus")


func _choose(mode: int) -> void:
	if mode == GameConfig.Mode.CLASSIC:
		Router.go("player_setup", {"config": GameConfig.classic().to_dict(), "opponent": opponent})
	else:
		Router.go("advanced_settings", {"mode": mode, "opponent": opponent})
