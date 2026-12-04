extends Node
## Windowed frame-time profile of a CPU-only party match (8 seats, 20x20 by default).
## godot --path . res://tools/dev/profile_screen.tscn --resolution 1280x720 -- seconds=40 size=20 seats=8 preset="CHAOS PARTY"

var frames: Array = []
var nodes_max := 0
var draws_max := 0
var objs_max := 0
var mem_max := 0.0
var t_start := 0.0
var seconds := 40.0
var screen: Node
var _done := false
var objs_first := -1
var mem_first := 0.0
var objs_last := 0
var res_first := 0
var res_last := 0
var orph_first := 0
var orph_last := 0
var mem_last := 0.0


func _ready() -> void:
	var size := 20
	var seats := 8
	var preset := "CHAOS PARTY"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seconds="): seconds = float(a.substr(8))
		if a.begins_with("size="): size = int(a.substr(5))
		if a.begins_with("seats="): seats = int(a.substr(6))
		if a.begins_with("preset="): preset = a.substr(7)
	var r := RuleSet.builtin(preset)
	r.config.players = seats
	r.config.board_size = size
	r.config.win_length = GameConfig.recommended_win(size)
	r.meme["enabled"] = "memes" in OS.get_cmdline_user_args()
	var list := []
	for i in seats:
		list.append({"name": "CPU %d" % (i + 1), "cpu": true, "level": 1, "avatar": i % CharacterRegistry.COUNT})
	Router.go("party_game_screen", {"rules": r.to_dict(), "seats": list})
	t_start = Time.get_ticks_msec() / 1000.0


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - t_start < 3.0:
		return          # let the screen settle
	frames.append(delta * 1000.0)
	nodes_max = maxi(nodes_max, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	draws_max = maxi(draws_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	objs_max = maxi(objs_max, int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	mem_max = maxf(mem_max, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	res_last = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	orph_last = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	objs_last = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	mem_last = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	if objs_first < 0 and now - t_start > 8.0:
		objs_first = objs_last
		res_first = res_last
		orph_first = orph_last
		mem_first = mem_last
	if now - t_start > seconds + 3.0 and not _done:
		_report()


func _report() -> void:
	_done = true
	var s := frames.duplicate()
	s.sort()
	var sum := 0.0
	for f in s:
		sum += f
	var scr := Router.current
	var st: MatchState = scr.ctrl.state if scr != null and "ctrl" in scr else null
	print("PROFILE window=%s frames=%d  avg %.2f ms  p50 %.2f  p95 %.2f  p99 %.2f  max %.2f  (avg fps %.0f)" % [
		str(DisplayServer.window_get_size()), s.size(), sum / s.size(), s[s.size() / 2], s[int(s.size() * 0.95)],
		s[int(s.size() * 0.99)], s[s.size() - 1], 1000.0 * s.size() / sum])
	print("PROFILE nodes max %d  objects max %d  draw calls max %d  static mem max %.1f MB" % [nodes_max, objs_max, draws_max, mem_max])
	print("PROFILE resources %d -> %d, orphan nodes %d -> %d" % [res_first, res_last, orph_first, orph_last])
	print("PROFILE growth: objects %d -> %d, static mem %.1f -> %.1f MB" % [objs_first, objs_last, mem_first, mem_last])
	if st != null:
		print("PROFILE match: turns %d actions %d status %d" % [st.turn.turn_count, st.action_count, st.status])
	get_tree().quit()
