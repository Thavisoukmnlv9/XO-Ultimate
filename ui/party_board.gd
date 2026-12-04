class_name PartyBoard
extends Control
## Zoomable, pannable board for party matches (3x3 up to 20x20, up to 8 seats).
## It draws every cell itself from sheets pre-rendered for each zoom step, so zooming switches to a
## different sheet instead of scaling: pixels stay crisp at every step. Only visible cells are drawn.
## Pure presentation: it shows a public view, plays small animations and reports taps.
##
## Input: tap a cell to play it. Drag to pan, mouse wheel / trackpad pinch / two-finger pinch to
## zoom. On touch screens a tap while the board is shown very small zooms in around that spot first,
## so a fingertip never has to hit a 12-pixel cell.

signal cell_pressed(i: int)
signal zoom_changed(cell: int)

const ZOOM := [12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52]
const PAD := 5
const TAP_SLOP := 6.0
const MIN_TOUCH_CELL := 20       # touch: smaller cells zoom in on the first tap
const TOUCH_ZOOM_CELL := 28      # ...to this size
const TILE_FRAME := {"hover": 4, "selected": 5, "invalid": 6, "frozen": 7, "win": 8}
const OB_FRAME := {1: 0, 2: 1, 3: 2, 4: 3, 5: 5, 6: 6}   # Obstacles.Kind -> obstacles sheet frame
const OB_HOLE_B := 4
const OB_BUBBLES := 7
const SHIELD := Color(0.70, 0.90, 1.0)
const ZONE_FILL := Color(0.86, 0.25, 0.20, 0.26)

var n: int = 7
var zi: int = 0
var cell: int = 32
var gap: int = 2
var origin: Vector2 = Vector2.ZERO      # top-left of the board inside this control
var view: Dictionary = {}
var hoverable: Dictionary = {}
var targets: Dictionary = {}
var win: Dictionary = {}
var last_move: int = -1
var cursor: int = -1
var show_cursor: bool = false
var touch_zoom: bool = false

var _hover: int = -1
var _flash: int = -1
var _pressing: bool = false
var _dragging: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _pinching: bool = false
var _pinch_d0: float = 0.0
var _mag: float = 1.0
var _t: float = 0.0
var _pop: Dictionary = {}       # cell -> seconds left of the "placed" pop
var _gone: Dictionary = {}      # cell -> [seat, seconds left] fading token
var _stamps: Dictionary = {}    # cell -> [obstacle frame, seconds left] (a trap biting, ...)
var _fitted: bool = false


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_process(true)


## n: board side. size must already be set (the visible window onto the board).
func setup(n_: int, v: Dictionary, camera: Dictionary = {}) -> void:
	n = n_
	view = v
	if camera.has("zi"):
		_set_zoom(int(camera["zi"]))
		origin = Vector2(camera.get("origin", Vector2.ZERO))
		_clamp()
		_fitted = true
	else:
		fit()
	queue_redraw()


func camera() -> Dictionary:
	return {"zi": zi, "origin": origin}


func set_view(v: Dictionary) -> void:
	view = v
	queue_redraw()


# ------------------------------------------------------------------ geometry
static func gap_for(c: int) -> int:
	return 1 if c < 24 else 2


static func board_px_for(n_: int, c: int) -> int:
	return 2 * PAD + n_ * c + (n_ - 1) * gap_for(c)


func board_px() -> int:
	return board_px_for(n, cell)


## Biggest zoom step at which the whole board fits in `area` (smallest step if none does).
static func fit_index(n_: int, area: Vector2) -> int:
	var best := 0
	for k in ZOOM.size():
		if board_px_for(n_, ZOOM[k]) <= mini(int(area.x), int(area.y)):
			best = k
	return best


func fit() -> void:
	_set_zoom(fit_index(n, size))
	origin = Vector2.ZERO
	_clamp()
	_fitted = true
	queue_redraw()


func fits_whole() -> bool:
	return board_px() <= size.x and board_px() <= size.y


func _set_zoom(k: int) -> void:
	zi = clampi(k, 0, ZOOM.size() - 1)
	cell = ZOOM[zi]
	gap = gap_for(cell)


func zoom_step(delta: int, focus: Vector2 = Vector2(-1, -1)) -> void:
	zoom_to(zi + delta, focus)


func zoom_to(k: int, focus: Vector2 = Vector2(-1, -1)) -> void:
	k = clampi(k, 0, ZOOM.size() - 1)
	if k == zi:
		return
	if focus.x < 0:
		focus = size / 2.0
	var old := float(board_px())
	var frac := (focus - origin) / old
	_set_zoom(k)
	origin = focus - frac * float(board_px())
	_clamp()
	queue_redraw()
	zoom_changed.emit(cell)


func pan(delta: Vector2) -> void:
	origin += delta
	_clamp()
	queue_redraw()


func _clamp() -> void:
	var bp := float(board_px())
	for axis in 2:
		var room := size[axis]
		if bp <= room:
			origin[axis] = roundf((room - bp) / 2.0)
		else:
			origin[axis] = roundf(clampf(origin[axis], room - bp, 0.0))


func cell_rect(i: int) -> Rect2:
	var step := cell + gap
	return Rect2(origin + Vector2(PAD + (i % n) * step, PAD + (i / n) * step), Vector2(cell, cell))


func center_of(i: int) -> Vector2:
	return cell_rect(i).get_center()


func cell_at(pos: Vector2) -> int:
	var p := pos - origin - Vector2(PAD, PAD)
	if p.x < 0 or p.y < 0:
		return -1
	var step := cell + gap
	var cx := int(p.x) / step
	var cy := int(p.y) / step
	if cx >= n or cy >= n or int(p.x) % step >= cell or int(p.y) % step >= cell:
		return -1
	return cy * n + cx


func is_visible_cell(i: int, margin: float = 0.0) -> bool:
	return Rect2(Vector2(margin, margin), size - Vector2(2 * margin, 2 * margin)).encloses(cell_rect(i))


## Pan (never zoom) so cell i is on screen. Used after every move so the action stays in view.
func follow(i: int) -> void:
	if i < 0 or i >= n * n or is_visible_cell(i, 2.0):
		return
	origin += size / 2.0 - center_of(i)
	_clamp()
	queue_redraw()


# ------------------------------------------------------------------ highlights
func set_hoverable(cells: Array) -> void:
	hoverable.clear()
	for c in cells:
		hoverable[int(c)] = true
	queue_redraw()


func set_targets(cells: Array) -> void:
	targets.clear()
	for c in cells:
		targets[int(c)] = true
	queue_redraw()


func set_win(cells: Array) -> void:
	for c in cells:
		win[int(c)] = true
	queue_redraw()


func flash_invalid(i: int) -> void:
	if i < 0 or i >= n * n:
		return
	_flash = i
	queue_redraw()
	await get_tree().create_timer(0.3).timeout
	if _flash == i:
		_flash = -1
		queue_redraw()


func pop(i: int) -> void:
	if not Settings.reduced_motion:
		_pop[i] = 0.18
	last_move = i


func vanish(i: int, seat: int) -> void:
	if seat > 0:
		_gone[i] = [seat, 0.35]


func stamp(i: int, kind: int, seconds: float = 0.8) -> void:
	if OB_FRAME.has(kind):
		_stamps[i] = [OB_FRAME[kind], seconds]


## One-shot sprite-sheet effect centred on a cell (clipped to the board window).
func fx_at(i: int, path: String, frames: int, fps: float, px: Vector2, scale_to_cell: bool = true) -> void:
	if i < 0 or i >= n * n:
		return
	var a := AnimSprite.new()
	a.play_sheet(path, frames, fps, false)
	var k := 1.0
	if scale_to_cell and cell < 32:
		k = 0.5   # exact half: still whole pixels on small cells
	a.scale = Vector2(k, k)
	a.position = (center_of(i) - px * k / 2.0).round()
	add_child(a)
	a.finished.connect(a.queue_free)


# ------------------------------------------------------------------ drawing
func _process(delta: float) -> void:
	_t += delta
	var dirty := false
	for k in _pop.keys():
		_pop[k] -= delta
		if _pop[k] <= 0.0:
			_pop.erase(k)
		dirty = true
	for k in _stamps.keys():
		_stamps[k][1] -= delta
		if _stamps[k][1] <= 0.0:
			_stamps.erase(k)
		dirty = true
	for k in _gone.keys():
		_gone[k][1] -= delta
		if _gone[k][1] <= 0.0:
			_gone.erase(k)
		dirty = true
	if show_cursor or _has_holes():
		dirty = true
	if dirty:
		queue_redraw()


func _has_holes() -> bool:
	if view.is_empty() or not view.has("cell_kind"):
		return false
	return Obstacles.Kind.BLACK_HOLE in view["cell_kind"]


func _draw() -> void:
	if view.is_empty():
		return
	var bp := float(board_px())
	draw_rect(Rect2(origin - Vector2(1, 1), Vector2(bp + 2, bp + 2)), Color("2b1a14"))
	draw_rect(Rect2(origin, Vector2(bp, bp)), Color("4a2c1d"))
	draw_rect(Rect2(origin + Vector2(2, 2), Vector2(bp - 4, bp - 4)), Color("3a2217"))
	var tiles := UIKit.tex("res://assets/board/tiles_%d.png" % cell)
	var tokens := UIKit.tex("res://assets/board/tokens_%d.png" % cell)
	var obs := UIKit.tex("res://assets/board/obstacles_%d.png" % cell)
	var step := cell + gap
	var x0 := maxi(0, int((-origin.x - PAD) / step))
	var y0 := maxi(0, int((-origin.y - PAD) / step))
	var x1 := mini(n - 1, int((size.x - origin.x - PAD) / step))
	var y1 := mini(n - 1, int((size.y - origin.y - PAD) / step))
	var owner: Array = view["owner"]
	var shield: Array = view["shield"]
	var frozen: Array = view["frozen_by"]
	var kinds: Array = view.get("cell_kind", [])
	var timers: Array = view.get("cell_timer", [])
	var zone: Array = view.get("zone", [])
	var out: Array = view.get("out", [])
	var hole_frame := OB_HOLE_B if int(_t * 3.0) % 2 == 1 else 3
	var font := UIKit.font("light")
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var i := y * n + x
			var r := cell_rect(i)
			var f := (x * 3 + y * 5) % 4
			if int(frozen[i]) != 0:
				f = TILE_FRAME["frozen"]
			if win.has(i):
				f = TILE_FRAME["win"]
			elif i == _flash:
				f = TILE_FRAME["invalid"]
			elif targets.has(i):
				f = TILE_FRAME["selected"]
			elif hoverable.has(i) and (i == _hover or (show_cursor and i == cursor)):
				f = TILE_FRAME["hover"]
			draw_texture_rect_region(tiles, r, Rect2(f * cell, 0, cell, cell))
			var kind: int = int(kinds[i]) if i < kinds.size() else 0
			if kind != 0 and OB_FRAME.has(kind) and kind != Obstacles.Kind.TRAP:
				var of: int = hole_frame if kind == Obstacles.Kind.BLACK_HOLE else OB_FRAME[kind]
				draw_texture_rect_region(obs, r, Rect2(of * cell, 0, cell, cell))
			if i < zone.size() and int(zone[i]) > 0:
				draw_rect(r, ZONE_FILL)
				draw_texture_rect_region(obs, r, Rect2(OB_FRAME[Obstacles.Kind.ZONE] * cell, 0, cell, cell))
			var o := int(owner[i])
			if o > 0:
				var tr := r
				if _pop.has(i):
					var k := 1.0 - float(_pop[i]) / 0.18
					var s := roundf(cell * (0.6 + 0.4 * k))
					tr = Rect2((r.get_center() - Vector2(s, s) / 2.0).round(), Vector2(s, s))
				var mod := Color(0.5, 0.5, 0.5) if o in out else Color.WHITE
				draw_texture_rect_region(tokens, tr, Rect2((o - 1) * cell, 0, cell, cell), mod)
				if kind == Obstacles.Kind.POISON:
					draw_texture_rect_region(obs, r, Rect2(OB_BUBBLES * cell, 0, cell, cell))
				if int(shield[i]) == 1:
					draw_rect(r.grow(-1), SHIELD, false, 1.0)
					if cell >= 24:
						draw_rect(r.grow(-3), Color(SHIELD, 0.5), false, 1.0)
			if _gone.has(i):
				var g: Array = _gone[i]
				draw_texture_rect_region(tokens, r, Rect2((int(g[0]) - 1) * cell, 0, cell, cell),
						Color(1, 0.6, 0.5, clampf(float(g[1]) / 0.35, 0.0, 1.0)))
			if _stamps.has(i):
				draw_texture_rect_region(obs, r, Rect2(int(_stamps[i][0]) * cell, 0, cell, cell))
			if i == last_move and o > 0:
				_corners(r, UIKit.GOLD, maxi(2, cell / 6))
			if cell >= 20:
				var tm := 0
				if Obstacles.is_temporary(kind) and i < timers.size():
					tm = int(timers[i])
				elif i < zone.size() and int(zone[i]) > 0 and o == 0:
					tm = int(zone[i])
				if tm > 0:
					draw_string(font, r.position + Vector2(cell - 7, cell - 2), str(tm), HORIZONTAL_ALIGNMENT_LEFT, -1,
							UIKit.FONT_SIZES["light"], Color.WHITE)
	if show_cursor and cursor >= 0 and cursor < n * n and int(_t * 3.0) % 2 == 0:
		_corners(cell_rect(cursor), UIKit.GOLD, maxi(3, cell / 5))


func _corners(r: Rect2, c: Color, s: int) -> void:
	var p := r.position
	var w := r.size.x
	for corner in [Vector2(0, 0), Vector2(w - s, 0), Vector2(0, w - s), Vector2(w - s, w - s)]:
		var q: Vector2 = p + corner
		var left: bool = corner.x == 0
		var top: bool = corner.y == 0
		draw_rect(Rect2(q.x, q.y + (0 if top else s - 1), s, 1), c)
		draw_rect(Rect2(q.x + (0 if left else s - 1), q.y, 1, s), c)


# ------------------------------------------------------------------ input
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() >= 2:
			_pinching = true
			_pressing = false
			_pinch_d0 = _touch_dist()
		elif _touches.is_empty():
			_pinching = false
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _pinching and _touches.size() >= 2:
			var d := _touch_dist()
			if d > _pinch_d0 * 1.3:
				zoom_step(1, _touch_mid())
				_pinch_d0 = d
			elif d < _pinch_d0 / 1.3:
				zoom_step(-1, _touch_mid())
				_pinch_d0 = d
		return
	if event is InputEventMagnifyGesture:
		_mag *= event.factor
		if _mag > 1.25:
			zoom_step(1, event.position)
			_mag = 1.0
		elif _mag < 0.8:
			zoom_step(-1, event.position)
			_mag = 1.0
		accept_event()
		return
	if event is InputEventPanGesture:
		pan(-event.delta * 6.0)
		accept_event()
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_step(1, event.position)
			accept_event()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_step(-1, event.position)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_dragging = false
				_press_pos = event.position
			else:
				if _pressing and not _dragging and not _pinching:
					_tap(event.position)
				_pressing = false
				_dragging = false
			accept_event()
		return
	if event is InputEventMouseMotion:
		if _pressing and not _pinching:
			if not _dragging and event.position.distance_to(_press_pos) > TAP_SLOP and not fits_whole():
				_dragging = true
			if _dragging:
				pan(event.relative)
		var i := cell_at(event.position)
		if i != _hover:
			_hover = i
			if i >= 0:
				cursor = i
			queue_redraw()


func _touch_dist() -> float:
	var ps: Array = _touches.values()
	return maxf(1.0, (ps[0] as Vector2).distance_to(ps[1]))


func _touch_mid() -> Vector2:
	var ps: Array = _touches.values()
	return ((ps[0] as Vector2) + (ps[1] as Vector2)) / 2.0


func _tap(pos: Vector2) -> void:
	var i := cell_at(pos)
	if i < 0:
		return
	if touch_zoom and cell < MIN_TOUCH_CELL:
		var k := ZOOM.find(TOUCH_ZOOM_CELL)
		zoom_to(k, pos)
		follow(i)
		return
	cursor = i
	cell_pressed.emit(i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover >= 0:
		_hover = -1
		queue_redraw()
	elif what == NOTIFICATION_RESIZED and _fitted:
		_clamp()


func move_cursor(dx: int, dy: int) -> void:
	if cursor < 0:
		cursor = (n / 2) * n + n / 2
	else:
		cursor = clampi(cursor / n + dy, 0, n - 1) * n + clampi(cursor % n + dx, 0, n - 1)
	show_cursor = true
	follow(cursor)
	queue_redraw()
