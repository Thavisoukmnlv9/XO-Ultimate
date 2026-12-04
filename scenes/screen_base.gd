class_name ScreenBase
extends Control
## Base for every full screen: animated room background + a rebuildable content layer.
## Subclasses implement build_content(vp); layout is recomputed whenever the viewport changes.

var room: RoomBg
var content: Control
var vp: Vector2i = Vector2i(640, 360)
var music: String = "music_menu"


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	room = RoomBg.new()
	add_child(room)
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	AudioManager.play_music(music)
	_relayout()


func _relayout() -> void:
	vp = Router.vp
	room.build(vp)
	for c in content.get_children():
		c.free()
	content.size = Vector2(vp)
	build_content(vp)


func build_content(_v: Vector2i) -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		on_back()
		get_viewport().set_input_as_handled()


func on_back() -> void:
	pass


# ------------------------------------------------------------------ helpers
func add_title(text: String, y: int = 10) -> Label:
	var plate := UIKit.panel("wood", Vector2(UIKit.text_width(text, "light2") + 40, 34))
	plate.position = UIKit.snap(Vector2((vp.x - plate.size.x) / 2.0, y))
	content.add_child(plate)
	var l := UIKit.label(text, "light2", HORIZONTAL_ALIGNMENT_CENTER)
	l.size = Vector2(plate.size.x, 34)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plate.add_child(l)
	return l


func add_button(text: String, pos: Vector2, w: int, cb: Callable, h: int = 24) -> PixelButton:
	var b := PixelButton.new(text, w, UIKit.th(h))
	b.position = UIKit.snap(pos)
	b.pressed.connect(cb)
	content.add_child(b)
	return b


func add_back(target: String = "main_menu", args: Dictionary = {}) -> PixelButton:
	var b := PixelButton.new("", maxi(28, UIKit.th(24)), UIKit.th(24), "light", "back")
	b.position = Vector2(6, 6)
	b.click_sound = "back"
	b.pressed.connect(func(): Router.go(target, args))
	content.add_child(b)
	return b


func center_x(w: float) -> float:
	return roundf((vp.x - w) / 2.0)


func add_character_pair(y: float) -> void:
	var d := AnimSprite.new().play_sheet("res://assets/chars/daruma_idle.png", 4, 3.0, true, randf())
	var m := AnimSprite.new().play_sheet("res://assets/chars/mochi_idle.png", 4, 2.6, true, randf())
	d.position = UIKit.snap(Vector2(8, y))
	m.position = UIKit.snap(Vector2(vp.x - 40, y))
	content.add_child(d)
	content.add_child(m)
