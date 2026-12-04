class_name ConfirmDialog
extends Control
## Small yes / no dialog with a red hanko stamp. `await dialog.ask()` returns true for YES.

signal answered(yes: bool)

var _text: String
var _vp: Vector2i
var _done: bool = false


func _init(v: Vector2i, text: String) -> void:
	_vp = v
	_text = text
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 70
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := mini(260, v.x - 20)
	var bh := UIKit.th(22)
	var h := 74 + bh
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, (v.y - h) / 2.0))
	add_child(p)
	var stamp := UIKit.sprite("res://assets/ui/stamp.png", Vector2(8, 8))
	p.add_child(stamp)
	var l := UIKit.label(text, "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 48)
	l.position = Vector2(38, 10)
	p.add_child(l)
	var yes := PixelButton.new("YES", 80, bh)
	yes.position = Vector2(w / 2 - 88, h - bh - 8)
	yes.pressed.connect(_answer.bind(true))
	p.add_child(yes)
	var no := PixelButton.new("NO", 80, bh)
	no.position = Vector2(w / 2 + 8, h - bh - 8)
	no.pressed.connect(_answer.bind(false))
	p.add_child(no)
	yes.call_deferred("grab_focus")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_answer(false)
		get_viewport().set_input_as_handled()


func _answer(yes: bool) -> void:
	if _done:
		return
	_done = true
	answered.emit(yes)
	queue_free()


func ask() -> bool:
	return await answered
