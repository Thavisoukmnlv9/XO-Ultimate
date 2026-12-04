extends Node
## Screen switching with a pixel column-wipe, plus whole-number window scaling.
## Screens are scripts in res://scenes/<name>.gd (extends Control); they may define setup(args) and _relayout().

const SCREENS_DIR := "res://scenes/"
const COLUMNS := 12
const WIPE_COLOR := Color("2b1a14")

var current: Node = null
var current_name: String = ""
var vp: Vector2i = Vector2i(640, 360)
var busy: bool = false

var _wipe_layer: CanvasLayer
var _cols: Array = []
var _queued: Array = []


func _ready() -> void:
	var win := get_window()
	win.min_size = Vector2i(480, 300)
	win.size_changed.connect(_on_window_resized)
	_build_wipe()
	_on_window_resized()


func _on_window_resized() -> void:
	var win := get_window()
	var v := LayoutCalc.viewport_for(win.size)
	if win.content_scale_size != v:
		win.content_scale_size = v
	vp = v
	UIKit.touch = v.y > v.x
	if current != null and current.has_method("_relayout"):
		current.call_deferred("_relayout")


func _build_wipe() -> void:
	_wipe_layer = CanvasLayer.new()
	_wipe_layer.layer = 100
	add_child(_wipe_layer)
	for i in COLUMNS:
		var r := ColorRect.new()
		r.color = WIPE_COLOR
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = Vector2.ZERO
		_wipe_layer.add_child(r)
		_cols.append(r)


func _wipe(cover: bool) -> void:
	var w := ceili(float(vp.x) / COLUMNS) + 1
	var tw := create_tween().set_parallel(true)
	for i in COLUMNS:
		var r: ColorRect = _cols[i]
		r.position = Vector2(i * (vp.x / COLUMNS), 0)
		r.size = Vector2(w, 0 if cover else vp.y)
		var delay := i * 0.018
		tw.tween_property(r, "size:y", float(vp.y) if cover else 0.0, 0.16).set_delay(delay)
	await tw.finished


func go(screen: String, args: Dictionary = {}, instant: bool = false) -> void:
	if busy:
		# LAN screens can be told to move on while a wipe is running: keep the latest request.
		_queued = [screen, args]
		return
	busy = true
	var quick := instant or Settings.reduced_motion
	if not quick and current != null:
		await _wipe(true)
	if current != null:
		remove_child(current)
		current.queue_free()
	var script = load(SCREENS_DIR + screen + ".gd")
	var node: Control = script.new()
	node.name = screen
	if node.has_method("setup"):
		node.call("setup", args)
	add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	current = node
	current_name = screen
	if not quick:
		await _wipe(false)
	busy = false
	if not _queued.is_empty():
		var q: Array = _queued
		_queued = []
		go(q[0], q[1])


func quit_game() -> void:
	get_tree().quit()


## Save what the viewport shows (used by the --shot test hook).
func save_screenshot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
