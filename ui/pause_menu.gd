class_name PauseMenu
extends Control
## In-game pause overlay: resume, restart, quick audio / motion settings, back to the menu.

signal resume
signal restart
signal quit_menu


## online: LAN match. The game does not stop for others, so there is no RESTART, and quitting leaves the room.
func _init(v: Vector2i, online: bool = false) -> void:
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 80
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.7)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := mini(300, v.x - 16)
	var sp := SettingsPanel.new(w - 28, false)
	var bh := UIKit.th(22)
	var h := 40 + int(sp.size.y) + 6 + 2 * bh + 4 + 14
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, maxf(4.0, (v.y - h) / 2.0)))
	add_child(p)
	var t := UIKit.label("MENU" if online else "PAUSED", "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	t.size = Vector2(w, 16)
	t.position = Vector2(0, 10)
	p.add_child(t)
	sp.position = Vector2(14, 34)
	p.add_child(sp)
	var y := 34 + int(sp.size.y) + 6
	var half := (w - 28 - 6) / 2
	var res := PixelButton.new("RESUME", w - 28 if online else half, bh)
	res.position = Vector2(14, y)
	res.pressed.connect(func(): resume.emit())
	p.add_child(res)
	if not online:
		var rs := PixelButton.new("RESTART", half, bh)
		rs.position = Vector2(14 + half + 6, y)
		rs.pressed.connect(func(): restart.emit())
		p.add_child(rs)
	var q := PixelButton.new("LEAVE THE ROOM" if online else "SAVE AND QUIT TO MENU", w - 28, bh)
	q.position = Vector2(14, y + bh + 4)
	q.pressed.connect(func(): quit_menu.emit())
	p.add_child(q)
	res.call_deferred("grab_focus")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		resume.emit()
		get_viewport().set_input_as_handled()
