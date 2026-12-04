class_name ScrollForm
extends Control
## A clipped, vertically scrolling area for long forms. Drag anywhere (also on top of buttons) or
## use the mouse wheel to scroll; a drag never presses the button it started on. The scroll
## position is remembered per `key`, so a relayout (rotation, resize) keeps your place.
## Put rows in `body` and call `finish(height)` once they are all added.

const SLOP := 6.0

static var _memory: Dictionary = {}

var body: Control
var key: String = ""
var content_h: float = 0.0
var scroll: float = 0.0

var _pressing: bool = false
var _dragging: bool = false
var _press_y: float = 0.0
var _press_scroll: float = 0.0
var _bar: ColorRect


func _init(sz: Vector2, memory_key: String = "") -> void:
	key = memory_key
	size = sz
	custom_minimum_size = sz
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size = Vector2(sz.x, sz.y)
	add_child(body)
	_bar = ColorRect.new()
	_bar.color = Color(0.17, 0.10, 0.08, 0.45)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)


func finish(height: float) -> void:
	content_h = height
	body.size = Vector2(size.x, maxf(size.y, height))
	scroll = float(_memory.get(key, 0.0)) if key != "" else 0.0
	_apply()


func max_scroll() -> float:
	return maxf(0.0, content_h - size.y)


func scroll_to(y: float) -> void:
	scroll = y
	_apply()


## Make sure a child row (in body coordinates) is visible, e.g. after keyboard focus moves.
func reveal(top: float, h: float) -> void:
	if top < scroll:
		scroll_to(top - 4)
	elif top + h > scroll + size.y:
		scroll_to(top + h - size.y + 4)


func _apply() -> void:
	scroll = roundf(clampf(scroll, 0.0, max_scroll()))
	body.position = Vector2(0, -scroll)
	if key != "":
		_memory[key] = scroll
	var ms := max_scroll()
	_bar.visible = ms > 0.0
	if ms > 0.0:
		var bh := maxf(12.0, size.y * size.y / content_h)
		_bar.size = Vector2(2, roundf(bh))
		_bar.position = Vector2(size.x - 3, roundf((size.y - bh) * scroll / ms))


func _inside(global_pos: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(global_pos)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if not _inside(event.global_position) and not _pressing:
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP and _inside(event.global_position):
			scroll_to(scroll - 24)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN and _inside(event.global_position):
			scroll_to(scroll + 24)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_dragging = false
				_press_y = event.global_position.y
				_press_scroll = scroll
				UIKit.scroll_drag = false
			else:
				_pressing = false
				if _dragging:
					# the button under the finger sees this release; it must not fire
					UIKit.scroll_drag = true
					_reset_drag.call_deferred()
				_dragging = false
	elif event is InputEventMouseMotion and _pressing:
		var dy: float = event.global_position.y - _press_y
		if not _dragging and absf(dy) > SLOP and max_scroll() > 0.0:
			_dragging = true
		if _dragging:
			scroll_to(_press_scroll - dy)


func _reset_drag() -> void:
	UIKit.scroll_drag = false
