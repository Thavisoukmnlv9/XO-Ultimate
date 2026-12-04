class_name RoomBg
extends Node2D
## The tea-house backdrop, assembled from layered reusable pieces for any viewport size.
## Ambient life: flickering lantern glow, bobbing steam spirits, drifting sakura petals.

const A := "res://assets/bg/"

var vp: Vector2i = Vector2i(640, 360)
var wall_h: int = 124

var _glows: Array = []      # [sprite_a, sprite_b]
var _ghosts: Array = []     # [sprite, base_y]
var _petals: Array = []     # [sprite, speed, phase, base_x]
var _t: float = 0.0


func build(v: Vector2i) -> void:
	for c in get_children():
		c.free()
	_glows.clear()
	_ghosts.clear()
	_petals.clear()
	vp = v
	wall_h = clampi(int(round(vp.y * 0.345)), 110, 170)
	_tile(A + "wall_tile.png", Rect2(0, 0, vp.x, wall_h))
	_tile(A + "wainscot.png", Rect2(0, wall_h - 38, vp.x, 38), true)
	_tile(A + "table_tile.png", Rect2(0, wall_h + 4, vp.x, vp.y - wall_h - 4))
	_tile(A + "lip.png", Rect2(0, wall_h - 4, vp.x, 20), true)

	var narrow := vp.x < 520
	var win_t := UIKit.tex(A + "window.png")
	var door_t := UIKit.tex(A + "doorway.png")
	var win_pos := Vector2(8 if narrow else 14, 10)
	_add(A + "window.png", win_pos)
	var door_x := vp.x - door_t.get_width() - 8 if narrow else (vp.x - door_t.get_width()) / 2
	_add(A + "doorway.png", Vector2(door_x, wall_h - door_t.get_height()))
	if not narrow:
		var shelf_t := UIKit.tex(A + "shelf.png")
		_add(A + "shelf.png", Vector2(vp.x - shelf_t.get_width() - 4, 6))
	var lx: Array = [door_x - 22]
	if door_x + door_t.get_width() + 24 < vp.x - 10:
		lx.append(door_x + door_t.get_width() + 24)
	for x in lx:
		_lantern(x)
	_ghost(Vector2(maxi(win_pos.x + win_t.get_width() + 4, 4), 34))
	if not narrow:
		_ghost(Vector2(door_x + door_t.get_width() + 42, 50))
	# table dressing: tea set bottom-left, sake bottom-right
	if not narrow:
		_add(A + "tea_set.png", Vector2(10, vp.y - 54))
		_add(A + "sake_set.png", Vector2(vp.x - 70, vp.y - 60))
	for i in 7:
		_petal(i)
	set_process(not Settings.reduced_motion)


func _tile(path: String, rect: Rect2, horizontal_only: bool = false) -> void:
	var t := TextureRect.new()
	t.texture = UIKit.tex(path)
	t.stretch_mode = TextureRect.STRETCH_TILE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = rect.position
	t.size = rect.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)


func _add(path: String, pos: Vector2) -> Sprite2D:
	var s := UIKit.sprite(path, UIKit.snap(pos))
	add_child(s)
	return s


func _lantern(cx: float) -> void:
	var lt := UIKit.tex(A + "lantern.png")
	var cord := ColorRect.new()
	cord.color = Color("4a2c1d")
	cord.position = Vector2(cx, 0)
	cord.size = Vector2(1, 8)
	add_child(cord)
	_add(A + "lantern.png", Vector2(cx - lt.get_width() / 2, 7))
	var ca := Vector2(cx - 100, 7 + lt.get_height() / 2 - 100)
	var ga := _add(A + "glow_a.png", ca)
	var gb := _add(A + "glow_b.png", ca)
	gb.visible = false
	_glows.append([ga, gb, randf() * 2.0])


func _ghost(pos: Vector2) -> void:
	var g := _add(A + "ghost.png", pos)
	_ghosts.append([g, pos.y])


func _petal(i: int) -> void:
	var s := Sprite2D.new()
	s.texture = UIKit.tex("res://assets/fx/petals.png")
	s.hframes = 6
	s.frame = i % 4
	s.centered = false
	s.position = Vector2(randi() % maxi(vp.x, 1), randi() % maxi(vp.y, 1))
	add_child(s)
	_petals.append([s, 7.0 + (i % 3) * 3.0, randf() * TAU, s.position.x])


func _process(delta: float) -> void:
	_t += delta
	for g in _glows:
		var on_a := int((_t + g[2]) / 0.6) % 2 == 0
		g[0].visible = on_a
		g[1].visible = not on_a
	for g in _ghosts:
		g[0].position.y = g[1] + (1 if int(_t * 1.6) % 2 == 0 else 0)
	for p in _petals:
		var s: Sprite2D = p[0]
		s.position.y += p[1] * delta
		s.position.x = p[3] + sin(_t * 0.7 + p[2]) * 10.0
		if s.position.y > vp.y + 8:
			s.position.y = -8
			p[3] = randf() * vp.x
