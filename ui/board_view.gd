class_name BoardView
extends Control
## The physical wooden board: mat, frame, tiles and the characters standing on them.
## Pure presentation: it never decides anything, it only shows what the game screen tells it to.

signal cell_pressed(i: int)

const FRAME := 14
const GAP := 2
const STATE_FRAME := {"hover": 4, "selected": 5, "invalid": 6, "frozen": 7, "win": 8}

var n: int = 5
var cell: int = 36
var board_px: int = 0
var cursor: int = -1
var show_cursor: bool = false
var hoverable: Array = []

var _hover: int = -1
var _nodes: Array = []
var _tiles: Array = []
var _pieces: Array = []
var _shadows: Array = []
var _shields: Array = []
var _owner: Array = []
var _targets: Array = []
var _frozen: Dictionary = {}
var _won: Dictionary = {}
var _flash: int = -1
var _blink: float = 0.0


func build(n_: int, cell_: int) -> void:
	for c in get_children():
		c.free()
	n = n_
	cell = cell_
	board_px = LayoutCalc.board_px(n, cell)
	size = Vector2(board_px, board_px)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_nodes.clear()
	_tiles.clear()
	_pieces.clear()
	_shadows.clear()
	_shields.clear()
	_owner.clear()
	_frozen.clear()
	_won.clear()
	_targets.clear()
	var mat := UIKit.nine("res://assets/board/mat9.png", 6, Vector2(board_px + 24, board_px + 24))
	mat.position = Vector2(-12, -12)
	add_child(mat)
	var frame := UIKit.nine("res://assets/board/frame9.png", 14, size)
	add_child(frame)
	for i in n * n:
		var node := Node2D.new()
		node.position = _origin(i)
		add_child(node)
		var tile := Sprite2D.new()
		tile.texture = UIKit.tex("res://assets/board/tiles_%d.png" % cell)
		tile.hframes = 9
		tile.frame = i % 4
		tile.centered = false
		node.add_child(tile)
		_nodes.append(node)
		_tiles.append(tile)
		_pieces.append(null)
		_shadows.append(null)
		_shields.append(null)
		_owner.append(0)
	set_process(true)


func _origin(i: int) -> Vector2:
	return Vector2(FRAME + (i % n) * (cell + GAP), FRAME + (i / n) * (cell + GAP))


func center_of(i: int) -> Vector2:
	return _origin(i) + Vector2(cell / 2.0, cell / 2.0)


func cell_at(pos: Vector2) -> int:
	var x := int(pos.x) - FRAME
	var y := int(pos.y) - FRAME
	if x < 0 or y < 0:
		return -1
	var step := cell + GAP
	var cx := x / step
	var cy := y / step
	if cx >= n or cy >= n or x % step >= cell or y % step >= cell:
		return -1
	return cy * n + cx


# ------------------------------------------------------------------ tiles
func _refresh_tile(i: int) -> void:
	var f := i % 4
	if _frozen.has(i):
		f = STATE_FRAME["frozen"]
	if _won.has(i):
		f = STATE_FRAME["win"]
	elif i == _flash:
		f = STATE_FRAME["invalid"]
	elif i in _targets:
		f = STATE_FRAME["selected"]
	elif not _frozen.has(i) and ((i == _hover and i in hoverable) or (show_cursor and i == cursor and i in hoverable)):
		f = STATE_FRAME["hover"]
	_tiles[i].frame = f


func refresh_all_tiles() -> void:
	for i in n * n:
		_refresh_tile(i)


func set_hoverable(cells: Array) -> void:
	hoverable = cells
	refresh_all_tiles()


func set_targets(cells: Array) -> void:
	_targets = cells
	refresh_all_tiles()


func set_frozen(i: int, on: bool) -> void:
	if on:
		_frozen[i] = true
	else:
		_frozen.erase(i)
	_refresh_tile(i)


func set_win(cells: Array) -> void:
	for i in cells:
		_won[i] = true
		_refresh_tile(i)
		var a: AnimSprite = _pieces[i]
		if a != null:
			var who := "daruma" if _owner[i] == 1 else "mochi"
			a.play_sheet("res://assets/chars/%s_cheer.png" % who, 4, 6.0, true, randf())


func flash_invalid(i: int) -> void:
	if i < 0 or i >= n * n:
		return
	_flash = i
	_refresh_tile(i)
	var node: Node2D = _nodes[i]
	var base := _origin(i)
	if not Settings.reduced_motion:
		var tw := create_tween()
		for dx in [3, -3, 2, -2, 0]:
			tw.tween_property(node, "position:x", base.x + dx, 0.04)
	await get_tree().create_timer(0.28).timeout
	if _flash == i:
		_flash = -1
		_refresh_tile(i)


# ------------------------------------------------------------------ pieces
func owner_at(i: int) -> int:
	return _owner[i]


func clear_piece(i: int) -> void:
	if _pieces[i] != null:
		_pieces[i].queue_free()
		_pieces[i] = null
	if _shadows[i] != null:
		_shadows[i].queue_free()
		_shadows[i] = null
	if _shields[i] != null:
		_shields[i].queue_free()
		_shields[i] = null
	_owner[i] = 0


func put_piece(i: int, owner: int, animate: bool) -> void:
	clear_piece(i)
	_owner[i] = owner
	var node: Node2D = _nodes[i]
	var sh := UIKit.sprite("res://assets/fx/shadow.png", Vector2((cell - 24) / 2, cell - 13))
	node.add_child(sh)
	_shadows[i] = sh
	var who := "daruma" if owner == 1 else "mochi"
	var a := AnimSprite.new()
	var rest := Vector2((cell - 32) / 2, (cell - 32) / 2 - 1)
	a.position = rest
	node.add_child(a)
	_pieces[i] = a
	var idle := func():
		a.play_sheet("res://assets/chars/%s_idle.png" % who, 4, 3.0 + owner * 0.35, true, randf())
	if animate and not Settings.reduced_motion:
		a.position = rest + Vector2(0, -12)
		a.play_sheet("res://assets/chars/%s_place.png" % who, 6, 14.0, false)
		a.finished.connect(idle)
		var tw := create_tween()
		tw.tween_property(a, "position", rest, 0.08)
	else:
		idle.call()


## Snap the board to a public view without animation (LAN: after a batch, a rejoin or a resync).
func sync_from(view: Dictionary) -> void:
	for i in n * n:
		var o := int(view["owner"][i])
		if o == 0:
			if _owner[i] != 0 or _pieces[i] != null:
				clear_piece(i)
		elif _owner[i] != o or _pieces[i] == null:
			put_piece(i, o, false)
		set_shield(i, o != 0 and int(view["shield"][i]) == 1)
		set_frozen(i, int(view["frozen_by"][i]) != 0)


func hit_piece(i: int) -> void:
	var a: AnimSprite = _pieces[i]
	if a == null:
		return
	var who := "daruma" if _owner[i] == 1 else "mochi"
	var sh: Sprite2D = _shadows[i]
	var sd: Sprite2D = _shields[i]
	_pieces[i] = null
	_shadows[i] = null
	_shields[i] = null
	_owner[i] = 0
	if sd != null:
		sd.queue_free()
	a.play_sheet("res://assets/chars/%s_hit.png" % who, 6, 14.0, false)
	a.finished.connect(func():
		a.queue_free()
		if sh != null:
			sh.queue_free())


func set_shield(i: int, on: bool) -> void:
	if on and _shields[i] == null and _pieces[i] != null:
		var s := AnimSprite.new().play_sheet("res://assets/fx/shield_fx.png", 4, 5.0, true, randf())
		s.position = Vector2((cell - 48) / 2, (cell - 48) / 2 - 1)
		s.modulate = Color(1, 1, 1, 0.85)
		_nodes[i].add_child(s)
		_shields[i] = s
	elif not on and _shields[i] != null:
		_shields[i].queue_free()
		_shields[i] = null


func swap_pieces(a: int, b: int) -> void:
	## Slide the two characters across and exchange them (the game state already swapped).
	var pa: AnimSprite = _pieces[a]
	var pb: AnimSprite = _pieces[b]
	var oa: int = _owner[a]
	var ob: int = _owner[b]
	var sa: Sprite2D = _shields[a]
	var sb: Sprite2D = _shields[b]
	if pa == null or pb == null:
		return
	var rest_a := pa.position
	var rest_b := pb.position
	var delta := _origin(b) - _origin(a)
	if not Settings.reduced_motion:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(pa, "position", rest_a + delta, 0.35)
		tw.tween_property(pb, "position", rest_b - delta, 0.35)
		await tw.finished
	# hand the nodes over to the other cell
	pa.reparent(_nodes[b], false)
	pb.reparent(_nodes[a], false)
	pa.position = rest_a
	pb.position = rest_b
	_pieces[a] = pb
	_pieces[b] = pa
	_owner[a] = ob
	_owner[b] = oa
	_shields[a] = sb
	_shields[b] = sa
	if sa != null:
		sa.reparent(_nodes[b], false)
	if sb != null:
		sb.reparent(_nodes[a], false)


## One-shot sprite sheet effect centred on a cell (or any local point).
func fx_at(point: Vector2, path: String, frames: int, fps: float, px: Vector2) -> AnimSprite:
	var a := AnimSprite.new()
	a.play_sheet(path, frames, fps, false)
	a.position = (point - px / 2.0).round()
	add_child(a)
	a.finished.connect(a.queue_free)
	return a


func shake(strength: int = 3) -> void:
	if Settings.reduced_motion:
		return
	var base := position
	var tw := create_tween()
	for k in 6:
		var s := strength if k % 2 == 0 else -strength
		tw.tween_property(self, "position", base + Vector2(s, (k % 3) - 1), 0.03)
	tw.tween_property(self, "position", base, 0.03)


# ------------------------------------------------------------------ input
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := cell_at(event.position)
		if i != _hover:
			var old := _hover
			_hover = i
			if old >= 0:
				_refresh_tile(old)
			if i >= 0:
				_refresh_tile(i)
				cursor = i
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var i := cell_at(event.position)
		if i >= 0:
			cursor = i
			cell_pressed.emit(i)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover >= 0:
		var old := _hover
		_hover = -1
		_refresh_tile(old)


func move_cursor(dx: int, dy: int) -> void:
	if cursor < 0:
		cursor = 0
	else:
		var x := clampi(cursor % n + dx, 0, n - 1)
		var y := clampi(cursor / n + dy, 0, n - 1)
		cursor = y * n + x
	show_cursor = true
	refresh_all_tiles()
	queue_redraw()


func _process(delta: float) -> void:
	if show_cursor:
		_blink += delta
		queue_redraw()


func _draw() -> void:
	if not show_cursor or cursor < 0 or cursor >= n * n:
		return
	if int(_blink * 3.0) % 2 == 1:
		return
	var o := _origin(cursor)
	var c := UIKit.GOLD
	var s := 5
	for corner in [Vector2(0, 0), Vector2(cell - s, 0), Vector2(0, cell - s), Vector2(cell - s, cell - s)]:
		var p: Vector2 = o + corner
		var left: bool = corner.x == 0
		var top: bool = corner.y == 0
		draw_rect(Rect2(p.x, p.y + (0 if top else s - 1), s, 1), c)
		draw_rect(Rect2(p.x + (0 if left else s - 1), p.y, 1, s), c)
