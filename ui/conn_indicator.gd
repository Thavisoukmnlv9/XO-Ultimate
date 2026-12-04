class_name ConnIndicator
extends Control
## Signal-bar icon + round-trip time. `source` returns milliseconds: -1 = offline, 0 = this is the host.

var source: Callable
var _icon: Sprite2D
var _label: Label
var _t: float = 1.0


func _init(src: Callable) -> void:
	source = src
	size = Vector2(56, 16)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon = UIKit.icon("bars_3")
	add_child(_icon)
	_label = UIKit.label("", "light")
	_label.position = Vector2(18, 4)
	add_child(_label)
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	if source.is_valid():
		show_ms(int(source.call()))


func show_ms(ms: int) -> void:
	_icon.texture = UIKit.tex("res://assets/ui/icon_%s.png" % bars_for(ms))
	_label.text = "OFF" if ms < 0 else ("HOST" if ms == 0 else "%dMS" % ms)
	UIKit.tint(_label, UIKit.BAD if ms < 0 or ms >= 200 else Color.WHITE)


static func bars_for(ms: int) -> String:
	if ms < 0:
		return "offline"
	if ms < 80:
		return "bars_3"
	if ms < 200:
		return "bars_2"
	return "bars_1"
