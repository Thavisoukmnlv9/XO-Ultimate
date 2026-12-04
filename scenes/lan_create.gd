extends ScreenBase
## Create (or, from the lobby, edit) a LAN room: name, password, format, room size, spectators,
## and the match rules (mode, board, win line, hidden items, demon, health, energy).
## Landscape shows ROOM and RULES side by side; portrait shows one at a time with tabs.

## Carried across the trip to the rules editor (EDIT RULES) and back.
static var _draft: RoomSettings = null
static var _draft_pw: String = ""
static var _plain_config: GameConfig = null   # the 1v1 rules to return to when leaving the PARTY format

var rs: RoomSettings
var password: String = ""
var editing: bool = false
var _tab: int = 0
var _note: Label
var _note_text: String = ""


func setup(args: Dictionary) -> void:
	editing = bool(args.get("edit", false))
	_tab = int(args.get("tab", 0))
	if editing and Net.session.is_host():
		rs = RoomSettings.from_dict(Net.session.room.to_private())
	else:
		rs = Net.saved_room()
		if rs.name == "TEA ROOM":
			rs.name = "%s ROOM" % UIKit.short_name(Net.profile_name(), 8)
	if bool(args.get("rules_edited", false)) and _draft != null:
		rs = _draft
		password = _draft_pw
		_take_party_rules()
		_tab = 1
	elif rs.is_party():
		_give_party_rules()
	_draft = null


func on_back() -> void:
	Router.go("lan_lobby" if editing else "lan_menu")


func build_content(v: Vector2i) -> void:
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(on_back)
	add_title("ROOM SETTINGS" if editing else "CREATE A ROOM", 8)
	var wide := v.x > v.y
	var rh := UIKit.th(20) + (6 if wide else 4)
	var top := 50 if wide else 46
	if wide:
		var pw := mini(620, v.x - 12)
		var colw := (pw - 12) / 2
		var rows := 7
		var ph := 14 + rows * rh + 6
		var panel := UIKit.panel("paper", Vector2(pw, ph))
		panel.position = UIKit.snap(Vector2(center_x(pw), top))
		content.add_child(panel)
		_room_rows(panel, 4, 10, colw, rh)
		_rule_rows(panel, 4 + colw + 4, 10, colw, rh)
		var sep := ColorRect.new()
		sep.color = Color("c0814b")
		sep.size = Vector2(1, ph - 20)
		sep.position = Vector2(6 + colw, 10)
		panel.add_child(sep)
		top += ph
	else:
		var tabs := SegRow.new(["ROOM", "RULES"], [0, 1], _tab, 70, 20, 4)
		tabs.position = UIKit.snap(Vector2(center_x(tabs.size.x), top))
		tabs.value_changed.connect(func(t):
			_tab = t
			_relayout())
		content.add_child(tabs)
		top += int(tabs.size.y) + 4
		var pw := mini(400, v.x - 12)
		var ph := 14 + (6 if _tab == 0 else _rule_count()) * rh + 2 + (8 if rs.is_party() and _tab == 1 else 0)
		var panel := UIKit.panel("paper", Vector2(pw, ph))
		panel.position = UIKit.snap(Vector2(center_x(pw), top))
		content.add_child(panel)
		if _tab == 0:
			_room_rows(panel, 4, 10, pw - 8, rh)
		else:
			_rule_rows(panel, 4, 10, pw - 8, rh)
		top += ph
	_note = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER)
	_note.size = Vector2(v.x, 10)
	_note.position = Vector2(0, top + 3)
	content.add_child(_note)
	var go := add_button("SAVE" if editing else "OPEN THE ROOM", Vector2(center_x(160), top + 15), 160, _submit)
	go.call_deferred("grab_focus")
	_sync()


# ------------------------------------------------------------------ rows
func _label(panel: Control, x: int, y: int, text: String) -> void:
	var l := UIKit.label(text, "dark")
	l.position = Vector2(x + 8, y + (UIKit.th(20) - 8) / 2)
	panel.add_child(l)


func _seg(panel: Control, x: int, y: int, w: int, text: String, labels: Array, values: Array, initial, cb: Callable,
		max_btn: int = 44) -> SegRow:
	_label(panel, x, y, text)
	var lw := 58
	var n := labels.size()
	var bw := clampi((w - lw - 12 - (n - 1) * 3) / n, 16, max_btn)
	var seg := SegRow.new(labels, values, initial, bw, 20, 3)
	seg.position = Vector2(x + w - seg.size.x - 6, y)
	seg.value_changed.connect(func(val):
		cb.call(val)
		_sync())
	panel.add_child(seg)
	return seg


func _room_rows(panel: Control, x: int, y: int, w: int, rh: int) -> void:
	_label(panel, x, y, "NAME")
	var e := UIKit.line_edit(rs.name, w - 70, NetProtocol.MAX_ROOM_NAME, func(t): rs.name = t)
	e.position = Vector2(x + 64, y)
	panel.add_child(e)
	y += rh
	if editing:
		_label(panel, x, y, "PASSWORD: " + ("SET" if rs.locked() else "NONE"))
	else:
		_label(panel, x, y, "PASSWORD")
		var p := UIKit.line_edit(password, w - 70, NetProtocol.MAX_PASSWORD, func(t): password = t)
		p.placeholder_text = "OPTIONAL"
		p.secret = true
		p.position = Vector2(x + 64, y)
		panel.add_child(p)
	y += rh
	var fmt := 2 if rs.is_party() else (1 if rs.tournament else 0)
	_seg(panel, x, y, w, "FORMAT", ["MATCH", "TOURNEY", "PARTY"], [0, 1, 2], fmt, func(val):
		_set_format(int(val))
		_relayout(), 58)
	y += rh
	if rs.is_party():
		_label(panel, x, y, "PEOPLE")
		var st := Stepper.new(rs.capacity, 2, NetProtocol.MAX_ROOM, 110)
		st.position = Vector2(x + w - st.size.x - 6, y)
		st.value_changed.connect(func(n: int):
			rs.capacity = n
			_sync())
		panel.add_child(st)
		y += rh
		var t := UIKit.label("%d SEATS - PEOPLE BEYOND THAT WATCH" % rs.config.players, "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 16)
		t.position = Vector2(x + 8, y + 4)
		panel.add_child(t)
		return
	var caps: Array = []
	var cap_labels: Array = []
	for c in range(2, 9):
		caps.append(c)
		cap_labels.append(str(c))
	_seg(panel, x, y, w, "ROOM SIZE", cap_labels, caps, rs.capacity, func(val):
		rs.capacity = val
		if val > 2 and not rs.tournament:
			rs.spectators = true
		rs.normalize()
		_relayout(), 24)
	y += rh
	_seg(panel, x, y, w, "SPECTATORS", ["NO", "YES"], [false, true], rs.spectators, func(val):
		rs.spectators = val
		rs.normalize()
		_relayout())
	y += rh
	var who := "UP TO %d PLAYERS IN A BRACKET" % rs.capacity if rs.tournament else \
		("2 PLAYERS + %d WATCHING" % (rs.capacity - 2) if rs.capacity > 2 else "2 PLAYERS, NOBODY WATCHING")
	var s := UIKit.label(who, "dark")
	s.position = Vector2(x + 8, y + 4)
	panel.add_child(s)


func _rule_rows(panel: Control, x: int, y: int, w: int, rh: int) -> void:
	var c := rs.config
	if rs.is_party():
		_party_rows(panel, x, y, w, rh)
		return
	_seg(panel, x, y, w, "MODE", ["CLASSIC", "ADVANCED", "BATTLE"], [0, 1, 2], c.mode, func(val):
		_set_mode(val)
		_relayout(), 66)
	y += rh
	if c.mode == GameConfig.Mode.CLASSIC:
		var t := UIKit.label("CLASSIC IS 3X3, THREE IN A ROW, NO ITEMS.", "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 16)
		t.position = Vector2(x + 8, y + 6)
		panel.add_child(t)
		return
	_seg(panel, x, y, w, "BOARD", ["4X4", "5X5", "6X6", "7X7"], [4, 5, 6, 7], c.board_size, func(val):
		c.board_size = val
		c.win_length = mini(c.win_length, val)
		_relayout(), 34)
	y += rh
	var win := _seg(panel, x, y, w, "WIN LINE", ["3", "4", "5"], [3, 4, 5], c.win_length, func(val): c.win_length = val, 30)
	for wl in [3, 4, 5]:
		win.set_enabled(wl, wl <= c.board_size)
	y += rh
	var items_val := c.items_level if c.items_enabled else -1
	_seg(panel, x, y, w, "ITEMS", ["OFF", "FEW", "NORMAL", "LOTS"], [-1, 0, 1, 2], items_val, func(val):
		c.items_enabled = val >= 0
		if val >= 0:
			c.items_level = val, 40)
	y += rh
	_seg(panel, x, y, w, "DEMON", ["MILD", "WICKED", "CHAOS"], [0, 1, 2], c.demon_level, func(val): c.demon_level = val, 44)
	y += rh
	if c.mode == GameConfig.Mode.BATTLE:
		_seg(panel, x, y, w, "HEALTH", ["OFF", "3", "5", "7"], [0, 3, 5, 7], c.max_hp if c.hp_enabled else 0, func(val):
			c.hp_enabled = val > 0
			if val > 0:
				c.max_hp = val, 30)
		y += rh
		_seg(panel, x, y, w, "ENERGY", ["OFF", "ON"], [false, true], c.energy_enabled, func(val): c.energy_enabled = val, 36)


## Party rooms: seats, board and win line here; everything else in the full rules editor.
func _party_rows(panel: Control, x: int, y: int, w: int, rh: int) -> void:
	var c := rs.config
	_label(panel, x, y, "SEATS")
	var ps := Stepper.new(c.players, GameConfig.MIN_PLAYERS, GameConfig.MAX_PLAYERS, 110)
	ps.position = Vector2(x + w - ps.size.x - 6, y)
	ps.value_changed.connect(func(n: int):
		c.players = n
		c.board_size = GameConfig.recommended_size(n)
		c.win_length = GameConfig.recommended_win(c.board_size)
		if n > 2 and c.tiebreak == GameConfig.Tiebreak.SHARED:
			c.tiebreak = GameConfig.Tiebreak.RANKED
		_relayout.call_deferred())
	panel.add_child(ps)
	y += rh
	_label(panel, x, y, "BOARD")
	var bs := Stepper.new(c.board_size, GameConfig.MIN_SIZE, GameConfig.MAX_SIZE, 110, 1,
			func(n: int) -> String: return "%dX%d" % [n, n])
	bs.position = Vector2(x + w - bs.size.x - 6, y)
	bs.value_changed.connect(func(n: int):
		c.board_size = n
		c.win_length = mini(c.win_length, n)
		_relayout.call_deferred())
	panel.add_child(bs)
	y += rh
	var wins: Array = []
	for k in [3, 4, 5]:
		if k <= c.board_size:
			wins.append(k)
	_seg(panel, x, y, w, "IN A ROW", wins.map(func(k): return str(k)), wins, c.win_length, func(val): c.win_length = int(val), 30)
	y += rh
	var items := 0
	for k in c.item_pool:
		if c.item_pool[k]["on"]:
			items += 1
	var lines := "%d ITEMS - OBSTACLES %s\nTIE-BREAK %s - SAME CHARACTER %s" % [items if c.items_enabled else 0,
		"ON" if c.obstacles_enabled else "OFF", "RANKED" if c.tiebreak == GameConfig.Tiebreak.RANKED else "SHARED",
		"YES" if rs.dup_avatars else "NO"]
	var t := UIKit.label(lines, "dark", HORIZONTAL_ALIGNMENT_LEFT, w - 16)
	t.position = Vector2(x + 8, y + 2)
	panel.add_child(t)
	y += 26
	var eb := PixelButton.new("EDIT RULES", w - 12, UIKit.th(20))
	eb.position = Vector2(x + 6, y)
	eb.pressed.connect(_edit_rules)
	panel.add_child(eb)


func _edit_rules() -> void:
	_give_party_rules()
	rs.name = NetProtocol.clean_name(rs.name, NetProtocol.MAX_ROOM_NAME)
	_draft = rs
	_draft_pw = password
	Router.go("room_config", {"back": "lan_create"})


## The rules editor works on PartyDraft: hand it this room's rules...
func _give_party_rules() -> void:
	var r := PartyDraft.current()
	r.config = GameConfig.from_dict(rs.config.to_dict())
	r.config.seed_value = 0
	r.characters["allow_duplicates"] = rs.dup_avatars
	r.meme = rs.meme.duplicate()
	r.audio = rs.audio.duplicate()


## ...and take them back afterwards (seats and board stay what this screen says).
func _take_party_rules() -> void:
	var r := PartyDraft.current()
	rs.config = GameConfig.from_dict(r.config.to_dict())
	rs.config.seed_value = 0
	rs.dup_avatars = bool(r.characters.get("allow_duplicates", false))
	rs.meme = RoomSettings.clean_meme(r.meme)
	rs.audio = RoomSettings.clean_audio(r.audio)
	rs.capacity = clampi(maxi(rs.capacity, rs.config.players), NetProtocol.MIN_CAPACITY, NetProtocol.MAX_ROOM)
	rs.normalize()


func _set_format(f: int) -> void:
	if f == 2:
		if not rs.is_party():
			_plain_config = rs.config
			var r := PartyDraft.current()
			rs.config = GameConfig.from_dict(r.config.to_dict())
			rs.config.seed_value = 0
			rs.dup_avatars = bool(r.characters.get("allow_duplicates", false))
			rs.capacity = clampi(maxi(rs.capacity, rs.config.players), NetProtocol.MIN_CAPACITY, NetProtocol.MAX_ROOM)
		rs.tournament = false
	else:
		if rs.is_party():
			rs.config = _plain_config if _plain_config != null else GameConfig.advanced(5, 4)
			rs.capacity = mini(rs.capacity, NetProtocol.MAX_CAPACITY)
		rs.tournament = f == 1
	rs.normalize()


func _rule_count() -> int:
	if rs.is_party():
		return 5
	match rs.config.mode:
		GameConfig.Mode.CLASSIC: return 2
		GameConfig.Mode.BATTLE: return 7
	return 5


func _set_mode(m: int) -> void:
	var c := rs.config
	if m == GameConfig.Mode.CLASSIC:
		var keep := c.to_dict()
		rs.config = GameConfig.classic()
		rs.config.items_level = int(keep["items_level"])
		rs.config.demon_level = int(keep["demon_level"])
		return
	if c.mode == GameConfig.Mode.CLASSIC:
		c.board_size = 5
		c.win_length = 4
	c.mode = m
	if m == GameConfig.Mode.BATTLE:
		if not c.hp_enabled and not c.energy_enabled:
			c.hp_enabled = true
			c.energy_enabled = true
	else:
		c.hp_enabled = false
		c.energy_enabled = false


func _sync() -> void:
	if _note == null:
		return
	var err := rs.validate()
	if _note_text != "":
		_note.text = _note_text
		UIKit.tint(_note, UIKit.BAD)
	elif err != "":
		_note.text = err.to_upper()
		UIKit.tint(_note, UIKit.BAD)
	else:
		var c := rs.config
		if rs.is_party():
			_note.text = "PARTY - %d SEATS - %dX%d - %d IN A ROW" % [c.players, c.board_size, c.board_size, c.win_length]
		else:
			_note.text = "%s - %dX%d - %d IN A ROW%s" % [["CLASSIC", "ADVANCED", "BATTLE"][c.mode], c.board_size, c.board_size,
				c.win_length, " - TOURNAMENT" if rs.tournament else ""]
		UIKit.tint(_note, Color.WHITE)


func _submit() -> void:
	rs.name = NetProtocol.clean_name(rs.name, NetProtocol.MAX_ROOM_NAME)
	rs.normalize()
	var err := rs.validate()
	if err == "" and editing:
		err = Net.session.update_settings(rs)
		if err == "":
			Net.save_room(rs)
			Router.go("lan_lobby")
			return
	elif err == "":
		rs.set_password(password.strip_edges())
		Net.save_room(rs)
		err = Net.session.host(rs, Net.profile_name(), Net.profile_avatar())
		if err == "":
			Router.go("lan_lobby")
			return
	AudioManager.play("invalid")
	_note_text = err.to_upper()
	_sync()
	_note_text = ""
