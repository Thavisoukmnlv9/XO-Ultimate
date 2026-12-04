class_name ResultPanel
extends Control
## Victory / defeat / draw overlay with cheering and sad characters, stats, and falling sakura petals.

signal rematch
signal menu
signal view_board

var _petals: Array = []
var _vp: Vector2i
var _t: float = 0.0


## kind: "victory", "defeat" or "draw".  winner: 1, 2 or 0.
## primary / secondary: button captions (LAN uses PLAY AGAIN / LOBBY ...); primary "" = one wide button.
func _init(v: Vector2i, kind: String, winner: int, headline: String, sub: String, stats: String,
		primary: String = "REMATCH", secondary: String = "MENU") -> void:
	_vp = v
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var w := mini(320, v.x - 16)
	var bh := UIKit.th(22)
	var vh := UIKit.th(18)
	var h := 150 + bh + vh + 12
	var p := UIKit.panel("wood", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, maxf(4.0, (v.y - h) / 2.0)))
	add_child(p)
	var title := UIKit.label(headline, "gold2", HORIZONTAL_ALIGNMENT_CENTER)
	title.size = Vector2(w, 20)
	title.position = Vector2(0, 12)
	p.add_child(title)
	var s := UIKit.label(sub, "light", HORIZONTAL_ALIGNMENT_CENTER, w - 20)
	s.position = Vector2(10, 36)
	s.size = Vector2(w - 20, 10)
	p.add_child(s)
	# characters at x2: winner cheers, loser slumps, a draw shrugs
	var left_who := "daruma"
	var right_who := "mochi"
	var left_anim := "cheer" if winner == 1 else ("sad" if winner == 2 else "sad")
	var right_anim := "cheer" if winner == 2 else ("sad" if winner == 1 else "sad")
	for side in [0, 1]:
		var holder := UIKit.holder(Vector2(32, 32))
		holder.scale = Vector2(2, 2)
		holder.position = Vector2(w / 2 - 80 + side * 96, 54)
		p.add_child(holder)
		var who := left_who if side == 0 else right_who
		var anim := left_anim if side == 0 else right_anim
		var a := AnimSprite.new().play_sheet("res://assets/chars/%s_%s.png" % [who, anim], 4 if anim == "cheer" else 1, 6.0)
		holder.add_child(a)
	var st := UIKit.label(stats, "light", HORIZONTAL_ALIGNMENT_CENTER)
	st.size = Vector2(w, 10)
	st.position = Vector2(0, 124)
	p.add_child(st)
	var bw := (w - 36) / 2
	var re: PixelButton = null
	if primary != "":
		re = PixelButton.new(primary, bw, bh)
		re.position = Vector2(12, h - bh - vh - 14)
		re.pressed.connect(func(): rematch.emit())
		p.add_child(re)
	var mn := PixelButton.new(secondary, bw if primary != "" else w - 24, bh)
	mn.position = Vector2(12 + bw + 12 if primary != "" else 12, h - bh - vh - 14)
	mn.pressed.connect(func(): menu.emit())
	p.add_child(mn)
	if re == null:
		re = mn
	var vb := PixelButton.new("LOOK AT THE BOARD", w - 24, vh)
	vb.position = Vector2(12, h - vh - 8)
	vb.pressed.connect(func(): view_board.emit())
	p.add_child(vb)
	re.call_deferred("grab_focus")
	if kind != "defeat" and not Settings.reduced_motion:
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


func _process(delta: float) -> void:
	_t += delta
	for p in _petals:
		var a: Sprite2D = p[0]
		a.position.y += p[1] * delta
		a.position.x = p[3] + sin(_t * 1.1 + p[2]) * 14.0
		if a.position.y > _vp.y + 8:
			a.position.y = -8
