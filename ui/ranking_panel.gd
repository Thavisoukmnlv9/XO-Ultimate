class_name RankingPanel
extends Control
## End of a party match: headline, how it ended, and the full ranking (place, symbol, avatar, name,
## and why: line, last standing, tie-break, knocked out, conceded).

signal rematch
signal menu
signal view_board

var _petals: Array = []
var _vp: Vector2i
var _t: float = 0.0


## seats: [{name, avatar, cpu}] for seats 1..N. ranking: seat numbers, best first.
## draw_seats: seats sharing a draw (empty unless the match was a shared draw).
func _init(v: Vector2i, headline: String, sub: String, seats: Array, ranking: Array, out_reasons: Dictionary,
		draw_seats: Array, stats: String, celebrate: bool, primary: String = "REMATCH", secondary: String = "MENU") -> void:
	_vp = v
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var n := ranking.size()
	var two_cols := n > 4 and v.x > v.y and v.x >= 420
	var rows := ceili(n / 2.0) if two_cols else n
	var row_h := 20 if v.y < 340 or n > 6 else 24
	var w := mini(400 if two_cols else 300, v.x - 16)
	var bh := UIKit.th(22)
	var vh := UIKit.th(18)
	var list_h := rows * row_h
	var h := 52 + list_h + 18 + bh + vh + 18
	var p := UIKit.panel("wood", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, maxf(4.0, (v.y - h) / 2.0)))
	add_child(p)
	var title := UIKit.label(headline, "gold2", HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(w, 20)
	title.position = Vector2(0, 10)
	p.add_child(title)
	var s := UIKit.label(sub, "light", HORIZONTAL_ALIGNMENT_CENTER)
	s.size = Vector2(w, 10)
	s.position = Vector2(0, 34)
	p.add_child(s)
	var col_w := (w - 24) / (2 if two_cols else 1)
	for k in n:
		var seat: int = ranking[k]
		var cx := 12 + (k / rows) * col_w if two_cols else 12
		var cy := 50 + (k % rows if two_cols else k) * row_h
		var place := 1 if seat in draw_seats else k + 1
		_row(p, Vector2(cx, cy), col_w - (4 if two_cols else 0), row_h, place, seat, seats[seat - 1],
				str(out_reasons.get(seat, "")), k == 0 and draw_seats.is_empty())
	var st := UIKit.label(stats, "light", HORIZONTAL_ALIGNMENT_CENTER)
	st.size = Vector2(w, 10)
	st.position = Vector2(0, 52 + list_h + 2)
	p.add_child(st)
	var bw := (w - 36) / 2
	var re := PixelButton.new(primary if primary != "" else "WAITING...", bw, bh)
	re.position = Vector2(12, h - bh - vh - 14)
	re.pressed.connect(func(): rematch.emit())
	re.disabled = primary == ""   # online: only the host can start the next match
	p.add_child(re)
	var mn := PixelButton.new(secondary, bw, bh)
	mn.position = Vector2(24 + bw, h - bh - vh - 14)
	mn.pressed.connect(func(): menu.emit())
	p.add_child(mn)
	var vb := PixelButton.new("LOOK AT THE BOARD", w - 24, vh)
	vb.position = Vector2(12, h - vh - 8)
	vb.pressed.connect(func(): view_board.emit())
	p.add_child(vb)
	(re if primary != "" else mn).call_deferred("grab_focus")
	if celebrate and not Settings.reduced_motion:
		for i in 22:
			var a := AnimSprite.new()
			a.texture = UIKit.tex("res://assets/fx/petals.png")
			a.hframes = 6
			a.frame = randi() % 6
			a.position = Vector2(randf() * v.x, randf() * v.y)
			a.z_index = 2
			add_child(a)
			_petals.append([a, 14.0 + randf() * 20.0, randf() * TAU, a.position.x])
		set_process(true)
	else:
		set_process(false)


func _row(parent: Control, pos: Vector2, w: int, h: int, place: int, seat: int, info: Dictionary, why: String,
		top: bool) -> void:
	var r := UIKit.panel("paper", Vector2(w, h - 2))
	r.position = pos
	parent.add_child(r)
	var pl := UIKit.label("%d." % place, "dark")
	pl.position = Vector2(5, (h - 2 - 8) / 2)
	r.add_child(pl)
	var sym := SeatStyle.symbol(seat, Vector2(20, (h - 2 - 12) / 2))
	r.add_child(sym)
	if top:
		var cr := UIKit.icon("crown", Vector2(w - 20, (h - 2 - 16) / 2))
		r.add_child(cr)
	var nm := UIKit.label(UIKit.short_name(str(info.get("name", "P%d" % seat)).to_upper(), 10), "dark")
	nm.position = Vector2(36, (h - 2 - 8) / 2)
	r.add_child(nm)
	if why != "":
		var wl := UIKit.label(why, "dark", HORIZONTAL_ALIGNMENT_RIGHT)
		wl.size = Vector2(70, 10)
		wl.position = Vector2(w - 94, (h - 2 - 8) / 2)
		wl.modulate = Color(1, 1, 1, 0.7)
		r.add_child(wl)


func _process(delta: float) -> void:
	_t += delta
	for p in _petals:
		var a: Sprite2D = p[0]
		a.position.y += p[1] * delta
		a.position.x = p[3] + sin(_t * 1.1 + p[2]) * 14.0
		if a.position.y > _vp.y + 8:
			a.position.y = -8
