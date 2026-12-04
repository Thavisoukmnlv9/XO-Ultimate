class_name Stepper
extends Control
## [-] value [+] for whole numbers (or a list of labelled values). Holding is not needed: each tap
## moves one step; `big` steps let the ends of long ranges be reached quickly.

signal value_changed(value: int)

var value: int = 0
var lo: int = 0
var hi: int = 10
var step: int = 1
var fmt: Callable = Callable()

var _label: Label
var _minus: PixelButton
var _plus: PixelButton


func _init(initial: int, lo_: int, hi_: int, w: int = 96, step_: int = 1, formatter: Callable = Callable()) -> void:
	lo = lo_
	hi = hi_
	step = step_
	fmt = formatter
	var h := UIKit.th(20)
	var bw := maxi(20, h if UIKit.touch else 20)
	w = maxi(w, 2 * bw + 4 + 52)   # the value always has room for "20X20" / "AUTO 50"
	custom_minimum_size = Vector2(w, h)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minus = PixelButton.new("-", bw, h)
	_minus.pressed.connect(func(): set_value(value - step, true))
	add_child(_minus)
	_plus = PixelButton.new("+", bw, h)
	_plus.position = Vector2(w - bw, 0)
	_plus.pressed.connect(func(): set_value(value + step, true))
	add_child(_plus)
	var bg := UIKit.panel("paper", Vector2(w - 2 * bw - 4, h))
	bg.position = Vector2(bw + 2, 0)
	add_child(bg)
	_label = UIKit.label("", "dark", HORIZONTAL_ALIGNMENT_CENTER)
	_label.size = Vector2(bg.size.x, h)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bg.add_child(_label)
	set_value(initial, false)


func set_value(v: int, emit: bool = false) -> void:
	v = clampi(v, lo, hi)
	var changed := v != value
	value = v
	_label.text = fmt.call(v) if fmt.is_valid() else str(v)
	_minus.disabled = value <= lo
	_plus.disabled = value >= hi
	if emit and changed:
		value_changed.emit(value)
