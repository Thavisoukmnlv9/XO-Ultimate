class_name PartyHud
extends Control
## HUD for party matches with 2-8 seats: compact seat chips (symbol, name, health, energy, turn
## marker, knocked-out state), the turn sign, the inventory of whoever is playing on this device,
## zoom buttons for the board, and toasts.
## Landscape: chips in a column on the left, turn / items / zoom on the right.
## Portrait: turn bar on top, chips in a two-row strip under it, items and zoom along the bottom.

signal item_pressed(slot: int)
signal pause_pressed
signal zoom_pressed(step: int)   # +1 in, -1 out, 0 fit

const SIDE_W := 102
const TOP_H := 48
const BOTTOM_H := 52
const CHIP_GAP := 3

var portrait: bool = false
var cfg: GameConfig
var seats: Array = []          # [{name, cpu, level, avatar}] for seats 1..N
var vp: Vector2i = Vector2i(640, 360)
var board_area: Rect2i = Rect2i()

var _chips: Dictionary = {}
var _slots: Array = []
var _turn_avatar: CharacterSprite
var _want_av: int = 0
var _turn_symbol: Sprite2D
var _turn_name: Label
var _turn_status: Label
var _info: Label
var _toast: Control
var _toast_label: Label
var _toast_tween: Tween


## Where the board goes for this viewport (pure: used by the screen and by tests).
static func area_for(v: Vector2i, players: int) -> Rect2i:
	if v.y > v.x:
		var strip := _strip_h(players)
		var top := 4 + TOP_H + 4 + strip + 4
		return Rect2i(4, top, v.x - 8, v.y - top - BOTTOM_H - 6)
	return Rect2i(SIDE_W + 2, 6, v.x - 2 * SIDE_W - 4, v.y - 12)


static func _strip_h(players: int) -> int:
	var rows := ceili(players / 4.0)
	return rows * 22 + (rows - 1) * CHIP_GAP


func build(v: Vector2i, config: GameConfig, seat_info: Array) -> void:
	for c in get_children():
		c.free()
	_chips.clear()
	_slots.clear()
	vp = v
	cfg = config
	seats = seat_info
	portrait = v.y > v.x
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_area = area_for(v, cfg.players)
	if portrait:
		_build_portrait()
	else:
		_build_landscape()
	_build_toast()


func _panel(kind: String, pos: Vector2, sz: Vector2, parent: Control = null) -> NinePatchRect:
	var p := UIKit.panel(kind, sz)
	p.position = UIKit.snap(pos)
	(parent if parent else self).add_child(p)
	return p


func _seat_name(p: int) -> String:
	return str(seats[p - 1].get("name", "P%d" % p)).to_upper()


# ------------------------------------------------------------------ builders
func _build_landscape() -> void:
	var w := SIDE_W - 8
	var n := cfg.players
	var tall := cfg.hp_enabled or cfg.energy_enabled
	var ch := 30 if tall else 20
	var avail := vp.y - 12 - 24
	if n * ch + (n - 1) * CHIP_GAP > avail:
		ch = 20
		tall = false
	var y := 6
	for p in range(1, n + 1):
		_make_chip(p, Vector2(4, y), Vector2(w, ch), tall)
		y += ch + CHIP_GAP
	_info = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER)
	var ip := _panel("wood", Vector2(4, y + 2), Vector2(w, 20))
	_info.size = Vector2(w, 20)
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ip.add_child(_info)
	# right column
	var rx := vp.x - SIDE_W + 4
	var tp := _panel("wood", Vector2(rx, 6), Vector2(w, 58))
	_make_turn(tp, w, false)
	var inv := _panel("wood", Vector2(rx, 68), Vector2(w, 118))
	var il := UIKit.label("ITEMS", "light", HORIZONTAL_ALIGNMENT_CENTER)
	il.size = Vector2(w, 10)
	il.position = Vector2(0, 5)
	inv.add_child(il)
	for k in 4:
		_make_slot(inv, k, Vector2(2 + (k % 2) * 46, 18 + (k / 2) * 49))
	var zy := 190
	_zoom_row(Vector2(rx, zy), w, 22)
	var pause := PixelButton.new("PAUSE", w, 22)
	pause.allow_focus = false
	pause.focus_mode = Control.FOCUS_NONE
	pause.position = Vector2(rx, vp.y - 28)
	pause.pressed.connect(func(): pause_pressed.emit())
	add_child(pause)


func _build_portrait() -> void:
	var pause := PixelButton.new("", 44, 44, "light", "pause")
	pause.allow_focus = false
	pause.focus_mode = Control.FOCUS_NONE
	pause.position = Vector2(4, 4)
	pause.pressed.connect(func(): pause_pressed.emit())
	add_child(pause)
	var tw := vp.x - 52 - 4
	var tp := _panel("wood", Vector2(52, 4), Vector2(tw, 44))
	_make_turn(tp, tw, true)
	_info = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_RIGHT)
	_info.size = Vector2(90, 10)
	_info.position = Vector2(tw - 96, 6)
	tp.add_child(_info)
	var n := cfg.players
	var per_row := mini(4, n)
	var cw := (vp.x - 8 - (per_row - 1) * CHIP_GAP) / per_row
	for p in range(1, n + 1):
		var k := p - 1
		var pos := Vector2(4 + (k % 4) * (cw + CHIP_GAP), 4 + TOP_H + 4 + (k / 4) * (22 + CHIP_GAP))
		_make_chip(p, pos, Vector2(cw, 22), false)
	var by := vp.y - BOTTOM_H + 2
	var zw := 3 * 34 + 2 * 3
	var total := 4 * 44 + 3 * 4 + 8 + zw
	var sx := maxi(4, (vp.x - total) / 2)
	var inv := UIKit.holder(Vector2(4 * 44 + 12, 44))
	inv.position = Vector2(sx, by)
	add_child(inv)
	for k in 4:
		_make_slot(inv, k, Vector2(k * 48, 0))
	_zoom_row(Vector2(sx + 4 * 44 + 12 + 8, by), zw, 44)


func _zoom_row(pos: Vector2, w: int, h: int) -> void:
	var bw := (w - 6) / 3
	var labels := ["-", "FIT", "+"]
	var steps := [-1, 0, 1]
	for k in 3:
		var b := PixelButton.new(labels[k], bw, h)
		b.allow_focus = false
		b.focus_mode = Control.FOCUS_NONE
		b.position = pos + Vector2(k * (bw + 3), 0)
		var s: int = steps[k]
		b.pressed.connect(func(): zoom_pressed.emit(s))
		add_child(b)


func _make_turn(parent: Control, w: int, compact: bool) -> void:
	# the character of whoever is playing: 40x44 frames, feet at the old portrait's feet
	_turn_avatar = CharacterSprite.new(0)
	_turn_avatar.position = Vector2(0, -4)
	_turn_avatar.finished.connect(_sync_portrait)
	parent.add_child(_turn_avatar)
	if compact:
		_turn_avatar.visible = false
	_turn_symbol = SeatStyle.symbol(1, Vector2(6 if compact else 26, 8 if compact else 28))
	parent.add_child(_turn_symbol)
	var tx := 22 if compact else 40
	_turn_name = UIKit.label("", "light")
	_turn_name.position = Vector2(tx, 8 if compact else 9)
	parent.add_child(_turn_name)
	_turn_status = UIKit.tint(UIKit.label("", "light", HORIZONTAL_ALIGNMENT_LEFT), UIKit.GOLD)
	_turn_status.position = Vector2(6 if compact else 6, 24 if compact else 42)
	_turn_status.size = Vector2(w - 12, 10)
	parent.add_child(_turn_status)


func _make_chip(p: int, pos: Vector2, sz: Vector2, tall: bool) -> void:
	var holder := UIKit.holder(sz)
	holder.position = UIKit.snap(pos)
	add_child(holder)
	var bg := UIKit.panel("paper", sz)
	holder.add_child(bg)
	var sym := SeatStyle.symbol(p, Vector2(4, (22 - 12) / 2 if not tall else 4))
	holder.add_child(sym)
	var max_chars := maxi(3, int((sz.x - 22 - 18) / 6))
	var nm := UIKit.label(UIKit.short_name(_seat_name(p), max_chars), "dark")
	nm.position = Vector2(19, 7 if not tall else 6)
	holder.add_child(nm)
	var tag := UIKit.label("", "dark", HORIZONTAL_ALIGNMENT_RIGHT)
	tag.size = Vector2(28, 10)
	tag.position = Vector2(sz.x - 32, 7 if not tall else 6)
	holder.add_child(tag)
	var stats := UIKit.label("", "dark")
	stats.position = Vector2(19, 18)
	stats.visible = tall
	holder.add_child(stats)
	var mark := ColorRect.new()
	mark.color = SeatStyle.color(p)
	mark.size = Vector2(sz.x, 2)
	mark.position = Vector2(0, sz.y - 2)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(mark)
	var frame: Array = []
	for r in [Rect2(0, 0, sz.x, 2), Rect2(0, sz.y - 2, sz.x, 2), Rect2(0, 0, 2, sz.y), Rect2(sz.x - 2, 0, 2, sz.y)]:
		var e := ColorRect.new()
		e.color = Color("e8b23f")
		e.position = r.position
		e.size = r.size
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		e.visible = false
		holder.add_child(e)
		frame.append(e)
	_chips[p] = {"holder": holder, "bg": bg, "tag": tag, "stats": stats, "mark": mark, "tall": tall, "frame": frame}


func _make_slot(parent: Control, k: int, pos: Vector2) -> void:
	var b := PixelButton.new("", 44, 44)
	b.allow_focus = false
	b.position = pos
	b.disabled = true
	b.pressed.connect(func(): item_pressed.emit(k))
	parent.add_child(b)
	var icon := AnimSprite.new()
	icon.position = Vector2(6, 3)
	icon.visible = false
	b.add_child(icon)
	var key := UIKit.label(str(k + 1), "light")
	key.position = Vector2(4, 33)
	b.add_child(key)
	var cost := UIKit.tint(UIKit.label("", "light"), UIKit.GOLD)
	cost.position = Vector2(16, 33)
	b.add_child(cost)
	_slots.append({"btn": b, "icon": icon, "cost": cost, "item": 0})


func _build_toast() -> void:
	_toast = UIKit.panel("wood", Vector2(200, 26))
	_toast.visible = false
	_toast.z_index = 20
	add_child(_toast)
	_toast_label = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER)
	_toast_label.size = Vector2(200, 26)
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_label)


# ------------------------------------------------------------------ updating
## show_items: the current seat plays on this device (its inventory may be shown and used).
func refresh(view: Dictionary, status: String, show_items: bool, can_use_items: bool) -> void:
	var cur: int = view["current"]
	var out: Array = view.get("out", [])
	var info: Dictionary = seats[cur - 1] if cur >= 1 and cur <= seats.size() else {}
	_want_av = clampi(int(info.get("avatar", cur - 1)), 0, CharacterRegistry.COUNT - 1)
	_sync_portrait()
	_turn_symbol.frame = cur - 1
	_turn_name.text = UIKit.short_name(_seat_name(cur), 9) if cur >= 1 else ""
	_turn_status.text = status
	_info.text = ("%dX%d W%d R%d" % [cfg.board_size, cfg.board_size, cfg.win_length, int(view.get("round", 1))]) \
			if not portrait else ("WIN %d - R%d" % [cfg.win_length, int(view.get("round", 1))])
	var nxt := _next_seat(view)
	for p in _chips:
		var c: Dictionary = _chips[p]
		var is_out: bool = p in out
		for e in c["frame"]:
			e.visible = p == cur
		var tag := ""
		if is_out:
			tag = "OUT"
		elif p == cur:
			tag = "<<"
		elif p == nxt:
			tag = "NEXT" if c["holder"].size.x >= 90 else ">"
		elif bool(seats[p - 1].get("cpu", false)):
			tag = "CPU"
		c["tag"].text = tag
		var parts: Array = []
		if cfg.hp_enabled:
			parts.append("HP%d" % int(view["hp"][p]))
		if cfg.energy_enabled:
			parts.append("EN%d" % int(view["energy"][p]))
		c["stats"].text = " ".join(parts)
		if not c["tall"] and parts.size() > 0 and not is_out and p != cur and p != nxt:
			c["tag"].text = "HP%d" % int(view["hp"][p]) if cfg.hp_enabled else "EN%d" % int(view["energy"][p])
		c["holder"].modulate = Color(1, 1, 1, 0.45) if is_out else Color.WHITE
	_refresh_slots(view, cur, show_items, can_use_items)


func _next_seat(view: Dictionary) -> int:
	if int(view.get("extra_moves", 0)) > 0:
		return int(view["current"])
	var n: int = view["players"]
	var out: Array = view.get("out", [])
	var p: int = view["current"]
	for k in n:
		p = p % n + 1
		if p not in out:
			return p
	return 0


func _refresh_slots(view: Dictionary, cur: int, show_items: bool, can_use: bool) -> void:
	var inv: Array = view["inventories"][cur] if show_items else []
	var energy: int = int(view["energy"][cur])
	var cds: Dictionary = view.get("cooldowns", {}).get(cur, {})
	for k in _slots.size():
		var s: Dictionary = _slots[k]
		var b: PixelButton = s["btn"]
		if k < inv.size():
			var item: int = inv[k]
			var icon: AnimSprite = s["icon"]
			if s["item"] != item or not icon.visible:
				icon.play_sheet(UIKit.item_idle_path(item), 4, 3.0, true, randf() * 0.9)
			s["item"] = item
			icon.visible = true
			var cost := ItemTypes.cost_of(item)
			var cd := int(cds.get(item, cds.get(str(item), 0)))
			var affordable: bool = ((not view["energy_enabled"]) or energy >= cost) and cd <= 0
			var txt := ""
			if cd > 0:
				txt = "CD%d" % cd
			elif view["energy_enabled"]:
				txt = "EN%d" % cost
			s["cost"].text = txt
			UIKit.tint(s["cost"], UIKit.GOLD if affordable else UIKit.BAD)
			b.disabled = not (can_use and not view["item_used"])
			icon.modulate = Color.WHITE if affordable else Color(1, 1, 1, 0.5)
		else:
			s["icon"].visible = false
			s["cost"].text = ""
			s["item"] = 0
			b.disabled = true


func set_slot_selected(slot: int) -> void:
	for k in _slots.size():
		_slots[k]["btn"].selected = (k == slot)


## The portrait follows whoever is playing, but never cuts an animation short.
func _sync_portrait(_anim: String = "") -> void:
	if _turn_avatar != null and _turn_avatar.anim == "idle" and _turn_avatar.character != _want_av:
		_turn_avatar.set_character(_want_av)


## Let a seat's character react ("place", "attack", "damage", "defeat", "victory", or an emote
## such as "emote:love"). It takes over the portrait until the animation ends.
func react(seat: int, what: String) -> void:
	if _turn_avatar == null or not _turn_avatar.is_visible_in_tree() or seat < 1 or seat > seats.size():
		return
	var av := clampi(int(seats[seat - 1].get("avatar", seat - 1)), 0, CharacterRegistry.COUNT - 1)
	if _turn_avatar.character != av:
		_turn_avatar.set_character(av)
	if what.begins_with("emote:"):
		_turn_avatar.emote(what.substr(6))
	else:
		_turn_avatar.play(what, what == "victory")


func turn_icon_center() -> Vector2:
	return _turn_symbol.global_position + Vector2(6, 6)


func chip_center(p: int) -> Vector2:
	if not _chips.has(p):
		return Vector2(vp) / 2.0
	var h: Control = _chips[p]["holder"]
	return h.global_position + h.size / 2.0


func toast(text: String, bad: bool = false) -> void:
	var w := mini(vp.x - 16, maxi(120, UIKit.text_width(text) + 24))
	_toast.size = Vector2(w, 26)
	_toast_label.size = Vector2(w, 26)
	_toast_label.text = text
	UIKit.tint(_toast_label, UIKit.BAD if bad else Color.WHITE)
	var y := board_area.position.y + board_area.size.y - 30 if not portrait else board_area.position.y + 4
	_toast.position = UIKit.snap(Vector2((vp.x - w) / 2.0, y))
	_toast.visible = true
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8 if not bad else 1.4)
	_toast_tween.tween_callback(func(): _toast.visible = false)
