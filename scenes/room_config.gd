extends ScreenBase
## Room rules editor for party matches. Tabs:
##   GENERAL    health, energy, items on/off, demon, obstacles on/off, tie-break, same character
##   ITEMS      per item: on/off, weight (with the resulting spawn chance), limit, interval, rarity, cooldown
##   OBSTACLES  per obstacle: on/off, weight, limit, interval, lifetime
##   SPAWN      overall item / obstacle density and overall limits
##   MEME       meme mode, language, frequency, popups, voices, and what audio the room allows
##   PRESETS    name, save, duplicate, reset, delete, load, share code, import
## (Players and board size live on the party setup screen.) DONE goes back to the setup screen.

const TABS := ["GENERAL", "ITEMS", "OBSTACLES", "SPAWN", "MEME", "PRESETS"]
const TAB_SHORT := ["RULES", "ITEMS", "OBST", "SPAWN", "MEME", "SAVE"]

static var tab: int = 0

var rules: RuleSet
var store: PresetStore
var _error: Label
var _status: String = ""
var _import_text: String = ""
var _back: String = "party_setup"   # where DONE returns ("lan_create" when editing a LAN party's rules)


func setup(args: Dictionary) -> void:
	rules = RuleSet.from_dict(args.get("rules", PartyDraft.current().to_dict()))
	store = PresetStore.new()
	_back = str(args.get("back", "party_setup"))
	if args.has("tab"):
		tab = clampi(int(args["tab"]), 0, TABS.size() - 1)


func on_back() -> void:
	_done()


func _done() -> void:
	PartyDraft.rules = rules
	if _back == "lan_create":
		Router.go("lan_create", {"rules_edited": true, "edit": bool(Net.session.is_active() and Net.session.is_host())})
		return
	Router.go("party_setup", {"rules": rules.to_dict()})


func build_content(v: Vector2i) -> void:
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(_done)
	add_title("ROOM RULES", 8)
	var pw := mini(440, v.x - 16)
	var x0 := center_x(pw)
	var th := UIKit.th(20)
	var tw := (pw - 3 * (TABS.size() - 1)) / TABS.size()
	var tabs := SegRow.new(TAB_SHORT if tw < 64 else TABS, range(TABS.size()), tab, tw, 20, 3)
	tabs.position = Vector2(x0, 48)
	tabs.value_changed.connect(func(k):
		tab = int(k)
		_status = ""
		_relayout.call_deferred())
	content.add_child(tabs)
	var bh := UIKit.th(22)
	var top := 48 + th + 4
	var panel := UIKit.panel("paper", Vector2(pw, v.y - top - bh - 24))
	panel.position = Vector2(x0, top)
	content.add_child(panel)
	var form := ScrollForm.new(Vector2(pw - 12, panel.size.y - 12), "room_config_%d" % tab)
	form.position = Vector2(6, 6)
	panel.add_child(form)
	var w := int(form.size.x) - 8
	var h := 0
	match tab:
		0: h = _general(form.body, w)
		1: h = _items(form.body, w)
		2: h = _obstacles(form.body, w)
		3: h = _spawn(form.body, w)
		4: h = _meme(form.body, w)
		5: h = _presets(form.body, w)
	form.finish(h + 6)
	var done := add_button("DONE", Vector2(center_x(140), v.y - bh - 6), 140, _done, 22)
	_error = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER)
	_error.size = Vector2(v.x, 10)
	_error.position = Vector2(0, v.y - bh - 19)
	content.add_child(_error)
	_refresh_error()
	done.call_deferred("grab_focus")


func _refresh_error() -> void:
	if _error == null:
		return
	var err := rules.validate()
	if err != "":
		_error.text = err.to_upper()
		UIKit.tint(_error, UIKit.BAD)
	else:
		_error.text = _status
		UIKit.tint(_error, UIKit.GOLD)


func _changed() -> void:
	_status = ""
	_refresh_error()


# ------------------------------------------------------------------ row helpers
func _label(parent: Control, text: String, pos: Vector2, dim: bool = false) -> Label:
	var l := UIKit.label(text, "dark")
	l.position = pos
	if dim:
		l.modulate = Color(1, 1, 1, 0.65)
	parent.add_child(l)
	return l


func _rh() -> int:
	return UIKit.th(20) + 6


## Label on the left, a control on the right. Returns the next y.
func _row(parent: Control, text: String, ctl: Control, y: int, w: int, hint: String = "") -> int:
	var rh := _rh()
	_label(parent, text, Vector2(2, y + (rh - 6 - 8) / 2 - (4 if hint != "" else 0)))
	if hint != "":
		_label(parent, hint, Vector2(2, y + (rh - 6 - 8) / 2 + 6), true)
	ctl.position = Vector2(w - ctl.size.x, y)
	parent.add_child(ctl)
	return y + rh


func _toggle(on: bool, cb: Callable, labels: Array = ["OFF", "ON"]) -> SegRow:
	var s := SegRow.new(labels, [false, true], on, 44, 20, 3)
	s.value_changed.connect(func(val):
		cb.call(bool(val))
		_changed())
	return s


func _stepper(val: int, lo: int, hi: int, cb: Callable, w: int = 96, fmt: Callable = Callable()) -> Stepper:
	var s := Stepper.new(val, lo, hi, w, 1, fmt)
	s.value_changed.connect(func(nv: int):
		cb.call(nv)
		_changed())
	return s


## Two labelled cells side by side ("WEIGHT [- 10 +]   LIMIT [- 3 +]"). Returns the next y.
func _pair(parent: Control, a_label: String, a: Control, b_label: String, b: Control, x: int, y: int, w: int) -> int:
	var cw := (w - 8) / 2
	_label(parent, a_label, Vector2(x, y))
	a.position = Vector2(x, y + 10)
	parent.add_child(a)
	if b != null and (a.size.x > cw + 1 or b.size.x > cw + 1):
		# too narrow for two side by side: stack them
		var y2 := y + 10 + UIKit.th(20) + 6
		_label(parent, b_label, Vector2(x, y2))
		b.position = Vector2(x, y2 + 10)
		parent.add_child(b)
		return y2 + 10 + UIKit.th(20) + 6
	if b != null:
		_label(parent, b_label, Vector2(x + cw + 8, y))
		b.position = Vector2(x + cw + 8, y + 10)
		parent.add_child(b)
	return y + 10 + UIKit.th(20) + 6


# ------------------------------------------------------------------ tabs
func _general(b: Control, w: int) -> int:
	var c := rules.config
	var y := 4
	y = _row(b, "HEALTH", _toggle(c.hp_enabled, func(on):
		c.hp_enabled = on
		_relayout.call_deferred()), y, w, "KNOCKED OUT AT 0 HP")
	if c.hp_enabled:
		y = _row(b, "MAX HEALTH", _stepper(c.max_hp, 1, 20, func(v): c.max_hp = v), y, w)
	y = _row(b, "ENERGY", _toggle(c.energy_enabled, func(on): c.energy_enabled = on), y, w, "ITEMS COST ENERGY")
	y = _row(b, "HIDDEN ITEMS", _toggle(c.items_enabled, func(on): c.items_enabled = on), y, w)
	var demon := SegRow.new(["MILD", "WICKED", "CHAOS"], [0, 1, 2], c.demon_level, 52, 20, 3)
	demon.value_changed.connect(func(val):
		c.demon_level = int(val)
		_changed())
	y = _row(b, "DEMON", demon, y, w, "HOW MUCH IT DESTROYS")
	y = _row(b, "OBSTACLES", _toggle(c.obstacles_enabled, func(on): c.obstacles_enabled = on), y, w)
	var tb := SegRow.new(["SHARED", "RANKED"], [GameConfig.Tiebreak.SHARED, GameConfig.Tiebreak.RANKED], c.tiebreak, 60, 20, 3)
	tb.value_changed.connect(func(val):
		c.tiebreak = int(val)
		_changed())
	y = _row(b, "FULL BOARD", tb, y, w, "SHARED DRAW OR LONGEST LINE")
	y = _row(b, "SAME CHARACTER", _toggle(bool(rules.characters.get("allow_duplicates", false)),
			func(on): rules.characters["allow_duplicates"] = on, ["NO", "YES"]), y, w, "TWO PLAYERS MAY PICK ONE")
	return y


## Spawn chance of each enabled item: weight x rarity, shared out over the enabled items.
func _chances() -> Dictionary:
	var c := rules.config
	var total := 0.0
	var ws := {}
	for id in c.enabled_items():
		var e: Dictionary = c.item_pool[id]
		var wv := float(e.get("w", 0)) * float(ItemDef.RARITY_MULT.get(int(e.get("rarity", 0)), 1.0))
		ws[id] = wv
		total += wv
	var out := {}
	for id in ws:
		out[id] = ws[id] / total if total > 0.0 else 0.0
	return out


func _items(b: Control, w: int) -> int:
	var c := rules.config
	var y := 4
	if not c.items_enabled:
		_label(b, "HIDDEN ITEMS ARE OFF (SEE RULES TAB).", Vector2(2, y))
		y += 16
	var chances := _chances()
	for id in ItemRegistry.pool_ids():
		var d := ItemRegistry.get_def(id)
		var e: Dictionary = c.item_pool.get(id, d.spawn_defaults())
		c.item_pool[id] = e
		var on := bool(e.get("on", false))
		var card_h := 28
		var card := UIKit.panel("wood", Vector2(w, card_h))
		card.position = Vector2(0, y)
		b.add_child(card)
		var icon := AnimSprite.new().play_sheet(UIKit.item_idle_path(id), 4, 3.0, true, randf())
		icon.scale = Vector2(0.5, 0.5)
		icon.position = Vector2(6, 6)
		card.add_child(icon)
		var nm := UIKit.label(d.name.to_upper(), "light")
		nm.position = Vector2(26, 9)
		card.add_child(nm)
		if on and chances.has(id):
			var ch := UIKit.tint(UIKit.label("%d%%" % roundi(float(chances[id]) * 100.0), "light"), UIKit.GOLD)
			ch.position = Vector2(30 + UIKit.text_width(d.name.to_upper()), 9)
			card.add_child(ch)
		var tg := _toggle(on, func(v):
			e["on"] = v
			_relayout.call_deferred())
		tg.position = Vector2(w - tg.size.x - 4, 4)
		card.add_child(tg)
		if on:
			var cw := (w - 16 - 8) / 2
			var yy := 30
			yy = _pair(card, "WEIGHT", _stepper(int(e.get("w", 0)), 0, 100, func(v):
				e["w"] = v
				_relayout.call_deferred(), cw), "MOST AT ONCE", _stepper(int(e.get("cap", 0)), 0, 50, func(v): e["cap"] = v, cw,
				func(v: int) -> String: return "ANY" if v == 0 else str(v)), 6, yy, w - 12)
			yy = _pair(card, "EVERY (MIN ROUNDS)", _stepper(int(e.get("min", 0)), 0, 30, func(v):
				e["min"] = v
				e["max"] = maxi(int(e.get("max", 0)), v)
				_relayout.call_deferred(), cw), "UP TO (MAX ROUNDS)", _stepper(int(e.get("max", 0)), 0, 30, func(v):
				e["max"] = v
				e["min"] = mini(int(e.get("min", 0)), v)
				_relayout.call_deferred(), cw), 6, yy, w - 12)
			var rbw := (cw - 6) / 3
			var rl := ["COMMON", "UNCOMMON", "RARE"] if UIKit.text_width("UNCOMMON") + 10 <= rbw else ["COMMON", "UNCOM", "RARE"]
			if UIKit.text_width("COMMON") + 8 > rbw:
				rl = ["C", "U", "R"]
			var rar := SegRow.new(rl, [0, 1, 2], int(e.get("rarity", 0)), rbw, 20, 3)
			rar.value_changed.connect(func(val):
				e["rarity"] = int(val)
				_relayout.call_deferred())
			yy = _pair(card, "RARITY", rar, "COOLDOWN (TURNS)", _stepper(int(e.get("cd", 0)), 0, 10, func(v): e["cd"] = v, cw), 6, yy, w - 12)
			card_h = yy + 2
			card.size = Vector2(w, card_h)
		y += card_h + 4
	return y


func _obstacles(b: Control, w: int) -> int:
	var c := rules.config
	var y := 4
	y = _row(b, "OBSTACLES", _toggle(c.obstacles_enabled, func(on):
		c.obstacles_enabled = on
		_relayout.call_deferred()), y, w)
	for k in Obstacles.kinds():
		var def: Dictionary = Obstacles.DEFS[k]
		var e: Dictionary = c.obstacle_pool.get(k, {})
		c.obstacle_pool[k] = e
		var on := bool(e.get("on", false))
		var lines := (3 if Obstacles.is_temporary(k) else 2) if on and c.obstacles_enabled else 0
		var card_h := 40
		var card := UIKit.panel("wood", Vector2(w, card_h))
		card.position = Vector2(0, y)
		b.add_child(card)
		var spr := Sprite2D.new()
		spr.texture = UIKit.tex("res://assets/board/obstacles_16.png")
		spr.hframes = 8
		spr.frame = int(PartyBoard.OB_FRAME.get(k, 0))
		spr.centered = false
		spr.position = Vector2(6, 6)
		card.add_child(spr)
		var nm := UIKit.label(str(def["name"]).to_upper(), "light")
		nm.position = Vector2(26, 9)
		card.add_child(nm)
		var desc := UIKit.label(str(def["desc"]).to_upper(), "light", HORIZONTAL_ALIGNMENT_LEFT)
		desc.position = Vector2(8, 24)
		desc.modulate = Color(1, 1, 1, 0.7)
		desc.clip_text = true
		desc.size = Vector2(w - 16, 10)
		card.add_child(desc)
		var tg := _toggle(on, func(v):
			e["on"] = v
			_relayout.call_deferred())
		tg.position = Vector2(w - tg.size.x - 4, 4)
		card.add_child(tg)
		if lines > 0:
			var cw := (w - 16 - 8) / 2
			var yy := 40
			yy = _pair(card, "WEIGHT", _stepper(int(e.get("w", 0)), 0, 100, func(v): e["w"] = v, cw),
					"MOST AT ONCE", _stepper(int(e.get("cap", 0)), 0, 50, func(v): e["cap"] = v, cw,
					func(v: int) -> String: return "ANY" if v == 0 else str(v)), 6, yy, w - 12)
			yy = _pair(card, "EVERY (MIN ROUNDS)", _stepper(int(e.get("min", 0)), 0, 30, func(v):
				e["min"] = v
				e["max"] = maxi(int(e.get("max", 0)), v)
				_relayout.call_deferred(), cw), "UP TO (MAX ROUNDS)", _stepper(int(e.get("max", 0)), 0, 30, func(v):
				e["max"] = v
				e["min"] = mini(int(e.get("min", 0)), v)
				_relayout.call_deferred(), cw), 6, yy, w - 12)
			if Obstacles.is_temporary(k):
				yy = _pair(card, "LASTS (ROUNDS)", _stepper(int(e.get("timer", 1)), 1, 20, func(v): e["timer"] = v, cw),
						"", null, 6, yy, w - 12)
			card_h = yy + 2
			card.size = Vector2(w, card_h)
		y += card_h + 4
	return y


func _spawn(b: Control, w: int) -> int:
	var c := rules.config
	var y := 4
	var pct := func(v: int) -> String: return "%d%%" % v
	y = _row(b, "ITEM DENSITY", _stepper(roundi(c.item_density * 100.0), 0, 50, func(v): c.item_density = v / 100.0, 110, pct),
			y, w, "SHARE OF EMPTY CELLS")
	y = _row(b, "MOST ITEMS", _stepper(c.item_cap, 0, 50, func(v): c.item_cap = v, 110,
			func(v: int) -> String: return "AUTO %d" % maxi(2, c.cell_count() / 8) if v == 0 else str(v)), y, w, "HIDDEN AT ONCE")
	y = _row(b, "OBSTACLE DENSITY", _stepper(roundi(c.obstacle_density * 100.0), 0, 30,
			func(v): c.obstacle_density = v / 100.0, 110, pct), y, w, "SHARE OF THE BOARD")
	y = _row(b, "MOST OBSTACLES", _stepper(c.obstacle_cap, 0, 50, func(v): c.obstacle_cap = v, 110,
			func(v: int) -> String: return "AUTO %d" % maxi(1, c.cell_count() / 12) if v == 0 else str(v)), y, w, "ON THE BOARD AT ONCE")
	var txt := UIKit.label("THREE CONTROLS: DENSITY SETS HOW MANY, WEIGHT (ITEMS TAB) SETS WHICH, " +
			"AND LIMITS CAP EACH KIND AND THE TOTAL. WEIGHTS ARE SHARED OUT OVER THE KINDS THAT ARE ON. " +
			"NOTHING SPAWNS WHERE A PLAYER COULD WIN NEXT MOVE, AND EXTRA TURNS NEVER SPAWN NEXT TO SUCH A CELL.",
			"dark", HORIZONTAL_ALIGNMENT_LEFT, w - 4)
	txt.position = Vector2(2, y + 4)
	b.add_child(txt)
	return y + 4 + 60


func _meme(b: Control, w: int) -> int:
	var m := rules.meme
	var y := 4
	y = _row(b, "MEME MODE", _toggle(bool(m["enabled"]), func(on): m["enabled"] = on), y, w, "REACTIONS AND VOICES")
	var lang := SegRow.new(["ENGLISH", "THAI", "MIX"], ["en", "th", "mix"], str(m["language"]), 56, 20, 3)
	lang.value_changed.connect(func(val):
		m["language"] = str(val)
		_changed())
	y = _row(b, "LANGUAGE", lang, y, w)
	var freq := SegRow.new(["OFF", "LOW", "MID", "HIGH"], [0, 1, 2, 3], int(m["frequency"]), 40, 20, 3)
	freq.value_changed.connect(func(val):
		m["frequency"] = int(val)
		_changed())
	y = _row(b, "HOW OFTEN", freq, y, w)
	y = _row(b, "POPUP TIME", _stepper(roundi(float(m["popup_seconds"]) * 2.0), 1, 12, func(v): m["popup_seconds"] = v / 2.0, 110,
			func(v: int) -> String: return "%.1fS" % (v / 2.0)), y, w)
	y = _row(b, "ANIMATIONS", _toggle(bool(m["animations"]), func(on): m["animations"] = on), y, w)
	y = _row(b, "MEME VOICE", _toggle(bool(m["voice"]), func(on): m["voice"] = on), y, w)
	y = _row(b, "MEME SOUNDS", _toggle(bool(m["sfx"]), func(on): m["sfx"] = on), y, w)
	_label(b, "ROOM AUDIO", Vector2(2, y + 4))
	y += 18
	y = _row(b, "ALLOW VOICES", _toggle(bool(rules.audio["meme_voice"]), func(on): rules.audio["meme_voice"] = on), y, w)
	y = _row(b, "ALLOW SOUNDS", _toggle(bool(rules.audio["meme_sfx"]), func(on): rules.audio["meme_sfx"] = on), y, w)
	var note := UIKit.label("SAVED WITH THE ROOM. EVERY PLAYER CAN STILL MUTE MEMES IN THEIR OWN SETTINGS. " +
			"MEME REACTIONS ARE NOT IN MATCHES YET.", "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 4)
	note.position = Vector2(2, y + 2)
	note.modulate = Color(1, 1, 1, 0.7)
	b.add_child(note)
	return y + 40


func _presets(b: Control, w: int) -> int:
	var y := 4
	var name_edit := UIKit.line_edit(rules.name, mini(200, w - 90), RuleSet.MAX_NAME, func(t: String):
		rules.name = RuleSet.clean_name(t))
	y = _row(b, "NAME", name_edit, y, w)
	var bw := (w - 9) / 4
	var bh := UIKit.th(20)
	var acts := [["SAVE", _on_save], ["COPY", _on_copy], ["RESET", _on_reset], ["DELETE", _on_delete]]
	for k in acts.size():
		var pb := PixelButton.new(acts[k][0], bw, bh)
		pb.position = Vector2(k * (bw + 3), y)
		pb.pressed.connect(acts[k][1])
		b.add_child(pb)
	y += bh + 10
	_label(b, "LOAD A PRESET", Vector2(2, y))
	y += 12
	var names := store.names()
	var lw := (w - 3) / 2
	for k in names.size():
		var n: String = names[k]
		var lb := PixelButton.new(n, lw, bh)
		lb.selected = n == rules.name
		lb.position = Vector2((k % 2) * (lw + 3), y + (k / 2) * (bh + 3))
		lb.pressed.connect(func():
			var r := store.get_rules(n)
			if r != null:
				rules = r
				_status = "LOADED %s" % n
			_relayout.call_deferred())
		b.add_child(lb)
	y += ceili(names.size() / 2.0) * (bh + 3) + 8
	_label(b, "SHARE CODE (COPY, SEND, IMPORT)", Vector2(2, y))
	y += 12
	var code := rules.share_code()
	var ce := UIKit.line_edit(code, w - 64, RuleSet.MAX_CODE, func(_t): pass)
	ce.editable = false
	ce.position = Vector2(0, y)
	b.add_child(ce)
	var cp := PixelButton.new("COPY", 60, bh)
	cp.position = Vector2(w - 60, y)
	cp.pressed.connect(func():
		DisplayServer.clipboard_set(code)
		_status = "CODE COPIED (%d CHARACTERS)" % code.length()
		_refresh_error())
	b.add_child(cp)
	y += bh + 10
	_label(b, "IMPORT A CODE", Vector2(2, y))
	y += 12
	var ie := UIKit.line_edit(_import_text, w - 64, RuleSet.MAX_CODE, func(t: String): _import_text = t)
	ie.placeholder_text = "PASTE A PXO1- CODE"
	ie.position = Vector2(0, y)
	b.add_child(ie)
	var ib := PixelButton.new("IMPORT", 60, bh)
	ib.position = Vector2(w - 60, y)
	ib.pressed.connect(func():
		var txt := _import_text
		if txt.strip_edges() == "" and DisplayServer.clipboard_has():
			txt = DisplayServer.clipboard_get()
		var res := RuleSet.from_share_code(txt)
		if res["ok"]:
			rules = res["rules"]
			_import_text = ""
			_status = "IMPORTED %s" % rules.name
			_relayout.call_deferred()
		else:
			_error.text = str(res["error"]).to_upper()
			UIKit.tint(_error, UIKit.BAD))
	b.add_child(ib)
	y += bh + 6
	return y


func _on_save() -> void:
	var err := store.save(rules)
	if err != "":
		_error.text = err.to_upper()
		UIKit.tint(_error, UIKit.BAD)
		return
	_status = "SAVED %s" % rules.name
	_relayout.call_deferred()


func _on_copy() -> void:
	store.save(rules)
	var nn := store.duplicate_preset(rules.name)
	if nn != "":
		rules = store.get_rules(nn)
		_status = "MADE %s" % nn
	_relayout.call_deferred()


func _on_reset() -> void:
	var base := rules.name
	if base in RuleSet.BUILTIN:
		store.reset(base)
		rules = RuleSet.builtin(base)
		_status = "RESET %s" % base
	else:
		_status = "ONLY BUILT-IN PRESETS CAN BE RESET"
	_relayout.call_deferred()


func _on_delete() -> void:
	if store.delete(rules.name):
		_status = "DELETED %s" % rules.name
	else:
		_status = "NOTHING SAVED UNDER THAT NAME"
	_relayout.call_deferred()
