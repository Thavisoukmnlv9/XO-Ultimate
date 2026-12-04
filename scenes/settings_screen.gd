extends ScreenBase
## Settings screen (also reachable from the pause menu as an overlay with the same panel).


func on_back() -> void:
	Router.go("main_menu")


func build_content(v: Vector2i) -> void:
	add_back()
	add_title("SETTINGS", 8)
	var pw := mini(340, v.x - 16)
	var sp := SettingsPanel.new(pw - 28)
	var ph := int(sp.size.y) + 36 + UIKit.th(20)
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), 54))
	content.add_child(panel)
	sp.position = Vector2(14, 14)
	panel.add_child(sp)
	var clear := PixelButton.new("CLEAR HISTORY", 130, UIKit.th(20))
	clear.position = Vector2(center_x(130) - panel.position.x, ph - UIKit.th(20) - 12)
	clear.pressed.connect(func(): SaveManager.clear_history())
	panel.add_child(clear)
	var keys := UIKit.label("KEYS: ARROWS/WASD MOVE  ENTER PLACE  1-4 ITEMS  ESC PAUSE", "light", HORIZONTAL_ALIGNMENT_CENTER, v.x - 24)
	keys.position = Vector2(12, 54 + ph + 10)
	content.add_child(keys)
