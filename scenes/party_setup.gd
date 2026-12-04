extends ScreenBase
## Party setup: preset, number of players (2-8), board, win length and every seat (name, human or
## CPU, CPU level, character). RULES opens the full room editor; START plays.

var rules: RuleSet
var store: PresetStore
var preset_names: Array = []
var _error: Label
var _start: PixelButton


func setup(args: Dictionary) -> void:
	if args.has("rules"):
		PartyDraft.rules = RuleSet.from_dict(args["rules"])
	rules = PartyDraft.current()
	store = PresetStore.new()
	preset_names = store.names()


func on_back() -> void:
	Router.go("play_menu")


func build_content(v: Vector2i) -> void:
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(on_back)
	add_title("PARTY", 8)
	var cfg := rules.config
	var pw := mini(420, v.x - 16)
	var bh := UIKit.th(22)
	var bottom := bh + 8 + 14
	var top := 50
	var panel := UIKit.panel("paper", Vector2(pw, v.y - top - bottom - 6))
	panel.position = UIKit.snap(Vector2(center_x(pw), top))
	content.add_child(panel)
	var form := ScrollForm.new(Vector2(pw - 12, panel.size.y - 12), "party_setup")
	form.position = Vector2(6, 6)
	panel.add_child(form)
	var b := form.body
	var w := pw - 24
	var rh := UIKit.th(20) + 6
	var y := 4
	# preset
	_row_label(b, "PRESET", y, rh)
	var pi := maxi(0, preset_names.find(rules.name))
	var pst := Stepper.new(pi, 0, maxi(0, preset_names.size() - 1), mini(220, w - 70), 1,
			func(k: int) -> String: return str(preset_names[k]) if k < preset_names.size() else "CUSTOM")
	if preset_names.find(rules.name) < 0:
		pst._label.text = rules.name
	pst.position = Vector2(w - pst.size.x, y)
	pst.value_changed.connect(func(k: int):
		var r := store.get_rules(str(preset_names[k]))
		if r != null:
			PartyDraft.rules = r
			rules = r
		_relayout.call_deferred())
	b.add_child(pst)
	y += rh
	# players
	_row_label(b, "PLAYERS", y, rh)
	var ps := Stepper.new(cfg.players, GameConfig.MIN_PLAYERS, GameConfig.MAX_PLAYERS, 110)
	ps.position = Vector2(w - ps.size.x, y)
	ps.value_changed.connect(func(n: int):
		cfg.players = n
		cfg.board_size = GameConfig.recommended_size(n)
		cfg.win_length = GameConfig.recommended_win(cfg.board_size)
		if n > 2 and cfg.tiebreak == GameConfig.Tiebreak.SHARED:
			cfg.tiebreak = GameConfig.Tiebreak.RANKED
		_relayout.call_deferred())
	b.add_child(ps)
	y += rh
	# board
	var rec := GameConfig.recommended_size(cfg.players)
	_row_label(b, "BOARD", y, rh, "BEST FOR %d: %dX%d" % [cfg.players, rec, rec] if cfg.players > 2 else "BEST FOR 2: 3X3 - 7X7")
	var bs := Stepper.new(cfg.board_size, GameConfig.MIN_SIZE, GameConfig.MAX_SIZE, 110, 1,
			func(s: int) -> String: return "%dX%d" % [s, s])
	bs.position = Vector2(w - bs.size.x, y)
	bs.value_changed.connect(func(s: int):
		cfg.board_size = s
		cfg.win_length = mini(cfg.win_length, s) if s >= 3 else 3
		if cfg.win_length > s:
			cfg.win_length = s
		_relayout.call_deferred())
	b.add_child(bs)
	y += rh
	_row_label(b, "IN A ROW", y, rh)
	var wins: Array = []
	for k in [3, 4, 5]:
		if k <= cfg.board_size:
			wins.append(k)
	var wl := SegRow.new(wins.map(func(k): return str(k)), wins, cfg.win_length, 32, 20, 4)
	wl.position = Vector2(w - wl.size.x, y)
	wl.value_changed.connect(func(k):
		cfg.win_length = int(k)
		_refresh_error())
	b.add_child(wl)
	y += rh + 4
	# seats
	var seats := PartyDraft.seats_for(cfg.players)
	for k in seats.size():
		y = _seat_row(b, k, seats[k], y, w)
	form.finish(y + 4)
	# bottom bar
	var by := v.y - bh - 8
	var bw := mini(140, (pw - 12) / 2)
	add_button("RULES", Vector2(center_x(2 * bw + 12), by), bw, func():
		Router.go("room_config", {"rules": rules.to_dict()}), 22)
	_start = add_button("START!", Vector2(center_x(2 * bw + 12) + bw + 12, by), bw, _start_match, 22)
	_error = UIKit.tint(UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER), UIKit.BAD)
	_error.size = Vector2(v.x, 10)
	_error.position = Vector2(0, by - 13)
	content.add_child(_error)
	_refresh_error()
	_start.call_deferred("grab_focus")


func _row_label(parent: Control, text: String, y: int, rh: int, hint: String = "") -> void:
	var l := UIKit.label(text, "dark")
	l.position = Vector2(2, y + (rh - 6 - 8) / 2 - (4 if hint != "" else 0))
	parent.add_child(l)
	if hint != "":
		var h := UIKit.label(hint, "dark")
		h.position = Vector2(2, y + (rh - 6 - 8) / 2 + 6)
		h.modulate = Color(1, 1, 1, 0.6)
		parent.add_child(h)


func _seat_row(parent: Control, k: int, s: Dictionary, y: int, w: int) -> int:
	var p := k + 1
	var h := UIKit.th(20)
	var row := UIKit.panel("wood", Vector2(w, h * 2 + 14))
	row.position = Vector2(0, y)
	parent.add_child(row)
	# character (tap to change)
	var abs_ := UIKit.th(38)
	var ab := PixelButton.new("", abs_, abs_)
	ab.allow_focus = false
	ab.position = Vector2(4, (row.size.y - abs_) / 2)
	var av := UIKit.avatar(int(s["avatar"]), Vector2((abs_ - 32) / 2, (abs_ - 34) / 2))
	ab.add_child(av)
	ab.pressed.connect(func(): _pick_character(k, s, av))
	row.add_child(ab)
	var tx := abs_ + 8
	var sym := SeatStyle.symbol(p, Vector2(tx, 6))
	row.add_child(sym)
	var tag := UIKit.label("P%d %s" % [p, SeatStyle.symbol_name(p)], "light")
	tag.position = Vector2(tx + 16, 8)
	row.add_child(tag)
	var who := SegRow.new(["HUMAN", "CPU"], [false, true], bool(s["cpu"]), 50, 20, 3)
	who.position = Vector2(w - who.size.x - 6, 4)
	who.value_changed.connect(func(val):
		s["cpu"] = val
		if val and not str(s["name"]).begins_with("CPU"):
			s["name"] = "CPU %d" % p
		elif not val and str(s["name"]).begins_with("CPU"):
			s["name"] = "PLAYER %d" % p
		_relayout.call_deferred())
	row.add_child(who)
	var y2 := 4 + h + 4
	if s["cpu"]:
		var lv := SegRow.new(["EASY", "NORMAL", "HARD"], [0, 1, 2], int(s["level"]), 50, 20, 3)
		lv.position = Vector2(w - lv.size.x - 6, y2)
		lv.value_changed.connect(func(val): s["level"] = int(val))
		row.add_child(lv)
		var nm := UIKit.label(str(s["name"]), "light")
		nm.position = Vector2(tx, y2 + (h - 8) / 2)
		row.add_child(nm)
	else:
		var e := UIKit.line_edit(str(s["name"]), w - tx - 6, 10, func(t: String): s["name"] = t)
		e.position = Vector2(tx, y2)
		row.add_child(e)
	return y + int(row.size.y) + 4


func _refresh_error() -> void:
	var err := rules.validate()
	if err == "":
		err = _avatar_error()
	_error.text = err.to_upper()
	_start.disabled = err != ""


## Open the character select for one seat. Characters other seats use are greyed out unless copies are allowed.
func _pick_character(k: int, s: Dictionary, av: Sprite2D) -> void:
	var taken := {}
	if not bool(rules.characters.get("allow_duplicates", false)):
		var seats := PartyDraft.seats_for(rules.config.players)
		for j in seats.size():
			if j != k:
				taken[int(seats[j]["avatar"])] = j + 1
	var picker := CharacterPicker.new(Vector2i(size), int(s["avatar"]), taken)
	picker.picked.connect(func(id: int):
		s["avatar"] = id
		av.frame = id
		_refresh_error())
	picker.closed.connect(picker.queue_free)
	add_child(picker)


func _avatar_error() -> String:
	if bool(rules.characters.get("allow_duplicates", false)):
		return ""
	var used := {}
	for s in PartyDraft.seats_for(rules.config.players):
		var a := int(s["avatar"])
		if used.has(a):
			return "Two players picked the same character."
		used[a] = true
	return ""


func _start_match() -> void:
	_refresh_error()
	if _start.disabled:
		AudioManager.play("invalid")
		return
	var seats := PartyDraft.seats_for(rules.config.players)
	for k in seats.size():
		var nm := str(seats[k]["name"]).strip_edges().to_upper()
		seats[k]["name"] = nm if nm != "" else "PLAYER %d" % (k + 1)
	var r := rules.to_dict()
	r["config"]["seed_value"] = 0
	Router.go("party_game_screen", {"rules": r, "seats": seats.duplicate(true)})
