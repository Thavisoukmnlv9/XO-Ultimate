class_name InfoPanel
extends Control
## A modal sheet with a title and scrolling text (used to read a room's rules). CLOSE or a tap
## on the dim area dismisses it; it never decides anything.

signal closed


func _init(v: Vector2i, title: String, text: String) -> void:
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 85
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := mini(360, v.x - 16)
	var bh := UIKit.th(22)
	var h := mini(v.y - 16, 280)
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, (v.y - h) / 2.0))
	add_child(p)
	var t := UIKit.label(title, "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	t.size = Vector2(w, 16)
	t.position = Vector2(0, 10)
	p.add_child(t)
	var form := ScrollForm.new(Vector2(w - 24, h - 34 - bh - 18), "")
	form.position = Vector2(12, 32)
	p.add_child(form)
	var l := UIKit.label(text, "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 32)
	l.position = Vector2(2, 2)
	form.body.add_child(l)
	form.finish(int(l.get_minimum_size().y) + 8 if l.get_minimum_size().y > 0 else 40)
	var b := PixelButton.new("CLOSE", w - 24, bh)
	b.position = Vector2(12, h - bh - 8)
	b.pressed.connect(func(): closed.emit())
	p.add_child(b)
	b.call_deferred("grab_focus")
