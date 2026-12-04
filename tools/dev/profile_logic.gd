extends SceneTree
## Headless profile of the match logic: 8 CPU seats on a 20x20 board, every preset.
## godot --headless --path . --script res://tools/dev/profile_logic.gd [-- size=20 seats=8 preset="CHAOS PARTY" matches=2]

func _init() -> void:
	var size := 20
	var seats := 8
	var preset := "CHAOS PARTY"
	var matches := 2
	var LVL := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("size="): size = int(a.substr(5))
		if a.begins_with("seats="): seats = int(a.substr(6))
		if a.begins_with("preset="): preset = a.substr(7)
		if a.begins_with("level="): LVL = int(a.substr(6))
		if a.begins_with("matches="): matches = int(a.substr(8))
	for m in matches:
		var cfg := RuleSet.builtin(preset).config
		cfg.players = seats
		cfg.board_size = size
		cfg.win_length = GameConfig.recommended_win(size)
		cfg.seed_value = 100 + m
		var host := MatchHost.new(cfg)
		var ais := {}
		for p in range(1, seats + 1):
			ais[p] = PartyAI.new(LVL, 7 * p + m)
		var t_ai: Array = []
		var t_act: Array = []
		var t_snap: Array = []
		var bytes: Array = []
		var n := 0
		var t0 := Time.get_ticks_usec()
		while not host.is_over() and n < 1500:
			var p := host.current_seat()
			var t := Time.get_ticks_usec()
			var act: Dictionary = ais[p].choose_action(host.ctrl.public_view())
			t_ai.append((Time.get_ticks_usec() - t) / 1000.0)
			t = Time.get_ticks_usec()
			var r: Dictionary
			if int(act["item"]) >= 0:
				r = host.handle_item(p, int(act["item"]), act["targets"])
				if r.get("ok", false) and not host.is_over() and host.current_seat() == p:
					r = host.handle_place(p, int(act["cell"]))
			else:
				r = host.handle_place(p, int(act["cell"]))
			if not r.get("ok", false):
				var legal := host.ctrl.legal_cells()
				if legal.is_empty():
					break
				r = host.handle_place(p, int(legal[0]))
			t_act.append((Time.get_ticks_usec() - t) / 1000.0)
			if r.has("batch"):
				bytes.append(NetProtocol.encode(r["batch"]).size())
			n += 1
		print("match %d: %s %dx%d seats=%d  actions=%d  total %.1fs  reason=%s" % [m, preset, size, size, seats, n, (Time.get_ticks_usec() - t0) / 1e6, host.ctrl.state.end_reason])
		print("  AI decision ms: %s" % _stats(t_ai))
		print("  host action ms (rules+batch): %s" % _stats(t_act))
		if not bytes.is_empty():
			print("  batch bytes: avg %d max %d (n=%d)" % [_avg(bytes), _max(bytes), bytes.size()])
		var snap := host.snapshot()
		print("  full snapshot bytes: %d" % NetProtocol.encode(snap).size())
	quit()


func _avg(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += float(v)
	return s / maxf(1.0, a.size())


func _max(a: Array) -> float:
	var m := 0.0
	for v in a:
		m = maxf(m, float(v))
	return m


func _stats(a: Array) -> String:
	if a.is_empty():
		return "-"
	var s := a.duplicate()
	s.sort()
	return "avg %.2f  p50 %.2f  p95 %.2f  max %.2f" % [_avg(a), s[s.size() / 2], s[int(s.size() * 0.95)], s[s.size() - 1]]
