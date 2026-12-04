extends "res://tests/test_case.gd"
## Party screens and the zoomable board: every screen at every test viewport, touch sizes, the HUD
## never covering the board, and the board camera (fit, zoom about a point, pan limits, tap vs drag,
## touch zoom-in, follow).

const VIEWPORTS := [
	Vector2i(640, 360), Vector2i(512, 384), Vector2i(683, 384), Vector2i(480, 300), Vector2i(800, 450),
	Vector2i(390, 844), Vector2i(320, 520), Vector2i(360, 640), Vector2i(384, 683),
]


func _rules(n: int, size: int, hp: bool = true) -> Dictionary:
	var r := RuleSet.builtin("CHAOS PARTY")
	r.config.players = n
	r.config.board_size = size
	r.config.win_length = GameConfig.recommended_win(size)
	r.config.hp_enabled = hp
	r.config.energy_enabled = hp
	r.config.seed_value = 11
	return r.to_dict()


func _seats(n: int) -> Array:
	var out: Array = []
	for k in n:
		out.append({"name": "PLAYER %d" % (k + 1), "cpu": k > 0, "level": 1, "avatar": k})
	return out


func _screens() -> Array:
	var out: Array = [["party_setup", {}]]
	for t in 6:
		out.append(["room_config", {"rules": _rules(4, 10), "_tab": t}])
	out.append(["party_game_screen", {"rules": _rules(2, 7), "seats": _seats(2)}])
	out.append(["party_game_screen", {"rules": _rules(4, 10), "seats": _seats(4)}])
	out.append(["party_game_screen", {"rules": _rules(8, 20), "seats": _seats(8)}])
	out.append(["party_game_screen", {"rules": _rules(6, 14, false), "seats": _seats(6)}])
	return out


func _make(name: String, args: Dictionary, vp: Vector2i) -> Control:
	if args.has("_tab"):
		load("res://scenes/room_config.gd").tab = int(args["_tab"])
	var script = load("res://scenes/%s.gd" % name)
	var s: Control = script.new()
	if s.has_method("setup"):
		s.call("setup", args)
	Router.vp = vp
	UIKit.touch = vp.y > vp.x
	s.size = Vector2(vp)
	Router.add_child(s)
	return s


func _drop(s: Node) -> void:
	Router.remove_child(s)
	s.free()


## Controls that must be on screen. Rows inside a scrolling form only need to fit its width
## (they may be scrolled out of view vertically); the form itself must be on screen.
func _collect(node: Node, out: Array, in_form: Array) -> void:
	for c in node.get_children():
		if not (c is Control) or not c.visible:
			continue
		if c is ScrollForm:
			out.append(c)
			_collect(c, in_form, in_form)
			continue
		if c is PixelButton or c is PartyBoard or c is NinePatchRect or c is LineEdit:
			out.append(c)
		_collect(c, out, in_form)


func _outside(vp: Vector2i, controls: Array) -> Array:
	var bad: Array = []
	for c in controls:
		var r: Rect2 = c.get_global_rect()
		if r.position.x < -1 or r.position.y < -1 or r.end.x > vp.x + 1 or r.end.y > vp.y + 1:
			bad.append("%s '%s' %s" % [c.get_class(), str(c.get("text")) if c.get("text") != null else "", str(r)])
	return bad


## Rows in a scrolling form must stay inside the form's width (not just the screen).
func _too_wide(form_controls: Array, _vp: Vector2i) -> Array:
	var bad: Array = []
	for c in form_controls:
		var r: Rect2 = c.get_global_rect()
		var f: Control = c.get_parent()
		while f != null and not (f is ScrollForm):
			f = f.get_parent()
		var fr: Rect2 = f.get_global_rect() if f != null else Rect2(0, 0, 99999, 99999)
		if r.position.x < fr.position.x - 1 or r.end.x > fr.end.x + 1:
			bad.append("%s '%s' %s" % [c.get_class(), str(c.get("text")) if c.get("text") != null else "", str(r)])
	return bad


func test_party_screens_fit_every_viewport() -> void:
	for vp in VIEWPORTS:
		for entry in _screens():
			var s := _make(entry[0], entry[1], vp)
			var label := "%s %s" % [entry[0], str(entry[1].get("_tab", entry[1].get("seats", []).size()))]
			check(s.content != null and s.content.get_child_count() > 0, "%s builds at %s" % [label, str(vp)])
			var controls: Array = []
			var form: Array = []
			_collect(s.content, controls, form)
			var bad := _outside(vp, controls)
			check(bad.is_empty(), "%s at %s: off-screen %s" % [label, str(vp), str(bad.slice(0, 3))])
			var wide := _too_wide(form, vp)
			check(wide.is_empty(), "%s at %s: too wide %s" % [label, str(vp), str(wide.slice(0, 3))])
			if vp.y > vp.x:
				for c in controls + form:
					if c is PixelButton:
						check(c.size.y >= 44.0, "%s button '%s' at %s is %d tall" % [label, c.text, str(vp), c.size.y])
			_drop(s)
	UIKit.touch = false


func test_party_hud_never_covers_the_board() -> void:
	for vp in VIEWPORTS:
		for n in [2, 4, 8]:
			var size := GameConfig.recommended_size(n)
			var s := _make("party_game_screen", {"rules": _rules(n, size), "seats": _seats(n)}, vp)
			var br: Rect2 = s.board.get_global_rect()
			check(br.size.x >= 100 and br.size.y >= 100, "board window is usable at %s (%s)" % [str(vp), str(br.size)])
			var hud: Array = []
			var form: Array = []
			_collect(s.hud, hud, form)
			for c in hud:
				var inter: Rect2 = c.get_global_rect().intersection(br)
				check(inter.size.x <= 1.0 or inter.size.y <= 1.0, "%dp at %s: HUD %s %s covers the board %s" % [n, str(vp),
						c.get_class(), str(c.get_global_rect()), str(br)])
			_drop(s)
	UIKit.touch = false


func test_whole_board_is_visible_when_the_match_starts() -> void:
	for vp in VIEWPORTS:
		for n in [2, 3, 4, 6, 8]:
			var size := GameConfig.recommended_size(n)
			var area := PartyHud.area_for(vp, n)
			var k := PartyBoard.fit_index(size, Vector2(area.size))
			var px := PartyBoard.board_px_for(size, PartyBoard.ZOOM[k])
			check(px <= mini(area.size.x, area.size.y), "%dx%d fits at %s (cell %d, %d px in %s)" % [size, size, str(vp),
					PartyBoard.ZOOM[k], px, str(area.size)])


func _board(n: int, area: Vector2) -> PartyBoard:
	var b := PartyBoard.new()
	b.size = area
	var c := GameController.new(GameConfig.party(4, n))
	b.setup(n, c.public_view())
	return b


func test_camera_cell_mapping_round_trips_at_every_zoom() -> void:
	var b := _board(20, Vector2(300, 260))
	for k in PartyBoard.ZOOM.size():
		b.zoom_to(k, Vector2(150, 130))
		for i in [0, 19, 210, 399, 137]:
			var c := b.center_of(i)
			eq(b.cell_at(c), i, "zoom %d: cell %d maps back" % [PartyBoard.ZOOM[k], i])
		var bp := b.board_px()
		if bp > 300:
			check(b.origin.x <= 0 and b.origin.x + bp >= 300, "zoom %d: no gap at the sides" % PartyBoard.ZOOM[k])
		else:
			eq(b.origin.x, roundf((300 - bp) / 2.0), "zoom %d: centred across" % PartyBoard.ZOOM[k])
		if bp > 260:
			check(b.origin.y <= 0 and b.origin.y + bp >= 260, "zoom %d: no gap top/bottom" % PartyBoard.ZOOM[k])
		check(b.origin == b.origin.round(), "zoom %d: whole-pixel origin" % PartyBoard.ZOOM[k])
	b.free()


func test_zoom_keeps_the_cell_under_the_pointer() -> void:
	var b := _board(20, Vector2(300, 260))
	b.zoom_to(3, Vector2(150, 130))
	var p := Vector2(200, 100)
	var under := b.cell_at(p)
	b.zoom_step(1, p)
	var after := b.cell_at(p)
	var d := absi(after % 20 - under % 20) + absi(after / 20 - under / 20)
	check(d <= 1, "zooming in keeps (almost) the same cell under the pointer (%d -> %d)" % [under, after])
	b.zoom_step(-1, p)
	b.free()


func _click(b: PartyBoard, pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	b._gui_input(e)


func _move(b: PartyBoard, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.relative = rel
	b._gui_input(e)


func test_tap_plays_and_drag_pans() -> void:
	var b := _board(20, Vector2(300, 260))
	b.zoom_to(6, Vector2(150, 130))   # 36 px cells: bigger than the window
	var got: Array = []
	b.cell_pressed.connect(func(i): got.append(i))
	b.follow(210)
	var p := b.center_of(210)
	_click(b, p, true)
	_click(b, p, false)
	eq(got, [210], "a tap plays the tapped cell")
	var before := b.origin
	_click(b, Vector2(150, 130), true)
	_move(b, Vector2(170, 130), Vector2(20, 0))
	_move(b, Vector2(190, 140), Vector2(20, 10))
	_click(b, Vector2(190, 140), false)
	eq(got.size(), 1, "a drag never plays a cell")
	check(b.origin != before, "a drag pans the board")
	b.free()


func test_touch_tap_on_a_tiny_board_zooms_in_first() -> void:
	var b := _board(20, Vector2(300, 300))
	b.touch_zoom = true
	b.fit()
	check(b.cell < PartyBoard.MIN_TOUCH_CELL, "20x20 overview uses small cells (%d)" % b.cell)
	var got: Array = []
	b.cell_pressed.connect(func(i): got.append(i))
	var target := 210
	var p := b.center_of(target)
	_click(b, p, true)
	_click(b, p, false)
	eq(got.size(), 0, "first tap only zooms in")
	check(b.cell >= PartyBoard.MIN_TOUCH_CELL, "zoomed in to a touchable size (%d)" % b.cell)
	check(b.is_visible_cell(target), "the tapped cell is still on screen")
	var p2 := b.center_of(target)
	_click(b, p2, true)
	_click(b, p2, false)
	eq(got, [target], "second tap plays it")
	b.free()


func test_follow_brings_moves_into_view() -> void:
	var b := _board(20, Vector2(240, 200))
	b.zoom_to(PartyBoard.ZOOM.size() - 1)
	for i in [0, 399, 19, 380, 205]:
		b.follow(i)
		check(b.is_visible_cell(i), "cell %d followed into view" % i)
	b.free()


func test_scroll_form_drag_does_not_press_buttons_and_remembers_position() -> void:
	var f := ScrollForm.new(Vector2(200, 100), "t_form")
	Router.add_child(f)
	var pressed := [0]
	var btn := PixelButton.new("X", 180, 24)
	btn.position = Vector2(10, 10)
	btn.pressed.connect(func(): pressed[0] += 1)
	f.body.add_child(btn)
	f.finish(600)
	eq(f.max_scroll(), 500.0, "scroll range")
	f.scroll_to(120)
	eq(f.scroll, 120.0, "scrolled")
	var f2 := ScrollForm.new(Vector2(200, 100), "t_form")
	Router.add_child(f2)
	f2.finish(600)
	eq(f2.scroll, 120.0, "a rebuilt form keeps its place")
	f2.scroll_to(9999)
	eq(f2.scroll, 500.0, "clamped at the end")
	Router.remove_child(f)
	Router.remove_child(f2)
	f.free()
	f2.free()
	UIKit.scroll_drag = true
	btn = PixelButton.new("Y", 50, 20)
	var hits := [0]
	btn.pressed.connect(func(): hits[0] += 1)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(5, 5)
	btn._gui_input(down)
	var up := down.duplicate()
	up.pressed = false
	btn._gui_input(up)
	eq(hits[0], 0, "the release that ends a scroll drag does not press")
	UIKit.scroll_drag = false
	btn._gui_input(down)
	btn._gui_input(up)
	eq(hits[0], 1, "a normal tap presses")
	btn.free()


func test_ranking_panel_fits_with_eight_players() -> void:
	var seats := _seats(8)
	for vp in VIEWPORTS:
		UIKit.touch = vp.y > vp.x
		var o := RankingPanel.new(vp, "PLAYER 3 WINS!", "A LINE OF 5!", seats, [3, 1, 5, 2, 8, 7, 4, 6],
				{4: "OUT", 6: "OUT"}, [], "TURNS 120 - ROUNDS 15 - ITEMS 9", true)
		Router.add_child(o)
		var controls: Array = []
		var form: Array = []
		_collect(o, controls, form)
		var bad := _outside(vp, controls)
		check(bad.is_empty(), "ranking at %s overflows: %s" % [str(vp), str(bad.slice(0, 3))])
		Router.remove_child(o)
		o.free()
	UIKit.touch = false


func test_play_menu_offers_party() -> void:
	var s := _make("play_menu", {}, Vector2i(640, 360))
	var found := false
	var stack: Array = [s.content]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label and n.text == "PARTY":
			found = true
		stack.append_array(n.get_children())
	check(found, "PLAY menu has a PARTY card")
	_drop(s)


# ------------------------------------------------------------------ LAN party screens
## A party room on the app's session (no sockets): `people` humans (the first is the host), CPUs in the
## next seats, the rest open.
func _fake_party(host: bool, seats: int, people: int, cpus: int, countdown: int = 0, in_match: bool = false) -> void:
	var ns: NetSession = Net.session
	ns._shutdown()
	ns.role = NetSession.Role.HOST if host else NetSession.Role.CLIENT
	ns.slot = 0
	ns.host_ip = "192.168.1.20"
	ns.host_port = NetProtocol.GAME_PORTS[0]
	var r := RoomSettings.new()
	r.name = "SAKURA PARTY"
	r.config = GameConfig.party(seats)
	r.capacity = 12
	r.normalize()
	ns.room = r
	var names := ["AYA", "BO", "CYRUS", "DANIELA", "EMI", "FUMIKO", "GEN", "HARUTO", "IORI", "JIN"]
	ns.members = []
	for i in people:
		ns.members.append({"mid": i + 1, "name": names[i], "avatar": i, "seat": i + 1 if i < seats else 0,
			"ready": i % 2 == 1, "host": i == 0, "online": i != 3, "ping": [0, 12, 95, -1, 30][i % 5]})
	ns.cpus = {}
	for k in cpus:
		var s := people + k + 1
		if s <= seats:
			ns.cpus[s] = {"name": "CPU %d" % s, "avatar": 8 - 1 - k, "level": k % 3}
	ns.my_mid = 1 if host else 2
	ns.countdown = countdown
	ns.phase = NetSession.PHASE_MATCH if in_match else NetSession.PHASE_LOBBY
	if in_match:
		var cfg := GameConfig.party(seats)
		cfg.board_size = GameConfig.recommended_size(seats)
		cfg.win_length = GameConfig.recommended_win(cfg.board_size)
		var mh := MatchHost.new(cfg)
		var nm := {}
		var av := {}
		var mids := {}
		var cpu := {}
		for p in range(1, seats + 1):
			nm[p] = ns.cpus[p]["name"] if ns.cpus.has(p) else (names[p - 1] if p <= people else "CPU %d" % p)
			av[p] = p - 1
			mids[p] = 0 if ns.cpus.has(p) else p
			if ns.cpus.has(p):
				cpu[p] = ns.cpus[p]["level"]
		ns.match_info = {"names": nm, "mids": mids, "avatars": av, "cpu": cpu, "label": "", "party": true,
			"players": seats, "snapshot": mh.snapshot()}


func _party_lan_screens() -> Array:
	return [
		["lan_create", {"tab": 0}, "create"], ["lan_create", {"tab": 1}, "create"],
		["lan_lobby", {}, "host2"], ["lan_lobby", {}, "host4"], ["lan_lobby", {}, "host8"], ["lan_lobby", {}, "guest8"],
		["lan_lobby", {}, "guest4"], ["lan_lobby", {}, "count"], ["lan_lobby", {}, "spec"],
		["net_party_screen", {}, "match2"], ["net_party_screen", {}, "match8"],
	]


func _prepare_lan(kind: String) -> void:
	match kind:
		"create":
			Net.session._shutdown()
			var rs := RoomSettings.new()
			rs.config = GameConfig.party(6)
			rs.capacity = 10
			rs.normalize()
			Net.save_room(rs)
		"host2": _fake_party(true, 2, 2, 0)
		"host4": _fake_party(true, 4, 3, 1)
		"host8": _fake_party(true, 8, 5, 2)
		"guest8": _fake_party(false, 8, 8, 0)
		"guest4": _fake_party(false, 4, 2, 1)
		"count": _fake_party(true, 6, 6, 0, 2)
		"spec": _fake_party(false, 8, 10, 0)
		"match2": _fake_party(false, 2, 2, 0, 0, true)
		"match8": _fake_party(true, 8, 4, 4, 0, true)


func test_lan_party_screens_fit_every_viewport() -> void:
	for vp in VIEWPORTS:
		for entry in _party_lan_screens():
			_prepare_lan(entry[2])
			var s := _make(entry[0], entry[1], vp)
			var label := "%s/%s" % [entry[0], entry[2]]
			check(s.content != null and s.content.get_child_count() > 0, "%s builds at %s" % [label, str(vp)])
			if s.has_method("_rebuild"):
				s._rebuild()
			var controls: Array = []
			var form: Array = []
			_collect(s.content, controls, form)
			var bad := _outside(vp, controls)
			check(bad.is_empty(), "%s at %s: off-screen %s" % [label, str(vp), str(bad.slice(0, 3))])
			var wide := _too_wide(form, vp)
			check(wide.is_empty(), "%s at %s: too wide %s" % [label, str(vp), str(wide.slice(0, 3))])
			if vp.y > vp.x:
				for c in controls + form:
					if c is PixelButton:
						check(c.size.y >= 44.0, "%s button '%s' at %s is %d tall" % [label, c.text, str(vp), c.size.y])
			_drop(s)
	UIKit.touch = false
	Net.session._shutdown()


func test_lan_party_overlays_fit() -> void:
	var link := NetProtocol.join_link("192.168.100.200", 47156, "ABCD-EFGH")
	check(QrCode.encode(link, "M") != null, "the join link fits a QR code")
	for vp in VIEWPORTS:
		UIKit.touch = vp.y > vp.x
		var panels: Array = [
			QrPanel.new(vp, link, "ABCD-EFGH", "192.168.100.200:47156"),
			InfoPanel.new(vp, "ROOM RULES", LanLobbyRules.text(GameConfig.party(8), false)),
		]
		for o in panels:
			Router.add_child(o)
			var controls: Array = []
			var form: Array = []
			_collect(o, controls, form)
			var bad := _outside(vp, controls)
			check(bad.is_empty(), "%s at %s: off-screen %s" % [o.get_class(), str(vp), str(bad.slice(0, 3))])
			Router.remove_child(o)
			o.free()
	UIKit.touch = false


func test_character_picker_opens_from_the_lobby_and_party_setup() -> void:
	# lobby: tapping your own row opens the picker; what others use is greyed out
	_fake_party(true, 6, 6, 1)
	var s := _make("lan_lobby", {}, Vector2i(640, 360))
	var mine := {"seat": 1, "kind": "human", "mid": Net.session.my_mid, "avatar": 0, "name": "AYA"}
	s._seat_tapped(mine)
	var picker: CharacterPicker = null
	for c in s.get_children():
		if c is CharacterPicker:
			picker = c
	check(picker != null, "tapping your own seat opens the character select")
	if picker != null:
		var greyed := 0
		for id in CharacterRegistry.COUNT:
			if picker.is_taken(id):
				greyed += 1
		check(greyed >= 1, "characters used by other seats are greyed out (%d)" % greyed)
		check(not picker.is_taken(0), "your own character is not greyed out")
		picker.closed.emit()
		check(s._overlay == null, "closing it clears the overlay")
	_drop(s)
	# local party setup: the character button opens the picker and a pick changes the seat
	PartyDraft.rules = null
	var ps := _make("party_setup", {}, Vector2i(640, 360))
	var seats := PartyDraft.seats_for(PartyDraft.current().config.players)
	var holder := Sprite2D.new()
	holder.hframes = CharacterRegistry.COUNT
	ps._pick_character(0, seats[0], holder)
	var found: CharacterPicker = null
	for c in ps.get_children():
		if c is CharacterPicker:
			found = c
	check(found != null, "party setup opens the character select")
	if found != null:
		var wanted := 8 if not found.is_taken(8) else 7
		found._select(wanted, false)
		found._on_pick()
		eq(int(seats[0]["avatar"]), wanted, "picking changes the seat's character")
		eq(holder.frame, wanted, "and its portrait")
	holder.free()
	_drop(ps)
	UIKit.touch = false


func test_lan_party_seat_list_shows_everyone() -> void:
	_fake_party(true, 8, 5, 2)
	var s := _make("lan_lobby", {}, Vector2i(640, 360))
	var texts: Array = []
	var stack: Array = [s.content]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			texts.append(n.text)
		stack.append_array(n.get_children())
	var all := " | ".join(texts)
	for must in ["AYA", "AYA (YOU)", "CPU 6", "CPU 7", "SEAT 8 - OPEN", "START!", "PARTY - 8 SEATS"]:
		check(all.contains(must), "lobby shows '%s'" % must)
	_drop(s)
	_fake_party(true, 6, 6, 0, 2)
	var c := _make("lan_lobby", {}, Vector2i(640, 360))
	var ct: Array = []
	stack = [c.content]
	while not stack.is_empty():
		var n2: Node = stack.pop_back()
		if n2 is Label:
			ct.append(n2.text)
		stack.append_array(n2.get_children())
	check("GET READY!" in ct and "2" in ct, "the countdown is on screen")
	check(" | ".join(ct).contains("RULES ARE LOCKED"), "and says the rules are locked")
	var lock := false
	stack = [c.content]
	while not stack.is_empty():
		var n3: Node = stack.pop_back()
		if n3 is Sprite2D and n3.texture != null and str(n3.texture.resource_path).contains("icon_lock"):
			lock = true
		stack.append_array(n3.get_children())
	check(lock, "a lock icon is shown while the rules are locked")
	_drop(c)
	Net.session._shutdown()
