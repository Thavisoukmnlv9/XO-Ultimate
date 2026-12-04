extends ScreenBase
## How do you want to play? Local 2 players (hot-seat), against the CPU, or over the local network.

func _choices() -> Array:
	var out: Array = [
		{"title": "2 PLAYERS", "text": "TWO FRIENDS, ONE DEVICE. PASS IT BETWEEN TURNS.", "icon": "person",
			"go": func(): Router.go("mode_select", {"opponent": "human"})},
		{"title": "VS CPU", "text": "PLAY THE CPU ON EASY, NORMAL OR HARD.", "icon": "",
			"go": func(): Router.go("mode_select", {"opponent": "cpu"})},
		{"title": "PARTY", "text": "2-8 PLAYERS AND CPUS. BIG BOARDS, OBSTACLES, YOUR OWN RULES.", "icon": "crown",
			"go": func(): Router.go("party_setup")},
	]
	if Net.supported():
		out.append({"title": "LAN PLAY", "text": "PLAY OTHER DEVICES ON THE SAME WI-FI. ROOMS, TOURNAMENTS.",
			"icon": "lan", "go": func(): Router.go("lan_menu")})
	return out


func on_back() -> void:
	Router.go("main_menu")


func build_content(v: Vector2i) -> void:
	add_back()
	add_title("HOW WILL YOU PLAY?", 8)
	var cs := _choices()
	var n := cs.size()
	var wide := v.x > v.y
	var gap := 10
	var cw := mini(176, (v.x - 24 - (n - 1) * gap) / n) if wide else mini(300, v.x - 24)
	var ch := 150 if wide else 60 + UIKit.th(24)
	var x0 := center_x(n * cw + (n - 1) * gap if wide else cw)
	var y0 := 60
	for i in n:
		var pos := Vector2(x0 + i * (cw + gap), y0) if wide else Vector2(x0, y0 + i * (ch + gap))
		_card(cs[i], pos, cw, ch, wide, i == 0)


func _card(c: Dictionary, pos: Vector2, w: int, h: int, wide: bool, first: bool) -> void:
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = pos
	content.add_child(p)
	var title := UIKit.label(c["title"], "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(w, 16)
	title.position = Vector2(0, 8)
	p.add_child(title)
	var txt := UIKit.label(c["text"], "dark", HORIZONTAL_ALIGNMENT_CENTER, w - 20)
	txt.position = Vector2(10, 28)
	p.add_child(txt)
	if wide:
		if c["icon"] == "":
			var a := AnimSprite.new().play_sheet("res://assets/chars/daruma_idle.png", 4, 3.0, true, randf())
			a.position = Vector2(w / 2 - 16, h - 78)
			p.add_child(a)
		else:
			var ic := UIKit.icon(c["icon"])
			ic.scale = Vector2(2, 2)
			ic.position = Vector2(w / 2 - 16, h - 76)
			p.add_child(ic)
	var bh := UIKit.th(24)
	var btn := PixelButton.new("PLAY", w - 24, bh)
	btn.position = Vector2(12, h - bh - 10)
	btn.pressed.connect(c["go"])
	p.add_child(btn)
	if first:
		btn.call_deferred("grab_focus")
