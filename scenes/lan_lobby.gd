extends NetScreen
## The room before (and between) matches: who is here, their avatars, seats, ready marks and
## connection. Only the host can move people between seats, remove them, change the settings and
## start; everyone else marks themselves ready.

const SEAT_TAGS := {0: "WATCHING", 1: "PLAYS X", 2: "PLAYS O", 3: "IN THE BRACKET"}


var _bars_shown: String = ""
var _overlay: Control = null


func _ready() -> void:
	super()
	_link(session.pings_updated, _on_pings)
	_link(session.rejected, func(e: String): toast(e.to_upper()))
	call_deferred("_on_changed")


## Pings arrive every 2 s; rebuild only when someone's signal bars actually change.
func _on_pings() -> void:
	if _bars() != _bars_shown:
		refresh()


func _bars() -> String:
	var out := ""
	for m in session.members:
		out += ConnIndicator.bars_for(int(m.get("ping", 0))) + ","
	return out


func build_content(v: Vector2i) -> void:
	_bars_shown = _bars()
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(confirm_leave)
	if not session.is_active():
		return
	var wide := v.x > v.y
	add_title(UIKit.short_name(session.room.name, NetProtocol.MAX_ROOM_NAME), 6)
	if session.room.is_party():
		_build_party(v)
		return
	var c := session.room.config
	var mode: String = ["CLASSIC", "ADVANCED", "BATTLE"][c.mode]
	var items: String = "NO ITEMS" if c.mode == GameConfig.Mode.CLASSIC or not c.items_enabled else "ITEMS " + ["FEW", "NORMAL", "LOTS"][c.items_level]
	var code := RoomCode.pretty(session.room_code())
	var lines := [
		"ROOM CODE %s   %s" % [code, session.address()],
		"%s%s %dX%d - %d IN A ROW%s - %d/%d HERE" % ["TOURNEY - " if session.room.tournament else "", mode,
			c.board_size, c.board_size, c.win_length, (" - " + items) if wide else "", session.members.size(), session.room.capacity],
	]
	var y := 43
	var sw := mini(v.x - 12, maxi(UIKit.text_width(lines[0]), UIKit.text_width(lines[1])) + 24)
	var nl := 0
	for t in lines:
		nl += maxi(1, ceili(UIKit.text_width(t) / float(sw - 16)))
	var strip := UIKit.panel("wood", Vector2(sw, 12 + nl * 11))
	strip.position = UIKit.snap(Vector2(center_x(sw), y))
	content.add_child(strip)
	var ly := 6
	for i in lines.size():
		var l := UIKit.label(lines[i], "light", HORIZONTAL_ALIGNMENT_CENTER, sw - 16)
		l.position = Vector2(8, ly)
		if i == 0:
			UIKit.tint(l, UIKit.GOLD)
		strip.add_child(l)
		ly += 11 * maxi(1, ceili(UIKit.text_width(lines[i]) / float(sw - 16)))
	y += int(strip.size.y) + 4
	# members
	var n := session.members.size()
	var rh := UIKit.th(34)
	var cols := 2 if wide and n > 4 else 1
	var per_col := ceili(n / float(cols))
	var pw := mini(620 if cols == 2 else 400, v.x - 12)
	var ph := 10 + maxi(1, per_col) * (rh + 2) + 6
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), y))
	content.add_child(panel)
	var colw := (pw - 12 - (cols - 1) * 6) / cols
	for i in n:
		var col := i / per_col
		var row := i % per_col
		_member_row(panel, session.members[i], Vector2(6 + col * (colw + 6), 8 + row * (rh + 2)), colw, rh)
	y += ph + 6
	_bottom(v, y)
	add_net_chrome(v)


func _member_row(panel: Control, m: Dictionary, pos: Vector2, w: int, h: int) -> void:
	var mid := int(m["mid"])
	var mine := mid == session.my_mid
	var row: Control
	if session.is_host():
		# the host taps a row to seat, unseat or remove that person
		var b := PixelButton.new("", w, h)
		b.pressed.connect(_member_menu.bind(m.duplicate()))
		row = b
	else:
		row = UIKit.holder(Vector2(w, h))
	row.position = pos
	panel.add_child(row)
	var light := session.is_host()
	var a := UIKit.avatar(int(m["avatar"]), Vector2(3, (h - 32) / 2))
	if not m["online"]:
		a.modulate = Color(1, 1, 1, 0.4)
	row.add_child(a)
	var nm := UIKit.label(str(m["name"]) + (" (YOU)" if mine else ""), "light" if light else "dark")
	nm.position = Vector2(39, h / 2 - 11)
	if mine:
		UIKit.tint(nm, UIKit.GOLD if light else Color(0.75, 0.4, 0.1))
	row.add_child(nm)
	if m["host"]:
		row.add_child(UIKit.icon("crown", Vector2(39 + UIKit.text_width(nm.text, "light" if light else "dark") + 3, h / 2 - 15)))
	var seat := int(m["seat"])
	var tag: String = SEAT_TAGS.get(seat, "")
	if not m["online"]:
		tag = "RECONNECTING..."
	elif m["host"] and seat != 0:
		tag += " - HOST"
	elif seat != 0:
		tag += " - " + ("READY" if m["ready"] else "NOT READY")
	var tg := UIKit.label(tag, "light" if light else "dark")
	tg.position = Vector2(39, h / 2 + 1)
	if m["ready"] and seat != 0:
		tg.modulate = Color(0.6, 0.95, 0.5) if light else Color(0.25, 0.5, 0.2)
	else:
		tg.modulate = UIKit.DIM if light else Color(0.5, 0.38, 0.3)
	row.add_child(tg)
	var ms := int(m.get("ping", 0))
	var bars := "offline" if not m["online"] else ("bars_3" if m["host"] else ConnIndicator.bars_for(ms))
	row.add_child(UIKit.icon(bars, Vector2(w - 22, (h - 16) / 2)))
	if m["ready"] and seat != 0 and not m["host"]:
		row.add_child(UIKit.icon("check", Vector2(w - 40, (h - 16) / 2)))


func _member_menu(m: Dictionary) -> void:
	var mid := int(m["mid"])
	var opts: Array = []
	if session.room.tournament:
		opts = [["PLAY", NetProtocol.SEAT_ENTRANT], ["WATCH", 0]]
	else:
		opts = [["X", 1], ["O", 2]]
		if session.room.spectators:
			opts.append(["WATCH", 0])
	if mid != session.my_mid:
		opts.append(["REMOVE", -1])
	opts.append(["BACK", -2])
	var captions: Array = []
	for o in opts:
		captions.append(o[0])
	var dlg := NetDialog.new(vp, "%s: PICK A SEAT%s" % [m["name"], "" if mid == session.my_mid else " OR REMOVE THEM"], -1.0, captions)
	add_child(dlg)
	dlg.chosen.connect(func(i: int):
		dlg.queue_free()
		var v: int = opts[i][1]
		if v == -1:
			_kick(mid, str(m["name"]))
		elif v >= 0:
			var err := session.set_seat(mid, v)
			if err != "":
				toast(err.to_upper()))


func _bottom(v: Vector2i, y: int) -> void:
	var bh := UIKit.th(24)
	var status := ""
	if session.is_host():
		var bw := 120
		var start := add_button("START!", Vector2(center_x(2 * bw + 8), y), bw, _start)
		start.disabled = not session.can_start()
		add_button("SETTINGS", Vector2(center_x(2 * bw + 8) + bw + 8, y), bw, func(): Router.go("lan_create", {"edit": true}))
		status = session.start_blocker()
		if status == "":
			status = "EVERYONE IS READY!"
		if not start.disabled:
			start.call_deferred("grab_focus")
	else:
		var me := session.me()
		if int(me.get("seat", 0)) != 0:
			var ready: bool = me.get("ready", false)
			var rb := add_button("NOT READY" if ready else "READY!", Vector2(center_x(150), y), 150,
				func(): session.set_ready(not ready))
			rb.selected = ready
			rb.call_deferred("grab_focus")
			status = "WAITING FOR THE HOST TO START" if ready else "TAP READY WHEN YOU ARE SET"
		else:
			status = "YOU ARE WATCHING. ENJOY THE TEA."
	var l := UIKit.label(status, "light", HORIZONTAL_ALIGNMENT_CENTER)
	l.size = Vector2(v.x, 10)
	l.position = Vector2(0, y + bh + 4)
	content.add_child(l)


func _kick(mid: int, name: String) -> void:
	var dlg := ConfirmDialog.new(vp, "REMOVE %s FROM THE ROOM?" % name)
	add_child(dlg)
	if await dlg.ask():
		session.kick(mid)


func _start() -> void:
	if not session.start():
		AudioManager.play("invalid")
		toast(session.start_blocker())


# ================================================================== party lobby
func _build_party(v: Vector2i) -> void:
	var wide := v.x > v.y
	var c := session.room.config
	var locked := session.countdown > 0
	var code := RoomCode.pretty(session.room_code())
	var lines := ["ROOM CODE %s   %s" % [code, session.address()],
		"PARTY - %d SEATS - %dX%d - %d IN A ROW - %d HERE" % [c.players, c.board_size, c.board_size, c.win_length, session.members.size()]]
	var y := 43
	var sw := mini(v.x - 12, maxi(UIKit.text_width(lines[0]), UIKit.text_width(lines[1])) + 44)
	var nl := 0
	for t in lines:
		nl += maxi(1, ceili(UIKit.text_width(t) / float(sw - 36)))
	var strip := UIKit.panel("wood", Vector2(sw, 12 + nl * 11))
	strip.position = UIKit.snap(Vector2(center_x(sw), y))
	content.add_child(strip)
	var ly := 6
	for i in lines.size():
		var l := UIKit.label(lines[i], "light", HORIZONTAL_ALIGNMENT_CENTER, sw - 36)
		l.position = Vector2(18, ly)
		if i == 0:
			UIKit.tint(l, UIKit.GOLD)
		strip.add_child(l)
		ly += 11 * maxi(1, ceili(UIKit.text_width(lines[i]) / float(sw - 36)))
	if locked:
		strip.add_child(UIKit.icon("lock", Vector2(sw - 22, (int(strip.size.y) - 16) / 2)))
	y += int(strip.size.y) + 4
	# bottom block first: the seat list takes whatever is left
	var bh := UIKit.th(24)
	var by := v.y - bh - 24
	var seats := session.party_seats()
	var n := seats.size()
	var cols := 2 if wide and n > 4 else 1
	var rh := UIKit.th(34)
	var per_col := ceili(n / float(cols))
	var pw := mini(620 if cols == 2 else 400, v.x - 12)
	var want := 10 + per_col * (rh + 2) + 6
	var watchers := _watchers_text()
	var wl := 12 if watchers != "" else 0
	var ph := mini(want, by - y - 4 - wl)
	ph = maxi(ph, 60)
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), y))
	content.add_child(panel)
	var inner_w := pw - 12
	var holder: Control = panel
	var ox := 6
	var oy := 8
	if want > ph:
		var form := ScrollForm.new(Vector2(inner_w, ph - 12), "party_lobby")
		form.position = Vector2(6, 6)
		panel.add_child(form)
		holder = form.body
		ox = 0
		oy = 2
		form.finish(want - 10)
	var colw := (inner_w - (cols - 1) * 6) / cols
	for i in n:
		var col := i / per_col
		var row := i % per_col
		_seat_row(holder, seats[i], Vector2(ox + col * (colw + 6), oy + row * (rh + 2)), colw, rh)
	y += ph + 2
	if watchers != "":
		var wlb := UIKit.label(watchers, "light", HORIZONTAL_ALIGNMENT_CENTER, v.x - 12)
		wlb.size = Vector2(v.x - 12, 10)
		wlb.position = Vector2(6, y)
		content.add_child(wlb)
	_party_buttons(v, by, bh, locked)
	add_net_chrome(v)
	if locked:
		_countdown_banner(v, y, by)


func _watchers_text() -> String:
	var names: Array = []
	for m in session.members:
		if int(m["seat"]) == 0:
			names.append(str(m["name"]))
	if names.is_empty():
		return ""
	return UIKit.short_name("WATCHING: " + ", ".join(names), 60)


func _seat_row(parent: Control, seat: Dictionary, pos: Vector2, w: int, h: int) -> void:
	var s := int(seat["seat"])
	var kind := str(seat["kind"])
	var mine := kind == "human" and int(seat["mid"]) == session.my_mid
	var b := PixelButton.new("", w, h)
	b.position = pos
	b.pressed.connect(_seat_tapped.bind(seat.duplicate()))
	parent.add_child(b)
	b.add_child(SeatStyle.symbol(s, Vector2(5, (h - 12) / 2)))
	if kind == "open":
		var o := UIKit.label("SEAT %d - OPEN" % s, "light")
		o.position = Vector2(26, h / 2 - 10)
		UIKit.tint(o, UIKit.DIM)
		b.add_child(o)
		var hint := "TAP TO ADD A CPU OR SIT" if session.is_host() else "TAP TO SIT HERE"
		var hl := UIKit.label(hint, "light")
		hl.position = Vector2(26, h / 2 + 1)
		UIKit.tint(hl, UIKit.DIM)
		b.add_child(hl)
		return
	var a := UIKit.avatar(int(seat["avatar"]), Vector2(22, (h - 32) / 2))
	b.add_child(a)
	var m := session.member(int(seat["mid"])) if kind == "human" else {}
	if kind == "human" and not m.get("online", true):
		a.modulate = Color(1, 1, 1, 0.4)
	var nm := UIKit.label(UIKit.short_name(str(seat["name"]), 10) + (" (YOU)" if mine else ""), "light")
	nm.position = Vector2(58, h / 2 - 10)
	if mine:
		UIKit.tint(nm, UIKit.GOLD)
	b.add_child(nm)
	if kind == "human" and m.get("host", false):
		b.add_child(UIKit.icon("crown", Vector2(58 + UIKit.text_width(nm.text) + 3, h / 2 - 14)))
	var tag := ""
	var good := false
	if kind == "cpu":
		tag = "CPU - " + ["EASY", "NORMAL", "HARD"][clampi(int(seat["level"]), 0, 2)]
	elif not m.get("online", true):
		tag = "RECONNECTING..."
	elif m.get("host", false):
		tag = "HOST"
	else:
		good = bool(m.get("ready", false))
		tag = "READY" if good else "NOT READY"
	var tg := UIKit.label(tag, "light")
	tg.position = Vector2(58, h / 2 + 1)
	if good:
		tg.modulate = Color(0.6, 0.95, 0.5)
	else:
		tg.modulate = UIKit.DIM
	b.add_child(tg)
	if kind == "human":
		var ms := int(m.get("ping", 0))
		var bars := "offline" if not m.get("online", true) else ("bars_3" if m.get("host", false) else ConnIndicator.bars_for(ms))
		b.add_child(UIKit.icon(bars, Vector2(w - 22, (h - 16) / 2)))
		if good:
			b.add_child(UIKit.icon("check", Vector2(w - 40, (h - 16) / 2)))
	# a colour mark for the seat
	var mark := ColorRect.new()
	mark.color = SeatStyle.color(s)
	mark.size = Vector2(3, h - 8)
	mark.position = Vector2(1, 4)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(mark)


func _party_buttons(v: Vector2i, by: int, bh: int, locked: bool) -> void:
	var labels: Array = []
	var cbs: Array = []
	var start: PixelButton = null
	var status := ""
	if session.is_host():
		if locked:
			labels = ["CANCEL", "QR", "RULES"]
			cbs = [func(): session.cancel_countdown(), _show_qr, _show_rules]
			status = "RULES ARE LOCKED - STARTING..."
		else:
			labels = ["START!", "SETTINGS", "QR", "RULES"]
			cbs = [_start, func(): Router.go("lan_create", {"edit": true, "tab": 1}), _show_qr, _show_rules]
			status = session.start_blocker()
			if status == "":
				status = "EVERYONE IS READY!"
	else:
		var me := session.me()
		var seated := int(me.get("seat", 0)) != 0
		if seated:
			var ready: bool = me.get("ready", false)
			labels = ["NOT READY" if ready else "READY!", "WATCH", "QR", "RULES"]
			cbs = [func(): session.set_ready(not ready), func(): session.request_seat(0), _show_qr, _show_rules]
			status = "RULES ARE LOCKED - STARTING..." if locked else ("WAITING FOR THE HOST TO START" if ready else "TAP READY WHEN YOU ARE SET")
		else:
			labels = ["SIT", "QR", "RULES"]
			cbs = [_sit_first_open, _show_qr, _show_rules]
			status = "YOU ARE WATCHING. TAP AN OPEN SEAT TO PLAY."
	var n := labels.size()
	var gap := 6
	var bw := mini(120, (v.x - 12 - (n - 1) * gap) / n)
	var total := n * bw + (n - 1) * gap
	for i in n:
		var b := add_button(labels[i], Vector2(center_x(total) + i * (bw + gap), by), bw, cbs[i])
		if i == 0:
			start = b
			if session.is_host() and not locked:
				b.disabled = not session.can_start()
			if labels[0] == "NOT READY":
				b.selected = true
	if start != null and not start.disabled:
		start.call_deferred("grab_focus")
	var l := UIKit.label(status, "light", HORIZONTAL_ALIGNMENT_CENTER)
	l.size = Vector2(v.x, 10)
	l.position = Vector2(0, by + bh + 4)
	content.add_child(l)


## Centred on the screen, or, when there is empty room under the seat list (phones in portrait), in
## that room so it does not hide anybody's row.
func _countdown_banner(v: Vector2i, list_bottom: int, buttons_top: int) -> void:
	var w := mini(220, v.x - 20)
	var p := UIKit.panel("wood", Vector2(w, 52))
	var top := v.y / 2.0 - 26
	if buttons_top - list_bottom >= 64:
		top = list_bottom + (buttons_top - list_bottom - 52) / 2.0
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, top))
	p.z_index = 20
	content.add_child(p)
	var t := UIKit.label("GET READY!", "light", HORIZONTAL_ALIGNMENT_CENTER)
	t.size = Vector2(w, 10)
	t.position = Vector2(0, 8)
	p.add_child(t)
	var n := UIKit.label(str(session.countdown), "gold2", HORIZONTAL_ALIGNMENT_CENTER)
	n.size = Vector2(w, 20)
	n.position = Vector2(0, 24)
	p.add_child(n)
	AudioManager.play("turn" if session.countdown > 1 else "click")


# ------------------------------------------------------------------ seat actions
func _seat_tapped(seat: Dictionary) -> void:
	if session.countdown > 0:
		toast("THE MATCH IS ABOUT TO START")
		return
	var s := int(seat["seat"])
	match str(seat["kind"]):
		"human":
			if int(seat["mid"]) == session.my_mid:
				_open_picker()
			elif session.is_host():
				_party_member_menu(session.member(int(seat["mid"])))
		"cpu":
			if session.is_host():
				_cpu_menu(s)
		_:
			if session.is_host():
				_open_menu(s)
			else:
				session.request_seat(s)


## Character select for your own seat; what others use is greyed out (unless the room allows copies).
func _open_picker() -> void:
	_close_overlay()
	var taken := {}
	if not session.room.dup_avatars:
		for seat in session.party_seats():
			if seat["kind"] != "open" and not (seat["kind"] == "human" and int(seat["mid"]) == session.my_mid):
				taken[int(seat["avatar"])] = int(seat["seat"])
	var picker := CharacterPicker.new(vp, int(session.me().get("avatar", 0)), taken)
	picker.picked.connect(func(id: int): session.request_avatar(id))
	picker.closed.connect(_close_overlay)
	add_child(picker)
	_overlay = picker


## The next character nobody else is using (or simply the next one when copies are allowed).
func _next_character() -> void:
	var me := session.me()
	var taken := {}
	for seat in session.party_seats():
		if seat["kind"] != "open" and not (seat["kind"] == "human" and int(seat["mid"]) == session.my_mid):
			taken[int(seat["avatar"])] = true
	for k in range(1, NetProtocol.AVATARS):
		var a := (int(me.get("avatar", 0)) + k) % NetProtocol.AVATARS
		if session.room.dup_avatars or not taken.has(a):
			session.request_avatar(a)
			return


func _sit_first_open() -> void:
	for seat in session.party_seats():
		if seat["kind"] == "open":
			session.request_seat(int(seat["seat"]))
			return
	toast("NO OPEN SEAT")


func _open_menu(s: int) -> void:
	var dlg := NetDialog.new(vp, "SEAT %d: ADD A CPU (EASY / NORMAL / HARD) OR SIT HERE" % s, -1.0, ["EASY", "NORMAL", "HARD", "SIT", "BACK"])
	add_child(dlg)
	dlg.chosen.connect(func(i: int):
		dlg.queue_free()
		var err := ""
		if i < 3:
			err = session.add_cpu(s, i)
		elif i == 3:
			err = session.set_seat(session.my_mid, s)
		if err != "":
			toast(err.to_upper()))


func _cpu_menu(s: int) -> void:
	var dlg := NetDialog.new(vp, "CPU IN SEAT %d" % s, -1.0, ["LEVEL", "LOOK", "REMOVE", "BACK"])
	add_child(dlg)
	dlg.chosen.connect(func(i: int):
		dlg.queue_free()
		var err := ""
		match i:
			0: err = session.set_cpu_level(s, (int(session.cpus[s]["level"]) + 1) % 3)
			1: err = session.cycle_cpu_avatar(s)
			2: err = session.remove_cpu(s)
		if err != "":
			toast(err.to_upper()))


func _party_member_menu(m: Dictionary) -> void:
	var mid := int(m["mid"])
	var dlg := NetDialog.new(vp, "%s: MOVE TO THE AUDIENCE OR REMOVE THEM?" % m["name"], -1.0, ["WATCH", "REMOVE", "BACK"])
	add_child(dlg)
	dlg.chosen.connect(func(i: int):
		dlg.queue_free()
		if i == 0:
			var err := session.set_seat(mid, 0)
			if err != "":
				toast(err.to_upper())
		elif i == 1:
			_kick(mid, str(m["name"])))


# ------------------------------------------------------------------ overlays
func _show_qr() -> void:
	_close_overlay()
	var ip_port := session.address()
	var link := NetProtocol.join_link(ip_port.get_slice(":", 0), int(ip_port.get_slice(":", 1)), session.room_code())
	var panel := QrPanel.new(vp, link, RoomCode.pretty(session.room_code()), ip_port)
	panel.closed.connect(_close_overlay)
	add_child(panel)
	_overlay = panel


func _show_rules() -> void:
	_close_overlay()
	var panel := InfoPanel.new(vp, "ROOM RULES", LanLobbyRules.text(session.room.config, session.room.dup_avatars))
	panel.closed.connect(_close_overlay)
	add_child(panel)
	_overlay = panel


func _close_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null
