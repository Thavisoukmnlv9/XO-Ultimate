extends ScreenBase
## Find and join a LAN room: rooms found by discovery (refreshed every second), or an address /
## room code typed by hand, an optional password, and PLAY or WATCH.

var address: String = ""
var password: String = ""
var spectate: bool = false
var _status: Label
var _list: Control
var _list_rect: Rect2 = Rect2()
var _busy: bool = false
var _focus_code: bool = false
var _rejoin: Dictionary = {}
var _addr_edit: LineEdit
var _pw_edit: LineEdit


func setup(args: Dictionary) -> void:
	_focus_code = bool(args.get("code", false))
	_rejoin = args.get("rejoin", {})


func _ready() -> void:
	super()
	Net.browser.rooms_changed.connect(_build_list)
	Net.session.join_result.connect(_on_join_result)
	Net.browser.start_browse()
	if not _rejoin.is_empty():
		_connect(str(_rejoin["ip"]), int(_rejoin["port"]), str(_rejoin.get("token", "")))


func _exit_tree() -> void:
	if Net.browser.rooms_changed.is_connected(_build_list):
		Net.browser.rooms_changed.disconnect(_build_list)
	if Net.session.join_result.is_connected(_on_join_result):
		Net.session.join_result.disconnect(_on_join_result)
	Net.browser.stop()


func on_back() -> void:
	if Net.session.is_active():
		Net.session.leave()
	Router.go("lan_menu")


func build_content(v: Vector2i) -> void:
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(on_back)
	add_title("JOIN A ROOM", 8)
	var wide := v.x > v.y
	var eh := UIKit.th(20)
	var bh := UIKit.th(22)
	# manual box: address / code, password, play or watch, join
	var mw := 216 if wide else mini(400, v.x - 12)
	var mh := 16 + 12 + eh + 6 + 12 + eh + 8 + UIKit.th(20) + 8 + bh + 10
	var lw := (v.x - 12 - mw - 8) if wide else mw
	var top := 48
	var lh := (v.y - top - 22) if wide else maxi(3 * UIKit.th(30) + 26, v.y - top - mh - 30)
	var list_panel := UIKit.panel("paper", Vector2(lw, lh))
	list_panel.position = UIKit.snap(Vector2(6 if wide else center_x(lw), top))
	content.add_child(list_panel)
	var lt := UIKit.label("ROOMS ON THIS NETWORK", "dark")
	lt.position = Vector2(10, 8)
	list_panel.add_child(lt)
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.position = Vector2(6, 22)
	_list.size = Vector2(lw - 12, lh - 28)
	list_panel.add_child(_list)
	var mp := UIKit.panel("paper", Vector2(mw, mh))
	mp.position = UIKit.snap(Vector2(v.x - mw - 6, top) if wide else Vector2(center_x(mw), top + lh + 6))
	content.add_child(mp)
	var y := 8
	var l1 := UIKit.label("ADDRESS OR ROOM CODE", "dark")
	l1.position = Vector2(10, y)
	mp.add_child(l1)
	y += 12
	_addr_edit = UIKit.line_edit(address, mw - 20, 21, func(t): address = t)
	_addr_edit.placeholder_text = "192.168.1.20 OR ABCD-EFG"
	_addr_edit.position = Vector2(10, y)
	_addr_edit.text_submitted.connect(func(_t): _join_typed())
	mp.add_child(_addr_edit)
	y += eh + 6
	var l2 := UIKit.label("PASSWORD (IF LOCKED)", "dark")
	l2.position = Vector2(10, y)
	mp.add_child(l2)
	y += 12
	_pw_edit = UIKit.line_edit(password, mw - 20, NetProtocol.MAX_PASSWORD, func(t): password = t)
	_pw_edit.secret = true
	_pw_edit.position = Vector2(10, y)
	mp.add_child(_pw_edit)
	y += eh + 8
	var as_row := SegRow.new(["PLAY", "WATCH"], [false, true], spectate, (mw - 24) / 2, 20, 4)
	as_row.position = Vector2(10, y)
	as_row.value_changed.connect(func(val): spectate = val)
	mp.add_child(as_row)
	y += UIKit.th(20) + 8
	var jb := PixelButton.new("JOIN", mw - 20, bh)
	jb.position = Vector2(10, y)
	jb.pressed.connect(_join_typed)
	mp.add_child(jb)
	_status = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER)
	_status.size = Vector2(v.x, 10)
	_status.position = Vector2(0, v.y - 14)
	content.add_child(_status)
	_set_status("CONNECTING..." if _busy else "")
	_build_list()
	if _focus_code:
		_addr_edit.call_deferred("grab_focus")


func _build_list() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	for c in _list.get_children():
		c.queue_free()
	var rooms := Net.browser.sorted_rooms()
	var rh := UIKit.th(30)
	var w := int(_list.size.x)
	if rooms.is_empty():
		var t := UIKit.label("SEARCHING THE NETWORK...\nNO ROOM YET? ASK THE HOST FOR THE ROOM CODE.", "dark",
			HORIZONTAL_ALIGNMENT_CENTER, w - 8)
		t.position = Vector2(4, 16)
		_list.add_child(t)
		return
	var fit := maxi(1, int(_list.size.y) / (rh + 3))
	for i in mini(rooms.size(), fit):
		var r: Dictionary = rooms[i]
		var b := PixelButton.new("", w, rh)
		b.position = Vector2(0, i * (rh + 3))
		b.pressed.connect(_join_room.bind(r))
		_list.add_child(b)
		var ic := UIKit.icon("lock" if r["locked"] else ("trophy" if r["tournament"] else ("crown" if r["party"] else "lan")), Vector2(6, (rh - 16) / 2))
		b.add_child(ic)
		var name := UIKit.label(str(r["name"]), "light")
		name.position = Vector2(26, rh / 2 - 10)
		b.add_child(name)
		var mode: String = ["CLASSIC", "ADVANCED", "BATTLE", "PARTY"][int(r["mode"])]
		var sub := "%s - %s %dX%d" % [str(r["host"]), mode, int(r["size"]), int(r["size"])]
		if r["party"]:
			sub = "%s - PARTY %dP %dX%d" % [str(r["host"]), int(r["seats"]), int(r["size"]), int(r["size"])]
		if r["tournament"]:
			sub += " - TOURNEY"
		var subl := UIKit.label(sub, "light")
		UIKit.tint(subl, UIKit.DIM)
		subl.position = Vector2(26, rh / 2 + 1)
		b.add_child(subl)
		var st: String = {"open": "OPEN", "full": "FULL", "playing": "PLAYING"}.get(r["status"], "OPEN")
		var right := UIKit.label("%d/%d %s" % [int(r["players"]), int(r["capacity"]), st], "light", HORIZONTAL_ALIGNMENT_RIGHT)
		right.size = Vector2(80, 10)
		right.position = Vector2(w - 88, rh / 2 - 5)
		if r["status"] != "open":
			UIKit.tint(right, UIKit.BAD if r["status"] == "full" else UIKit.GOLD)
		b.add_child(right)


func _set_status(t: String, bad: bool = false) -> void:
	if _status:
		_status.text = t
		UIKit.tint(_status, UIKit.BAD if bad else Color.WHITE)


func _join_room(r: Dictionary) -> void:
	if r["locked"] and password.strip_edges() == "":
		_set_status("THIS ROOM NEEDS A PASSWORD", true)
		AudioManager.play("invalid")
		_pw_edit.grab_focus()
		return
	if r["status"] == "playing" and not r["spectators"]:
		_set_status("A MATCH IS ON AND THIS ROOM HAS NO SPECTATORS", true)
		return
	if int(r["version"]) != NetProtocol.VERSION:
		_set_status("THAT ROOM RUNS ANOTHER GAME VERSION", true)
		return
	_connect(str(r["ip"]), int(r["port"]))


func _join_typed() -> void:
	var t := address.strip_edges()
	var a := NetProtocol.parse_join_text(t)
	if a.is_empty():
		var code := RoomCode.decode(t)
		if code["ok"]:
			a = {"ip": code["ip"], "port": int(NetProtocol.GAME_PORTS[int(code["slot"])])}
	if a.is_empty():
		_set_status("TYPE AN ADDRESS (192.168.1.20) OR A ROOM CODE", true)
		AudioManager.play("invalid")
		return
	Net.browser.probe(a["ip"])
	_connect(a["ip"], int(a["port"]))


func _connect(ip: String, port: int, token: String = "") -> void:
	if _busy:
		return
	_busy = true
	_set_status("CONNECTING TO %s..." % ip)
	var err := Net.session.join(ip, port, Net.profile_name(), Net.profile_avatar(), password.strip_edges(), spectate, token)
	if err != "":
		_busy = false
		_set_status(err.to_upper(), true)


func _on_join_result(ok: bool, reason: String) -> void:
	_busy = false
	if ok:
		Router.go("lan_lobby")
		return
	AudioManager.play("invalid")
	_set_status(reason, true)
	if reason.contains("PASSWORD") and _pw_edit:
		_pw_edit.grab_focus()
