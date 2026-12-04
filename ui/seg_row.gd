class_name SegRow
extends Control
## A row of mutually exclusive plaque buttons (board size, win length, ...).

signal value_changed(value)

var value = null
var _buttons: Array = []
var _values: Array = []


func _init(labels: Array, values: Array, initial, btn_w: int = 40, btn_h: int = 20, gap: int = 4) -> void:
	_values = values
	btn_h = UIKit.th(btn_h)
	var x := 0
	for i in labels.size():
		var b := PixelButton.new(str(labels[i]), btn_w, btn_h)
		b.position = Vector2(x, 0)
		b.pressed.connect(_pick.bind(i))
		add_child(b)
		_buttons.append(b)
		x += btn_w + gap
	custom_minimum_size = Vector2(x - gap, btn_h)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_value(initial)


func set_value(v) -> void:
	value = v
	for i in _buttons.size():
		_buttons[i].selected = (_values[i] == v)


func set_enabled(v, enabled: bool) -> void:
	for i in _buttons.size():
		if _values[i] == v:
			_buttons[i].disabled = not enabled


func _pick(i: int) -> void:
	if _values[i] == value:
		return
	set_value(_values[i])
	value_changed.emit(value)
