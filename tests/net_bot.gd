extends Node
## Scripted LAN player for multi-process tests (tools/net_test.sh). It runs the REAL game: the Net
## autoload, the real screens (lobby, game, bracket) and plays by "clicking" through the game screen,
## so what is tested is exactly what a person would use. One JSON object per line goes to `log`.
##
## --netbot='{"role": "host"|"join", "name": "AYA", "log": "/tmp/a.jsonl", ...}'
##   host:  "room": {RoomSettings public-ish dict}, "password", "start_with": people needed to start,
##          "rematches": extra matches after the first, "latency": ms,
##          "cpus": [levels] CPU seats to add in a party room
##   join:  "find": "discovery" | "code" | "ip", "room_name", "code", "ip", "port", "password",
##          "spectate", "token" (rejoin after a crash), "latency": ms
##   both:  "quit_after": seconds, "think": seconds between moves, "shots": {"lobby": path, "match": path, "result": path}

var cfg: Dictionary = {}
var log_path: String = ""
var ai: AIPlayer
var party_ai: PartyAI
var _f: FileAccess
var _t: float = 0.0
var _act_wait: float = 0.0
var _started: bool = false
var _joining: bool = false
var _matches: int = 0
var _rematches: int = 0
var _next_step: float = -1.0
var _shots_done: Dictionary = {}
var _done: bool = false


func configure(json: String) -> void:
	var parsed = JSON.parse_string(json)
	cfg = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	log_path = str(cfg.get("log", "user://netbot.jsonl"))
	ai = AIPlayer.new(int(cfg.get("level", 1)), int(cfg.get("seed", 0)))
	party_ai = PartyAI.new(int(cfg.get("level", 1)), int(cfg.get("seed", 0)) + 7)
	_rematches = int(cfg.get("rematches", 0))


func _ready() -> void:
	SaveManager.disabled = true
	SaveManager.data.settings["confirm_destructive"] = false
	SaveManager.data.settings["reduced_motion"] = bool(cfg.get("fast", true))
	SaveManager.data.settings["music_volume"] = 0.0
	SaveManager.data.settings["sfx_volume"] = 0.0
	_f = FileAccess.open(log_path, FileAccess.WRITE)
	var s := Net.session
	s.latency_ms = int(cfg.get("latency", 0))
	s.cpu_delay = float(cfg.get("cpu_delay", 0.8))
	s.countdown_seconds = int(cfg.get("countdown", 3))
	s.grace_seconds = float(cfg.get("grace", 60.0))
	s.reconnect_seconds = float(cfg.get("reconnect", 20.0))
	s.join_result.connect(func(ok, reason):
		_log({"ev": "joined" if ok else "join_failed", "reason": reason, "mid": s.my_mid, "token": s.token(),
			"seat": int(s.me().get("seat", -1))}))
	s.match_started.connect(func():
		_match_no += 1
		_log({"ev": "match_start", "seat": s.my_seat(), "label": s.match_info.get("label", ""),
			"party": bool(s.match_info.get("party", false)), "players": int(s.match_info.get("players", 2)),
			"cpu_seats": s.match_info.get("cpu", {}).keys(),
			"seq": int(s.match_info.get("snapshot", {}).get("seq", -1))}))
	s.batch.connect(func(b: Dictionary):
		var bad := NetProtocol.forbidden_path(b)
		if bad != "":
			_log({"ev": "leak", "path": bad})
		_log({"ev": "batch", "seq": int(b.get("seq", -1)), "resync": b.get("resync", false),
			"events": b.get("events", []).map(func(e): return e["type"])}))
	s.rejected.connect(func(e): _log({"ev": "rejected", "error": e}))
	s.notice.connect(func(t): _log({"ev": "notice", "text": t}))
	s.link_lost.connect(func(): _log({"ev": "link_lost"}))
	s.link_restored.connect(func(): _log({"ev": "link_restored"}))
	s.ended.connect(func(r):
		_log({"ev": "ended", "reason": r})
		_finish(0))
	s.changed.connect(_on_changed)
	_log({"ev": "boot", "role": cfg.get("role", "?"), "pid": OS.get_process_id()})
	call_deferred("_begin")


func _begin() -> void:
	Router.go("main_menu", {}, true)
	await get_tree().create_timer(0.3).timeout
	if cfg.get("role", "") == "host":
		var r := RoomSettings.from_dict(cfg.get("room", {}))
		r.set_password(str(cfg.get("password", "")))
		var err := Net.session.host(r, str(cfg.get("name", "HOST")), int(cfg.get("avatar", 0)))
		_log({"ev": "hosted" if err == "" else "host_failed", "error": err, "slot": Net.session.slot,
			"code": Net.session.room_code(), "address": Net.session.address()})
		if err != "":
			_finish(1)
			return
		for lvl in cfg.get("cpus", []):
			Net.session.add_cpu(0, int(lvl))
		Router.go("lan_lobby")
	else:
		_joining = true


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _t > float(cfg.get("quit_after", 90.0)):
		_log({"ev": "timeout"})
		_finish(2)
		return
	var s := Net.session
	if _joining and not s.is_active():
		_try_join()
	if s.is_host() and s.phase == NetSession.PHASE_LOBBY and not _started:
		_host_lobby()
	if _next_step >= 0.0 and _t >= _next_step:
		_next_step = -1.0
		_host_after_match()
	_play(delta)
	_check_view()
	_shots()


# ------------------------------------------------------------------ joining
func _try_join() -> void:
	var s := Net.session
	var how := str(cfg.get("find", "discovery"))
	var ip := ""
	var port := 0
	match how:
		"discovery":
			if Net.browser.mode != LanDiscovery.Mode.BROWSE:
				Net.browser.start_browse()
				_log({"ev": "browsing"})
			for r in Net.browser.sorted_rooms():
				if r["name"] == NetProtocol.clean_name(cfg.get("room_name", ""), NetProtocol.MAX_ROOM_NAME):
					ip = r["ip"]
					port = int(r["port"])
					_log({"ev": "discovered", "ip": ip, "port": port, "code": r["code"], "status": r["status"]})
		"code":
			var d := RoomCode.decode(str(cfg.get("code", "")))
			if d["ok"]:
				ip = d["ip"]
				port = int(NetProtocol.GAME_PORTS[int(d["slot"])])
		_:
			ip = str(cfg.get("ip", "127.0.0.1"))
			port = int(cfg.get("port", NetProtocol.GAME_PORTS[0]))
	if ip == "":
		return
	Net.browser.stop()
	_joining = false
	var err := s.join(ip, port, str(cfg.get("name", "BOT")), int(cfg.get("avatar", 1)), str(cfg.get("password", "")),
		bool(cfg.get("spectate", false)), str(cfg.get("token", "")))
	_log({"ev": "joining", "ip": ip, "port": port, "error": err, "how": how})
	s.join_result.connect(func(ok, _r):
		if ok:
			Router.go("lan_lobby")
			get_tree().create_timer(0.4).timeout.connect(func(): s.set_ready(true))
		elif bool(cfg.get("retry", false)):
			_joining = true
		else:
			_finish(0), CONNECT_ONE_SHOT)


# ------------------------------------------------------------------ host flow
func _host_lobby() -> void:
	var s := Net.session
	if s.members.size() >= int(cfg.get("start_with", 2)) and s.can_start():
		_started = true
		get_tree().create_timer(float(cfg.get("start_delay", 0.5))).timeout.connect(func():
			_log({"ev": "starting", "members": s.members.size()})
			s.start())


func _on_changed() -> void:
	var s := Net.session
	if s.phase == NetSession.PHASE_RESULT and _next_step < 0.0 and s.is_host() and not s.last_result.is_empty():
		_next_step = _t + float(cfg.get("result_pause", 1.5))
	if s.phase == NetSession.PHASE_RESULT and not s.last_result.is_empty():
		_log_result()


var _logged_results: Dictionary = {}
var _match_no: int = 0


func _log_result() -> void:
	var s := Net.session
	var snap: Dictionary = s.match_info.get("snapshot", {})
	var key := "%d:%d" % [_match_no, int(snap.get("seq", -1))]
	if _logged_results.has(key):
		return
	_logged_results[key] = true
	_log({"ev": "result", "winner": s.last_result.get("winner"), "reason": s.last_result.get("reason"),
		"ranking": s.last_result.get("ranking", []),
		"note": s.last_result.get("note", ""), "champion": s.last_result.get("champion", ""),
		"board": _board_hash(snap), "seq": int(snap.get("seq", -1)), "my_seat": s.my_seat()})


func _host_after_match() -> void:
	var s := Net.session
	_matches += 1
	if s.room.tournament:
		if str(s.last_result.get("champion", "")) != "":
			s.show_bracket()
			_log({"ev": "champion", "name": s.last_result["champion"]})
			get_tree().create_timer(float(cfg.get("linger", 2.0))).timeout.connect(func():
				_log({"ev": "closing"})
				s.leave()
				get_tree().create_timer(0.6).timeout.connect(func(): _finish(0)))
			return
		s.next_match()
		return
	if _rematches > 0:
		_rematches -= 1
		s.play_again()
		return
	get_tree().create_timer(float(cfg.get("linger", 2.0))).timeout.connect(func():
		_log({"ev": "closing"})
		s.leave()
		get_tree().create_timer(0.6).timeout.connect(func(): _finish(0)))


# ------------------------------------------------------------------ playing through the real screen
func _play(delta: float) -> void:
	var scr = Router.current
	if scr == null or not _on_game_screen() or Router.busy:
		return
	if not scr._human_turn():
		_act_wait = float(cfg.get("think", 0.25))
		return
	_act_wait -= delta
	if _act_wait > 0.0:
		return
	_act_wait = float(cfg.get("think", 0.25))
	var view: Dictionary = scr.ctrl.public_view()
	var act: Dictionary = party_ai.choose_action(view) if Router.current_name == "net_party_screen" else ai.choose_action(view)
	if act["item"] >= 0 and not view["item_used"]:
		_log({"ev": "click_item", "slot": act["item"], "targets": act["targets"]})
		scr._on_item(int(act["item"]))
		for t in act["targets"]:
			scr._on_cell(int(t))
		return
	_log({"ev": "click_cell", "cell": act["cell"]})
	scr._on_cell(int(act["cell"]))


func _on_game_screen() -> bool:
	return Router.current_name == "net_game_screen" or Router.current_name == "net_party_screen"


func _shots() -> void:
	var shots: Dictionary = cfg.get("shots", {})
	if shots.is_empty() or Router.busy:
		return
	var s := Net.session
	for k in shots:
		if _shots_done.has(k):
			continue
		var ready := false
		match k:
			"lobby": ready = Router.current_name == "lan_lobby" and s.members.size() >= int(cfg.get("start_with", 2)) and _t > 2.0
			"match": ready = _on_game_screen() and int(s.match_info.get("snapshot", {}).get("seq", 0)) >= int(cfg.get("shot_seq", 6))
			"result": ready = _on_game_screen() and s.phase == NetSession.PHASE_RESULT and _t > 0 and Router.current._result != null
			"qr": ready = Router.current_name == "lan_lobby" and s.members.size() >= int(cfg.get("shot_members", cfg.get("start_with", 2))) and _t > 3.0 and Router.current.has_method("_show_qr")
			"picker": ready = Router.current_name == "lan_lobby" and s.members.size() >= int(cfg.get("shot_members", cfg.get("start_with", 2))) and _t > 3.0 and Router.current.has_method("_open_picker")
			"bracket": ready = Router.current_name == "lan_bracket"
			"paused": ready = _on_game_screen() and not s.pause_info.is_empty()
			"lost": ready = _on_game_screen() and Router.current._dialog != null and s.pause_info.is_empty()
		if ready:
			_shots_done[k] = true
			if k == "qr":
				Router.current.call("_show_qr")
			elif k == "picker":
				Router.current.call("_open_picker")
			get_tree().create_timer(0.8).timeout.connect(func():
				Router.save_screenshot(str(shots[k]))
				_log({"ev": "shot", "which": k, "path": shots[k]}))


var _viewed_seq: int = -1


## After each batch has been played, the board ON SCREEN must equal the host's snapshot.
func _check_view() -> void:
	var scr = Router.current
	if scr == null or not _on_game_screen() or Router.busy or scr.board == null:
		return
	if scr._draining or not scr._queue.is_empty():
		return
	var seq: int = scr.mirror.seq
	if seq == _viewed_seq:
		return
	_viewed_seq = seq
	var want: Array = Array(scr.ctrl.state.board.owner)
	var have: Array = []
	var pieces := 0
	if Router.current_name == "net_party_screen":
		# the party board draws straight from the view it was given
		have = Array(scr.board.view.get("owner", []))
		for o in have:
			if int(o) != 0:
				pieces += 1
	else:
		for i in want.size():
			have.append(scr.board.owner_at(i))
			if scr.board._pieces[i] != null:
				pieces += 1
	var expected := 0
	for o in want:
		if int(o) != 0:
			expected += 1
	_log({"ev": "view", "seq": seq, "ok": have == want and pieces == expected, "pieces": pieces, "expected": expected})


# ------------------------------------------------------------------ util
static func _board_hash(snap: Dictionary) -> String:
	return "%s|%s|%s|%s" % [str(snap.get("owner", [])), str(snap.get("status", -1)), str(snap.get("winner", -1)),
		str(snap.get("seq", -1))]


func _log(d: Dictionary) -> void:
	d["t"] = snappedf(_t, 0.01)
	if _f:
		_f.store_line(JSON.stringify(d))
		_f.flush()


func _finish(code: int) -> void:
	if _done:
		return
	_done = true
	_log({"ev": "exit", "code": code})
	get_tree().create_timer(0.3).timeout.connect(func(): get_tree().quit(code))
