class_name NetDialog
extends Control
## Modal notice for network trouble: "AYA LOST CONNECTION - 45", "RECONNECTING TO THE HOST...".
## Optional countdown and buttons; it never decides anything itself.

signal chosen(index: int)

var _text: Label
var _count: Label
var _left: float = -1.0


## buttons: captions, left to right. seconds < 0 = no countdown.
func _init(v: Vector2i, text: String, seconds: float = -1.0, buttons: Array = []) -> void:
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 85
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := mini(280, v.x - 20)
	var bh := UIKit.th(22)
	var h := 64 + (bh + 10 if not buttons.is_empty() else 0)
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, (v.y - h) / 2.0))
	add_child(p)
	var lan := UIKit.icon("lan", Vector2(10, 10))
	p.add_child(lan)
	_text = UIKit.label(text, "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 44)
	_text.position = Vector2(32, 12)
	p.add_child(_text)
	_count = UIKit.label("", "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	_count.size = Vector2(w, 16)
	_count.position = Vector2(0, 36)
	p.add_child(_count)
	_left = seconds
	var n := buttons.size()
	if n > 0:
		var bw := (w - 16 - (n - 1) * 8) / n
		for i in n:
			var b := PixelButton.new(str(buttons[i]), bw, bh)
			b.position = Vector2(8 + i * (bw + 8), h - bh - 8)
			b.pressed.connect(func(): chosen.emit(i))
			p.add_child(b)
	_tick()
	set_process(seconds >= 0)


func set_text(t: String) -> void:
	_text.text = t


func _process(delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	_tick()


func _tick() -> void:
	_count.text = "" if _left < 0 else str(int(ceil(_left)))
