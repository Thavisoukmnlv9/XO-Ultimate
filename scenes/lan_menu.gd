extends ScreenBase
## LAN multiplayer menu: your name and avatar, then create a room, join one, type a room code,
## or rejoin the last room after a crash.

var _name: String = "PLAYER"
var _avatar: int = 0
var _message: String = ""
var _avatar_btns: Array = []


func setup(args: Dictionary) -> void:
	_name = Net.profile_name()
	_avatar = Net.profile_avatar()
	_message = str(args.get("message", ""))
	if Net.session.is_active():
		Net.session.leave()


func on_back() -> void:
	_save()
	Router.go("play_menu")


func _save() -> void:
	Net.set_profile(_name, _avatar)


func build_content(v: Vector2i) -> void:
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(on_back)
	add_title("LAN PLAY", 8)
	var wide := v.x > v.y
	var pw := mini(400, v.x - 16)
	var cell := maxi(36, UIKit.th(36))
	var count: int = NetProtocol.AVATARS
	var per_row := count if pw - 20 >= count * (cell + 4) else ceili(count / 2.0)
	var rows := ceili(float(count) / per_row)
	var ph := 22 + UIKit.th(20) + 14 + rows * (cell + 4) + 22
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), 50))
	content.add_child(panel)
	var l := UIKit.label("YOUR NAME", "dark")
	l.position = Vector2(12, 12 + (UIKit.th(20) - 8) / 2)
	panel.add_child(l)
	var e := UIKit.line_edit(_name, pw - 94, NetProtocol.MAX_NAME, func(t): _name = t)
	e.position = Vector2(82, 10)
	panel.add_child(e)
	var y := 10 + UIKit.th(20) + 10
	var al := UIKit.label("AVATAR", "dark")
	al.position = Vector2(12, y)
	panel.add_child(al)
	y += 12
	_avatar_btns.clear()
	var gx := (pw - per_row * (cell + 4) + 4) / 2
	for i in count:
		var b := PixelButton.new("", cell, cell)
		b.position = Vector2(gx + (i % per_row) * (cell + 4), y + (i / per_row) * (cell + 4))
		var a := UIKit.avatar(i, Vector2((cell - 32) / 2, (cell - 32) / 2))
		b.add_child(a)
		b.selected = i == _avatar
		b.pressed.connect(func():
			_avatar = i
			for k in _avatar_btns.size():
				_avatar_btns[k].selected = k == i)
		panel.add_child(b)
		_avatar_btns.append(b)
	var bw := 150 if wide else mini(240, v.x - 24)
	var by := 50 + ph + 8
	var btns: Array = [["CREATE ROOM", _create], ["JOIN ROOM", _join], ["ENTER ROOM CODE", _code]]
	var last := Net.last_room()
	if not last.is_empty():
		btns.append(["REJOIN " + UIKit.short_name(str(last.get("room", "ROOM")), 10), _rejoin])
	var bh := UIKit.th(24)
	if wide:
		var cols := 2
		var total := cols * bw + (cols - 1) * 8
		for i in btns.size():
			var bx := center_x(total) + (i % cols) * (bw + 8)
			var b := add_button(btns[i][0], Vector2(bx, by + (i / cols) * (bh + 6)), bw, btns[i][1])
			if i == 0:
				b.call_deferred("grab_focus")
	else:
		for i in btns.size():
			var b := add_button(btns[i][0], Vector2(center_x(bw), by + i * (bh + 6)), bw, btns[i][1])
			if i == 0:
				b.call_deferred("grab_focus")
	var info := _message if _message != "" else "THIS DEVICE: %s" % LanDiscovery.best_local_ip()
	var m := UIKit.label(info, "light", HORIZONTAL_ALIGNMENT_CENTER)
	if _message != "":
		UIKit.tint(m, UIKit.BAD)
	m.size = Vector2(v.x, 10)
	m.position = Vector2(0, v.y - 14)
	content.add_child(m)


func _create() -> void:
	_save()
	Router.go("lan_create")


func _join() -> void:
	_save()
	Router.go("lan_join")


func _code() -> void:
	_save()
	Router.go("lan_join", {"code": true})


func _rejoin() -> void:
	_save()
	var last := Net.last_room()
	Router.go("lan_join", {"rejoin": last})
