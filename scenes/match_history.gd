extends ScreenBase
## The last 50 finished matches.

const MODE_NAMES := ["CLASSIC", "ADVANCED", "BATTLE", "PARTY"]


func on_back() -> void:
	Router.go("main_menu")


func build_content(v: Vector2i) -> void:
	add_back()
	add_title("MATCH HISTORY", 8)
	var pw := mini(460, v.x - 16)
	var ph := v.y - 54 - 12
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), 50))
	content.add_child(panel)
	var hist: Array = SaveManager.data.history
	if hist.is_empty():
		var l := UIKit.label("NO MATCHES YET. GO PLAY ONE!", "dark", HORIZONTAL_ALIGNMENT_CENTER)
		l.size = Vector2(pw, 12)
		l.position = Vector2(0, ph / 2 - 6)
		panel.add_child(l)
		return
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(8, 8)
	scroll.size = Vector2(pw - 16, ph - 16)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.get_v_scroll_bar().modulate = Color(1, 1, 1, 0.5)
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.custom_minimum_size = Vector2(pw - 28, 0)
	scroll.add_child(col)
	for e in hist:
		col.add_child(_row(e, pw - 28))


func _row(e: Dictionary, w: int) -> Control:
	var row := UIKit.holder(Vector2(w, 36))
	var bg := ColorRect.new()
	bg.color = Color("ecdab4")
	bg.size = Vector2(w, 34)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bg)
	var winner := int(e.get("winner", 0))
	var players: Array = e.get("players", [])
	var title := ""
	if players.size() > 0:
		# party: the winner's symbol and name
		var sym := SeatStyle.symbol(maxi(1, winner), Vector2(12, 11))
		sym.visible = winner > 0
		row.add_child(sym)
		title = "DRAW" if winner == 0 or winner > players.size() else "%s WON" % str(players[winner - 1]).to_upper()
	else:
		var sheet := "daruma_cheer" if winner == 1 else ("mochi_cheer" if winner == 2 else "daruma_sad")
		var a := AnimSprite.new().play_sheet("res://assets/chars/%s.png" % sheet, 4 if winner > 0 else 1, 4.0)
		a.position = Vector2(2, 1)
		row.add_child(a)
		title = "DRAW" if winner == 0 else "%s WON" % str(e.get("p1" if winner == 1 else "p2", "?")).to_upper()
	row.add_child(_l(title, 38, 5))
	var mode := int(e.get("mode", 0))
	var detail := "%s %dX%d WIN %d - %d TURNS" % [MODE_NAMES[clampi(mode, 0, MODE_NAMES.size() - 1)], int(e.get("size", 3)),
			int(e.get("size", 3)), int(e.get("win", 3)), int(e.get("turns", 0))]
	row.add_child(_l(detail, 38, 15))
	var opp := "LAN" if bool(e.get("lan", false)) else "VS %s" % ("CPU" if bool(e.get("cpu", false)) else "FRIEND")
	if players.size() > 0:
		opp = "%d PLAYERS" % players.size()
	var when := Time.get_datetime_string_from_unix_time(int(e.get("time", 0))).replace("T", " ").substr(0, 16)
	row.add_child(_l("%s - %s" % [opp, when], 38, 24, true))
	return row


func _l(text: String, x: int, y: int, dim: bool = false) -> Label:
	var l := UIKit.label(text, "dark")
	l.position = Vector2(x, y)
	if dim:
		l.modulate = Color(1, 1, 1, 0.65)
	return l
