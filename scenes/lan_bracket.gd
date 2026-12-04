extends NetScreen
## Tournament bracket: one column per round, winners in gold, byes and walkovers noted, the
## champion crowned at the end. The host moves the tournament on; everyone else follows.


func build_content(v: Vector2i) -> void:
	var back := add_back()
	back.pressed.disconnect(back.pressed.get_connections()[0]["callable"])
	back.pressed.connect(confirm_leave)
	if not session.is_active():
		return
	var t := Tournament.from_public(session.bracket)
	add_title("TOURNAMENT", 6)
	var y := 46
	var champ := t.champion()
	var head := ""
	if champ >= 0:
		head = "CHAMPION: %s!" % t.entrants[champ]["name"]
	elif not session.last_result.is_empty():
		var lr: Dictionary = session.last_result
		head = str(lr.get("note", "")) if str(lr.get("note", "")) != "" else \
			("%s WON THE %s" % [lr.get("name", "?"), str(lr.get("label", "MATCH"))] if int(lr.get("winner", 0)) != 0 else "A DRAW")
	if head != "":
		var hl := UIKit.label(head, "light", HORIZONTAL_ALIGNMENT_CENTER, v.x - 12)
		hl.position = Vector2(6, y)
		UIKit.tint(hl, UIKit.GOLD)
		content.add_child(hl)
		if champ >= 0:
			var tr := UIKit.icon("trophy", Vector2(center_x(16), y + 12))
			content.add_child(tr)
			y += 16
		y += 14
	var bh := UIKit.th(24)
	var bottom := v.y - bh - 24
	_draw_bracket(t, Rect2(6, y, v.x - 12, bottom - y - 4))
	if session.is_host():
		if champ >= 0 or t.current().is_empty():
			add_button("BACK TO THE LOBBY", Vector2(center_x(170), bottom), 170, session.to_lobby)
		else:
			var b := add_button("NEXT MATCH", Vector2(center_x(150), bottom), 150, func(): session.next_match())
			b.call_deferred("grab_focus")
	else:
		var w := UIKit.label("WAITING FOR THE HOST...", "light", HORIZONTAL_ALIGNMENT_CENTER)
		w.size = Vector2(v.x, 10)
		w.position = Vector2(0, bottom + 6)
		content.add_child(w)
	add_net_chrome(v)


func _draw_bracket(t: Tournament, area: Rect2) -> void:
	var rounds := t.rounds.size()
	if rounds == 0:
		return
	var champ := t.champion()
	var cols := rounds + (1 if champ >= 0 else 0)
	var gap := 18.0
	var colw := clampf(floorf((area.size.x - 16 - gap * (cols - 1)) / cols), 40.0, 150.0)
	var pw := cols * colw + (cols - 1) * gap + 16
	var board := UIKit.panel("paper", Vector2(pw, area.size.y))
	board.position = UIKit.snap(Vector2(area.position.x + (area.size.x - pw) / 2.0, area.position.y))
	content.add_child(board)
	var cur := t.current()
	var top := 18.0
	var h := area.size.y - top - 8
	var line_col := Color("93592f")
	var centers: Array = []   # centers[r][i] = Vector2 of the box's middle
	for r in rounds:
		var x := 8 + r * (colw + gap)
		var lbl := UIKit.label(t.round_name(r), "dark", HORIZONTAL_ALIGNMENT_CENTER)
		lbl.size = Vector2(colw, 10)
		lbl.position = Vector2(x, 6)
		board.add_child(lbl)
		var ms: Array = t.rounds[r]
		var slot_h := h / ms.size()
		var box_h := clampf(slot_h - 6, 22.0, 30.0)
		var row: Array = []
		for i in ms.size():
			var m: Dictionary = ms[i]
			var by := top + i * slot_h + (slot_h - box_h) / 2
			var live: bool = not cur.is_empty() and int(cur["round"]) == r and int(cur["index"]) == i
			var box := UIKit.panel("wood", Vector2(colw, box_h))
			box.position = UIKit.snap(Vector2(x, by))
			if not live and int(m["winner"]) < 0:
				box.modulate = Color(1, 1, 1, 0.75)
			board.add_child(box)
			row.append(Vector2(x, by + box_h / 2))
			for side in 2:
				var e: int = int(m["a"] if side == 0 else m["b"])
				var name := "..."
				if e >= 0:
					name = UIKit.short_name(str(t.entrants[e]["name"]), 10)
				elif side == 1 and str(m["note"]) == "BYE":
					name = "BYE"
				var l := UIKit.label(name, "light")
				l.position = Vector2(6, 2 + side * (box_h / 2 - 2))
				if e >= 0 and int(m["winner"]) == e:
					UIKit.tint(l, UIKit.GOLD)
					box.add_child(UIKit.icon("check", Vector2(colw - 18, side * (box_h / 2 - 2) - 2)))
				elif int(m["winner"]) >= 0 or e < 0:
					l.modulate = Color(1, 1, 1, 0.45)
				box.add_child(l)
			if live:
				var tag := UIKit.label("NOW", "light")
				UIKit.tint(tag, UIKit.GOLD)
				tag.position = Vector2(colw - 24, box_h / 2 - 5)
				box.add_child(tag)
			elif str(m["note"]) in ["WALKOVER", "COIN TOSS"]:
				var nl := UIKit.label("W/O" if m["note"] == "WALKOVER" else "TOSS", "light")
				UIKit.tint(nl, UIKit.DIM)
				nl.position = Vector2(colw - 30, box_h / 2 - 5)
				box.add_child(nl)
		centers.append(row)
	# connectors: from each pair of boxes to the box they feed
	for r in range(1, rounds):
		for i in centers[r].size():
			var dst: Vector2 = centers[r][i]
			var mx := dst.x - gap / 2
			for k in [2 * i, 2 * i + 1]:
				var src: Vector2 = centers[r - 1][k]
				_line(board, Vector2(src.x + colw, src.y), Vector2(mx, src.y), line_col)
				_line(board, Vector2(mx, minf(src.y, dst.y)), Vector2(mx, maxf(src.y, dst.y)), line_col)
			_line(board, Vector2(mx, dst.y), dst, line_col)
	if champ >= 0:
		var x := 8 + rounds * (colw + gap)
		var fin: Vector2 = centers[rounds - 1][0]
		_line(board, Vector2(fin.x + colw, fin.y), Vector2(x, fin.y), line_col)
		var plate := UIKit.panel("wood", Vector2(colw, 56))
		plate.position = UIKit.snap(Vector2(x, fin.y - 28))
		board.add_child(plate)
		var e: Dictionary = t.entrants[champ]
		plate.add_child(UIKit.avatar(int(e["avatar"]), Vector2(6, 12)))
		plate.add_child(UIKit.icon("trophy", Vector2(colw - 22, 6)))
		if colw >= 110:
			var nl := UIKit.label(UIKit.short_name(str(e["name"]), 10), "light")
			UIKit.tint(nl, UIKit.GOLD)
			nl.position = Vector2(42, 20)
			plate.add_child(nl)
			var cl := UIKit.label("CHAMPION", "light")
			cl.position = Vector2(42, 32)
			plate.add_child(cl)


func _line(parent: Control, a: Vector2, b: Vector2, c: Color) -> void:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = UIKit.snap(Vector2(minf(a.x, b.x), minf(a.y, b.y)))
	r.size = Vector2(maxf(2.0, absf(b.x - a.x)), maxf(2.0, absf(b.y - a.y)))
	parent.add_child(r)
