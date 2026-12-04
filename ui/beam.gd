class_name Beam
extends Control
## A pixel-perfect laser beam: Bresenham steps drawn as small squares, flickering for a moment.

var from_pt: Vector2 = Vector2.ZERO
var to_pt: Vector2 = Vector2.ZERO
var _t: float = 0.0
var _life: float = 0.3


func fire(a: Vector2, b: Vector2) -> void:
	from_pt = a.round()
	to_pt = b.round()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _t >= _life:
		queue_free()


func _draw() -> void:
	var x0 := int(from_pt.x)
	var y0 := int(from_pt.y)
	var x1 := int(to_pt.x)
	var y1 := int(to_pt.y)
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var core := Color("ffffff") if int(_t * 30.0) % 2 == 0 else Color("e0f4f8")
	var glow := Color("86b8d4")
	var guard := 0
	while guard < 2000:
		guard += 1
		draw_rect(Rect2(x0 - 2, y0 - 2, 5, 5), glow)
		draw_rect(Rect2(x0 - 1, y0 - 1, 3, 3), core)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	# impact flash
	draw_rect(Rect2(x1 - 5, y1 - 5, 11, 11), Color("e0f4f8", 0.5))
