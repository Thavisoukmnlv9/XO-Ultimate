class_name GameHud
extends Control
## Turn sign, player cards (health / energy), inventory slots, log and pause button.
## Landscape: a column on each side of the board. Portrait: a bar on top and a panel below.

signal item_pressed(slot: int)
signal pause_pressed

var portrait: bool = false
var cfg: GameConfig
var names: Dictionary = {}
var is_cpu: Dictionary = {}
var vp: Vector2i = Vector2i(640, 360)

var _turn_icon: AnimSprite
var _turn_name: Label
var _turn_status: Label
var _cards: Dictionary = {}
var _slots: Array = []
var _log: Label
var _log_lines: Array = []
var _toast: Control
var _toast_label: Label
var _toast_tween: Tween
var _pause_btn: PixelButton
var _turn_player: int = 0


func build(v: Vector2i, config: GameConfig, player_names: Dictionary, cpus: Dictionary) -> void:
	for c in get_children():
		c.free()
	_slots.clear()
	_cards.clear()
	vp = v
	cfg = config
	names = player_names
	is_cpu = cpus
	portrait = v.y > v.x
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_player = 0
	if portrait:
		_build_portrait()
	else:
		_build_landscape()
	_build_toast()


# ------------------------------------------------------------------ builders
func _panel(kind: String, pos: Vector2, sz: Vector2) -> NinePatchRect:
	var p := UIKit.panel(kind, sz)
	p.position = UIKit.snap(pos)
	add_child(p)
	return p


func _build_landscape() -> void:
	var w := 96
	var lx := 4
	var tp := _panel("wood", Vector2(lx, 6), Vector2(w, 58))
	_make_turn(tp, 4, 6, w)
	var y := 70
	for p in [1, 2]:
		var card := _panel("paper", Vector2(lx, y), Vector2(w, _card_h()))
		_make_card(card, p, w, false)
		y += int(card.size.y) + 5
	var chip := _panel("wood", Vector2(lx, y), Vector2(w, 22))
	var cl := UIKit.label("%dX%d - WIN %d" % [cfg.board_size, cfg.board_size, cfg.win_length], "light", HORIZONTAL_ALIGNMENT_CENTER)
	cl.size = Vector2(w, 22)
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.add_child(cl)
	# right column
	var rx := vp.x - w - 4
	var inv := _panel("wood", Vector2(rx, 6), Vector2(w, 118))
	var il := UIKit.label("ITEMS", "light", HORIZONTAL_ALIGNMENT_CENTER)
	il.size = Vector2(w, 10)
	il.position = Vector2(0, 5)
	inv.add_child(il)
	for k in 4:
		_make_slot(inv, k, Vector2(2 + (k % 2) * 46, 18 + (k / 2) * 49))
	var lp := _panel("paper", Vector2(rx, 130), Vector2(w, maxi(60, vp.y - 130 - 34)))
	var lt := UIKit.label("LOG", "dark")
	lt.position = Vector2(6, 4)
	lp.add_child(lt)
	_log = UIKit.label("", "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 12)
	_log.position = Vector2(6, 16)
	lp.add_child(_log)
	_pause_btn = PixelButton.new("PAUSE", w, 22)
	_pause_btn.allow_focus = false
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.position = Vector2(rx, vp.y - 28)
	_pause_btn.pressed.connect(func(): pause_pressed.emit())
	add_child(_pause_btn)


func _build_portrait() -> void:
	_pause_btn = PixelButton.new("", 44, 44, "light", "pause")
	_pause_btn.allow_focus = false
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.position = Vector2(4, 4)
	_pause_btn.pressed.connect(func(): pause_pressed.emit())
	add_child(_pause_btn)
	var tw := vp.x - 54 - 4
	var tp := _panel("wood", Vector2(52, 4), Vector2(tw, 44))
	_make_turn(tp, 6, 6, tw)
	var chip := UIKit.label("%dX%d WIN %d" % [cfg.board_size, cfg.board_size, cfg.win_length], "light", HORIZONTAL_ALIGNMENT_RIGHT)
	chip.size = Vector2(70, 10)
	chip.position = Vector2(tw - 76, 8)
	tp.add_child(chip)
	var top := vp.y - LayoutCalc.BOTTOM_H
	var cw := (vp.x - 18) / 2
	for p in [1, 2]:
		var rows := (1 if cfg.hp_enabled else 0) + (1 if cfg.energy_enabled else 0)
		var card := _panel("paper", Vector2(6 + (p - 1) * (cw + 6), top + 2), Vector2(cw, 30 + rows * 18 + 4 if rows > 0 else 42))
		_make_card(card, p, cw, true)
	var sx := (vp.x - (4 * 44 + 3 * 8)) / 2
	var inv := UIKit.holder(Vector2(vp.x, 48))
	inv.position = Vector2(0, top + LayoutCalc.BOTTOM_H - 52)
	add_child(inv)
	for k in 4:
		_make_slot(inv, k, Vector2(sx + k * 52, 0))


func _card_h() -> int:
	var h := 40
	if cfg.hp_enabled:
		h += 18
	if cfg.energy_enabled:
		h += 18
	return h + 4


func _make_turn(parent: Control, x: int, y: int, w: int) -> void:
	_turn_icon = AnimSprite.new()
	_turn_icon.position = Vector2(x, y)
	parent.add_child(_turn_icon)
	_turn_name = UIKit.label("", "light")
	_turn_name.position = Vector2(x + 36, y + 3)
	parent.add_child(_turn_name)
	_turn_status = UIKit.tint(UIKit.label("", "light"), UIKit.GOLD)
	_turn_status.position = Vector2(x + 36, y + 16) if not portrait else Vector2(x + 36, y + 17)
	parent.add_child(_turn_status)


func _make_card(card: Control, p: int, w: int, compact: bool) -> void:
	var d := {}
	var who := "daruma" if p == 1 else "mochi"
	var icon := AnimSprite.new().play_sheet("res://assets/chars/%s_idle.png" % who, 4, 2.5 + p * 0.3, true, randf())
	icon.position = Vector2(3, 3)
	card.add_child(icon)
	d["icon"] = icon
	var nm := UIKit.label(UIKit.short_name(str(names[p]).to_upper(), 8), "dark")
	nm.position = Vector2(38, 7)
	card.add_child(nm)
	d["name"] = nm
	var role := UIKit.label("DARUMA" if p == 1 else "MOCHI", "dark")
	role.modulate = Color(1, 1, 1, 0.6)
	role.position = Vector2(38, 18)
	card.add_child(role)
	var ry := 40 if not compact else 32
	var hx := 4 if not compact else 38
	if compact:
		ry = 30
	d["hearts"] = []
	d["bolts"] = []
	if cfg.hp_enabled:
		for i in mini(cfg.max_hp, 5):
			var h := UIKit.icon("heart", Vector2(hx + i * 16, ry - (0 if not compact else 0)))
			card.add_child(h)
			d["hearts"].append(h)
		if cfg.max_hp > 5:
			var t := UIKit.label("", "dark")
			t.position = Vector2(hx + 82, ry + 4)
			card.add_child(t)
			d["hp_text"] = t
		ry += 18
	if cfg.energy_enabled:
		for i in GameConfig.MAX_ENERGY:
			var b := UIKit.icon("bolt", Vector2(hx + i * 16, ry))
			card.add_child(b)
			d["bolts"].append(b)
	_cards[p] = d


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
	cost.position = Vector2(20, 33)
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
func refresh(view: Dictionary, status: String, can_use_items: bool) -> void:
	var cur: int = view["current"]
	if cur != _turn_player:
		_turn_player = cur
		var who := "daruma" if cur == 1 else "mochi"
		_turn_icon.play_sheet("res://assets/chars/%s_idle.png" % who, 4, 4.0, true)
	_turn_name.text = UIKit.short_name(str(names[cur]).to_upper(), 8)
	_turn_status.text = status
	for p in [1, 2]:
		var d: Dictionary = _cards[p]
		var hp: int = view["hp"][p]
		for i in d["hearts"].size():
			d["hearts"][i].texture = UIKit.tex("res://assets/ui/icon_%s.png" % ("heart" if i < hp else "heart_empty"))
		if d.has("hp_text"):
			d["hp_text"].text = "%d/%d" % [hp, cfg.max_hp]
		var en: int = view["energy"][p]
		for i in d["bolts"].size():
			d["bolts"][i].modulate = Color.WHITE if i < en else Color(1, 1, 1, 0.28)
		d["icon"].modulate = Color.WHITE if p == cur else Color(1, 1, 1, 0.55)
	var inv: Array = view["inventories"][cur]
	var energy: int = view["energy"][cur]
	for k in _slots.size():
		var s: Dictionary = _slots[k]
		var b: PixelButton = s["btn"]
		if k < inv.size():
			var item: int = inv[k]
			s["item"] = item
			s["icon"].visible = true
			s["icon"].play_sheet(UIKit.item_idle_path(item), 4, 3.0, true, randf() * 0.9)
			var cost := ItemTypes.cost_of(item)
			var affordable: bool = (not view["energy_enabled"]) or energy >= cost
			s["cost"].text = ("EN%d" % cost) if view["energy_enabled"] else ""
			UIKit.tint(s["cost"], UIKit.GOLD if affordable else UIKit.BAD)
			b.disabled = not (can_use_items and not view["item_used"])
			s["icon"].modulate = Color.WHITE if affordable else Color(1, 1, 1, 0.5)
		else:
			s["icon"].visible = false
			s["cost"].text = ""
			s["item"] = 0
			b.disabled = true


func set_slot_selected(slot: int) -> void:
	for k in _slots.size():
		_slots[k]["btn"].selected = (k == slot)


func slot_center(slot: int) -> Vector2:
	var b: Control = _slots[slot]["btn"]
	return b.global_position + b.size / 2.0


func turn_icon_center() -> Vector2:
	return _turn_icon.global_position + Vector2(16, 16)


func add_log(text: String) -> void:
	_log_lines.append(text)
	while _log_lines.size() > 6:
		_log_lines.pop_front()
	if _log:
		_log.text = "\n".join(_log_lines.slice(maxi(0, _log_lines.size() - 5)))


func toast(text: String, bad: bool = false, pos: Vector2 = Vector2(-1, -1)) -> void:
	var w := mini(vp.x - 16, maxi(120, UIKit.text_width(text) + 24))
	_toast.size = Vector2(w, 26)
	_toast_label.size = Vector2(w, 26)
	_toast_label.text = text
	UIKit.tint(_toast_label, UIKit.BAD if bad else Color.WHITE)
	_toast.position = UIKit.snap(pos if pos.x >= 0 else Vector2((vp.x - w) / 2.0, vp.y - 24 if not portrait else 58))
	_toast.visible = true
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8 if not bad else 1.4)
	_toast_tween.tween_callback(func(): _toast.visible = false)
