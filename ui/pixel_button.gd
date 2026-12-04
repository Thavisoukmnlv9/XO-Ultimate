class_name PixelButton
extends Control
## Wooden plaque button: 9-slice art, label, hover / pressed / disabled / keyboard-focus states.

signal pressed

var text: String = "":
	set(v):
		text = v
		if _label:
			_label.text = v
var disabled: bool = false:
	set(v):
		disabled = v
		mouse_filter = Control.MOUSE_FILTER_IGNORE if v else Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE if (v or not allow_focus) else Control.FOCUS_ALL
		_restyle()
var selected: bool = false:
	set(v):
		selected = v
		_restyle()
var click_sound: String = "click"
var allow_focus: bool = true

var _bg: NinePatchRect
var _label: Label
var _icon: Sprite2D
var _state: String = "normal"
var _font_kind: String


func _init(txt: String = "", w: int = 96, h: int = 24, font_kind: String = "light", icon_name: String = "") -> void:
	_font_kind = font_kind
	custom_minimum_size = Vector2(w, h)
	size = Vector2(w, h)
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = UIKit.nine("res://assets/ui/plaque_normal.png", 8, size)
	add_child(_bg)
	_label = UIKit.label(txt, font_kind, HORIZONTAL_ALIGNMENT_CENTER)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.size = size
	add_child(_label)
	text = txt
	if icon_name != "":
		_icon = UIKit.icon(icon_name)
		add_child(_icon)
		_icon.position = UIKit.snap((size - Vector2(16, 16)) / 2.0)
	mouse_entered.connect(_on_enter)
	mouse_exited.connect(_on_exit)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	resized.connect(_on_resized)


func _on_resized() -> void:
	if _bg:
		_bg.size = size
		_label.size = size
		if _icon:
			_icon.position = UIKit.snap((size - Vector2(16, 16)) / 2.0)


func _on_enter() -> void:
	if disabled:
		return
	_state = "hover"
	AudioManager.play("hover")
	_restyle()


func _on_exit() -> void:
	_state = "normal"
	_restyle()


func _restyle() -> void:
	if _bg == null:
		return
	var st := "disabled" if disabled else ("pressed" if (_state == "pressed" or selected) else ("hover" if _state == "hover" else "normal"))
	_bg.texture = UIKit.tex("res://assets/ui/plaque_%s.png" % st)
	var down := 1 if st == "pressed" else 0
	_label.position = Vector2(0, down)
	if _icon:
		_icon.position = UIKit.snap((size - Vector2(16, 16)) / 2.0) + Vector2(0, down)
	var col := Color.WHITE
	if disabled:
		col = UIKit.DIM
	elif selected:
		col = UIKit.GOLD
	_label.add_theme_color_override("font_color", col)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_state = "pressed"
			_restyle()
			accept_event()
		elif _state == "pressed":
			_state = "hover" if Rect2(Vector2.ZERO, size).has_point(event.position) else "normal"
			_restyle()
			if Rect2(Vector2.ZERO, size).has_point(event.position) and not UIKit.scroll_drag:
				_fire()
			accept_event()
	elif event.is_action_pressed("ui_accept") and has_focus():
		_fire()
		accept_event()


func _fire() -> void:
	AudioManager.play(click_sound)
	pressed.emit()


func _draw() -> void:
	if has_focus() and not disabled:
		var c := UIKit.GOLD
		draw_rect(Rect2(2, 2, size.x - 4, 1), c)
		draw_rect(Rect2(2, size.y - 3, size.x - 4, 1), c)
		draw_rect(Rect2(2, 2, 1, size.y - 4), c)
		draw_rect(Rect2(size.x - 3, 2, 1, size.y - 4), c)


func set_icon(name: String) -> void:
	if _icon == null:
		_icon = UIKit.icon(name)
		add_child(_icon)
	else:
		_icon.texture = UIKit.tex("res://assets/ui/icon_%s.png" % name)
	_restyle()
