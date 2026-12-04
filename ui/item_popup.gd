class_name ItemPopup
extends Control
## Full-screen reveal overlays: the item card flip, and the demon encounter.
## Usage:  await popup.run(item, subtitle)   /   await popup.run_demon(count)

var _dismiss: bool = false
var _vp: Vector2i


func _init(v: Vector2i) -> void:
	_vp = v
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60


func _dim() -> void:
	var d := ColorRect.new()
	d.color = Color(0.17, 0.10, 0.08, 0.72)
	d.size = Vector2(_vp)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(d)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_dismiss = true
		accept_event()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		_dismiss = true
		get_viewport().set_input_as_handled()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds and not _dismiss and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()


func run(item: int, subtitle: String = "", title: String = "YOU FOUND") -> void:
	_dim()
	var fast := Settings.reduced_motion
	var cx := _vp.x / 2.0
	var top := maxf(8.0, _vp.y / 2.0 - 96.0)
	var t := UIKit.label(title, "light", HORIZONTAL_ALIGNMENT_CENTER)
	t.size = Vector2(_vp.x, 12)
	t.position = Vector2(0, top - 14)
	add_child(t)
	var card := UIKit.holder(Vector2(48, 64))
	card.position = Vector2(cx - 24, top)
	card.pivot_offset = Vector2(24, 32)
	card.scale = Vector2(2, 2)
	add_child(card)
	var back := UIKit.sprite("res://assets/fx/card_back.png", Vector2(-1, -1))
	card.add_child(back)
	var front := UIKit.sprite("res://assets/fx/card_front.png", Vector2(-1, -1))
	front.visible = false
	card.add_child(front)
	var icon := AnimSprite.new().play_sheet(UIKit.item_idle_path(item), 4, 4.0)
	icon.position = Vector2(8, 16)
	icon.visible = false
	card.add_child(icon)
	AudioManager.play("reveal")
	if not fast:
		var tw := create_tween()
		tw.tween_property(card, "scale:x", 0.0, 0.14)
		await tw.finished
	back.visible = false
	front.visible = true
	icon.visible = true
	if not fast:
		var tw2 := create_tween()
		tw2.tween_property(card, "scale:x", 2.0, 0.14)
		await tw2.finished
	else:
		card.scale = Vector2(2, 2)
	var nm := UIKit.tint(UIKit.label(ItemTypes.name_of(item).to_upper(), "gold2", HORIZONTAL_ALIGNMENT_CENTER), Color.WHITE)
	nm.size = Vector2(_vp.x, 20)
	nm.position = Vector2(0, top + 136)
	add_child(nm)
	var desc_text := subtitle if subtitle != "" else str(ItemTypes.DESCRIPTIONS.get(item, "")).to_upper()
	var ds := UIKit.label(desc_text, "light", HORIZONTAL_ALIGNMENT_CENTER, mini(_vp.x - 24, 360))
	ds.position = Vector2((_vp.x - ds.size.x) / 2.0, top + 160)
	ds.size = Vector2(mini(_vp.x - 24, 360), 10)
	add_child(ds)
	var hint := UIKit.label("TAP TO CONTINUE", "light", HORIZONTAL_ALIGNMENT_CENTER)
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.size = Vector2(_vp.x, 10)
	hint.position = Vector2(0, mini(_vp.y - 16, int(top) + 186))
	add_child(hint)
	await _wait(1.0 if fast else 2.4)
	queue_free()


func run_demon(count: int) -> void:
	_dim()
	AudioManager.play("demon")
	var cx := _vp.x / 2.0
	var top := maxf(10.0, _vp.y / 2.0 - 100.0)
	var holder := UIKit.holder(Vector2(32, 32))
	holder.position = Vector2(cx - 64, top)
	holder.pivot_offset = Vector2(0, 0)
	holder.scale = Vector2(4, 4)
	add_child(holder)
	var d := AnimSprite.new()
	holder.add_child(d)
	d.play_sheet("res://assets/items/demon_act.png", 6, 8.0, false)
	d.finished.connect(func(): d.play_sheet("res://assets/items/demon_idle.png", 4, 5.0))
	var shout := UIKit.label("YOU WOKE ME, MORTAL!", "gold2", HORIZONTAL_ALIGNMENT_CENTER, _vp.x - 20)
	shout.position = Vector2(10, top + 138)
	shout.size = Vector2(_vp.x - 20, 20)
	add_child(shout)
	var what := "IT EATS %d OF YOUR OWN SYMBOLS!" % count if count > 0 else "YOU HAD NOTHING IT COULD EAT. LUCKY!"
	var ds := UIKit.label(what, "light", HORIZONTAL_ALIGNMENT_CENTER, _vp.x - 20)
	ds.position = Vector2(10, top + 166)
	ds.size = Vector2(_vp.x - 20, 10)
	add_child(ds)
	if not Settings.reduced_motion:
		var tw := create_tween().set_loops(8)
		tw.tween_property(holder, "position:x", cx - 64 + 3, 0.05)
		tw.tween_property(holder, "position:x", cx - 64 - 3, 0.05)
	await _wait(1.0 if Settings.reduced_motion else 2.2)
	queue_free()
