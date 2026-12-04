extends ScreenBase
## Main menu: logo, Continue / Play / How to play / History / Settings / Quit.


func build_content(v: Vector2i) -> void:
	var logo := UIKit.sprite("res://assets/ui/logo.png")
	var lw := logo.texture.get_width()
	var sign := UIKit.panel("wood", Vector2(lw + 28, 94))
	sign.position = UIKit.snap(Vector2(center_x(sign.size.x), 8))
	content.add_child(sign)
	logo.position = Vector2(14, 8)
	sign.add_child(logo)
	var tag := UIKit.label("TACTICAL XO WITH HIDDEN ITEMS", "light", HORIZONTAL_ALIGNMENT_CENTER)
	tag.size = Vector2(sign.size.x, 12)
	tag.position = Vector2(0, 78)
	sign.add_child(tag)

	var items: Array = []
	if SaveManager.has_resume():
		items.append(["CONTINUE", func(): Router.go("game_screen", {"resume": true})])
	items.append(["PLAY", func(): Router.go("mode_select")])
	items.append(["HOW TO PLAY", func(): Router.go("how_to_play")])
	items.append(["MATCH HISTORY", func(): Router.go("match_history")])
	items.append(["SETTINGS", func(): Router.go("settings_screen")])
	if not OS.has_feature("web"):
		items.append(["QUIT", func(): Router.quit_game()])
	var bw := 148
	var bh := 24
	var gap := 6
	var total := items.size() * bh + (items.size() - 1) * gap
	var top := maxi(112, mini(int(v.y) - total - 16, 136))
	var first: PixelButton = null
	for i in items.size():
		var b := add_button(items[i][0], Vector2(center_x(bw), top + i * (bh + gap)), bw, items[i][1])
		if i == 0:
			first = b
	if first:
		first.call_deferred("grab_focus")
	add_character_pair(v.y - 44)
	var ver := UIKit.label("V1.0", "light")
	ver.position = Vector2(v.x - 30, v.y - 14)
	content.add_child(ver)
