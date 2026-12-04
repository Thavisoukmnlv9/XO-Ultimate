class_name CharacterPicker
extends Control
## Character select sheet. A grid of the whole roster, every character idling; tap one to see it
## perform and read about it, PICK to take it. Characters that other seats already use are greyed
## out and show that seat's symbol (unless the room allows copies, then `taken` is empty).
## It only reports a choice: the caller decides whether it is allowed.

signal picked(id: int)
signal closed

const COLS := 3
const CELL_H := 58

var _sel: int = 0
var _current: int = 0
var _taken: Dictionary = {}
var _sprites: Dictionary = {}      # id -> CharacterSprite
var _cells: Dictionary = {}        # id -> PixelButton
var _name: Label
var _title: Label
var _blurb: Label
var _pick: PixelButton
var _demo: int = 0
var _panel: Control


## taken: {character id: seat number} for characters somebody else is using.
func _init(v: Vector2i, current: int, taken: Dictionary = {}) -> void:
	_current = clampi(current, 0, CharacterRegistry.COUNT - 1)
	_sel = _current
	_taken = taken
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 85
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := mini(380, v.x - 12)
	var bh := UIKit.th(22)
	var rows := ceili(CharacterRegistry.COUNT / float(COLS))
	var grid_h := rows * (CELL_H + 2)
	var h := mini(v.y - 12, 30 + grid_h + 48 + bh + 14)
	_panel = UIKit.panel("paper", Vector2(w, h))
	_panel.position = UIKit.snap(Vector2((v.x - w) / 2.0, (v.y - h) / 2.0))
	add_child(_panel)
	var t := UIKit.label("CHOOSE A CHARACTER", "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	t.size = Vector2(w, 16)
	t.position = Vector2(0, 9)
	_panel.add_child(t)
	var gw := w - 20
	var cw := (gw - (COLS - 1) * 4) / COLS
	for id in CharacterRegistry.COUNT:
		var b := PixelButton.new("", cw, CELL_H)
		b.allow_focus = false
		b.position = Vector2(10 + (id % COLS) * (cw + 4), 28 + (id / COLS) * (CELL_H + 2))
		b.selected = id == _sel
		var s := CharacterSprite.new(id)
		s.position = Vector2((cw - 40) / 2.0, 1)
		b.add_child(s)
		var nm := UIKit.label(CharacterRegistry.name_of(id), "dark", HORIZONTAL_ALIGNMENT_CENTER)
		nm.size = Vector2(cw, 10)
		nm.position = Vector2(0, CELL_H - 13)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(nm)
		if _taken.has(id):
			s.modulate = Color(1, 1, 1, 0.4)
			nm.modulate = Color(1, 1, 1, 0.5)
			b.add_child(SeatStyle.symbol(int(_taken[id]), Vector2(cw - 16, 3)))
		var cid := id
		b.pressed.connect(func(): _select(cid))
		_panel.add_child(b)
		_cells[id] = b
		_sprites[id] = s
	var iy := 28 + grid_h + 4
	_name = UIKit.label("", "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	_name.size = Vector2(w, 12)
	_name.position = Vector2(0, iy)
	_panel.add_child(_name)
	_title = UIKit.label("", "dark", HORIZONTAL_ALIGNMENT_CENTER)
	_title.size = Vector2(w, 10)
	_title.position = Vector2(0, iy + 14)
	_title.modulate = Color(1, 1, 1, 0.75)
	_panel.add_child(_title)
	_blurb = UIKit.label("", "dark", HORIZONTAL_ALIGNMENT_CENTER, w - 20)
	_blurb.size = Vector2(w - 20, 10)
	_blurb.position = Vector2(10, iy + 26)
	_blurb.modulate = Color(1, 1, 1, 0.75)
	_panel.add_child(_blurb)
	var half := (w - 24 - 6) / 2
	_pick = PixelButton.new("PICK", half, bh)
	_pick.position = Vector2(12, h - bh - 8)
	_pick.pressed.connect(_on_pick)
	_panel.add_child(_pick)
	var back := PixelButton.new("BACK", half, bh)
	back.position = Vector2(12 + half + 6, h - bh - 8)
	back.pressed.connect(func(): closed.emit())
	_panel.add_child(back)
	_select(_sel, false)
	_pick.call_deferred("grab_focus")


func selected() -> int:
	return _sel


func is_taken(id: int) -> bool:
	return _taken.has(id)


## Highlight a character, show its details and let it perform.
func _select(id: int, perform: bool = true) -> void:
	_sel = id
	for k in _cells:
		_cells[k].selected = k == id
	var d := CharacterRegistry.get_def(id)
	_name.text = d.display_name()
	_title.text = d.title
	_blurb.text = d.blurb
	var taken := _taken.has(id)
	_pick.disabled = taken
	_pick.text = "IN USE" if taken else ("KEEP" if id == _current else "PICK")
	if perform and not taken:
		var shows := ["place", "victory", "attack", "emote:love", "hop", "emote:laugh"]
		var what: String = shows[_demo % shows.size()]
		_demo += 1
		var spr: CharacterSprite = _sprites[id]
		if what.begins_with("emote:"):
			spr.emote(what.substr(6), 1.0)
		else:
			spr.play(what, false)
		AudioManager.play("click")


func _on_pick() -> void:
	if _taken.has(_sel):
		return
	picked.emit(_sel)
	closed.emit()
