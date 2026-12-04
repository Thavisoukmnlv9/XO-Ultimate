extends "res://scenes/party_game_screen.gd"
## A LAN party match, 2-8 seats. Same board, HUD, zoom and animations as the local party, but this
## screen never decides anything: taps become intents for the host, and the host's batches
## ({seq, events, snapshot}) are played back in order. Before each batch is animated the client mirror
## takes the host's snapshot, so the HUD always shows the host's truth, and the board is snapped to
## it afterwards. CPU seats are played by the host; their batches look like anybody else's.

var session: NetSession
var mirror: MatchMirror
var my_seat: int = 0
var _queue: Array = []
var _draining: bool = false
var _waiting: bool = false
var _links: Array = []
var _dialog: NetDialog = null
var _conn: ConnIndicator
var _shown_result: Dictionary = {}


func setup(_args: Dictionary) -> void:
	session = Net.session
	var info: Dictionary = session.match_info
	mirror = MatchMirror.new()
	if not mirror.apply(info.get("snapshot", {})):
		mirror.apply(MatchHost.new(GameConfig.party(4)).snapshot())   # placeholder until a resync arrives
		call_deferred("_request_resync")
	ctrl = mirror.ctrl
	cfg = ctrl.config
	rules = RuleSet.new()
	rules.config = cfg
	rules.meme = session.room.meme.duplicate()          # the room's Meme Party settings (presentation only)
	rules.audio = session.room.audio.duplicate()
	_meme_director = MemeDirector.new(rules.meme)
	var nm: Dictionary = info.get("names", {})
	var av: Dictionary = info.get("avatars", {})
	var cpu: Dictionary = info.get("cpu", {})
	seats.clear()
	for p in range(1, cfg.players + 1):
		seats.append({"name": str(nm.get(p, "PLAYER")).to_upper(), "cpu": cpu.has(p), "level": int(cpu.get(p, 0)),
			"avatar": int(av.get(p, p - 1))})
	my_seat = session.my_seat()
	_started = true
	ended = ctrl.state.is_over()
	_recorded = ended


func _ready() -> void:
	super()
	_link(session.batch, _on_batch)
	_link(session.rejected, _on_rejected)
	_link(session.match_paused, _on_paused)
	_link(session.link_lost, _on_link_lost)
	_link(session.link_restored, _close_dialog)
	_link(session.ended, func(reason): Router.go("lan_menu", {"message": reason}))
	_link(session.match_started, func(): Router.go("net_party_screen"))
	_link(session.changed, _on_changed)
	_link(session.notice, func(t): if hud: hud.toast(t))
	if not session.is_active():
		call_deferred("_leave_now")


func _exit_tree() -> void:
	for l in _links:
		if l[0].is_connected(l[1]):
			l[0].disconnect(l[1])
	_links.clear()


func _link(sig: Signal, cb: Callable) -> void:
	sig.connect(cb)
	_links.append([sig, cb])


func _request_resync() -> void:
	session.request_resync()


# ------------------------------------------------------------------ layout
func build_content(v: Vector2i) -> void:
	super(v)
	_conn = ConnIndicator.new(func(): return 0 if session.is_host() else session.ping_ms())
	_conn.position = Vector2(4, v.y - 18) if v.x > v.y else Vector2(v.x - 60, v.y - 18)
	content.add_child(_conn)
	if not session.pause_info.is_empty() and not ended:
		_on_paused(session.pause_info)


func _start_flow() -> void:
	if ended:
		return
	if my_seat != 0:
		hud.toast("YOU PLAY %s (%s)" % [SeatStyle.symbol_name(my_seat), "YOU GO FIRST" if my_seat == 1 else "SEAT %d" % my_seat])
	else:
		hud.toast("YOU ARE WATCHING")
	busy = false
	_refresh()


func _next_actor() -> void:
	busy = false
	_refresh()


func _status_text() -> String:
	var cur := ctrl.current_player()
	if ended:
		return "GAME OVER"
	if not session.pause_info.is_empty():
		return "PAUSED"
	if my_seat == 0:
		return "WATCHING"
	if my_seat > 0 and ctrl.state.is_out(my_seat):
		return "YOU ARE OUT"
	if cur == my_seat:
		if ctrl.state.turn.extra_moves > 0:
			return "EXTRA MOVES: %d" % ctrl.state.turn.extra_moves
		return "YOUR TURN"
	return "%s IS THINKING..." % _nm(cur) if cur >= 1 and seats[cur - 1]["cpu"] else "WAITING FOR %s" % _nm(cur)


func _is_local_turn() -> bool:
	return my_seat != 0 and ctrl.current_player() == my_seat and not _waiting and not _draining \
		and session.pause_info.is_empty()


## Other people's discoveries are announced with a toast; only our own actions open the big popups.
func _cpu_acting() -> bool:
	return _acting != my_seat


# ------------------------------------------------------------------ sending intents
func _on_cell(i: int) -> void:
	if not _human_turn():
		return
	if not targeting.is_empty():
		await _pick_target(i)
		return
	if i not in ctrl.legal_cells():
		_invalid(i, "That cell is taken or blocked.")
		return
	_send_intent()
	session.request_place(i)


func _pick_target(i: int) -> void:
	var item: int = targeting["item"]
	var picked: Array = targeting["picked"]
	if i not in ctrl.valid_targets(item, picked):
		_invalid(i, ctrl.target_error(item))
		return
	picked.append(i)
	AudioManager.play("click")
	if picked.size() < ItemTypes.target_count(item):
		board.set_targets(ctrl.valid_targets(item, picked))
		board.set_hoverable(ctrl.valid_targets(item, picked))
		return
	var slot := int(targeting["slot"])
	if Settings.confirm_destructive and item in [ItemTypes.Item.LASER, ItemTypes.Item.SWAP, ItemTypes.Item.BLACK_HOLE]:
		var dlg := ConfirmDialog.new(vp, "USE %s HERE?" % ItemTypes.name_of(item).to_upper())
		layer.add_child(dlg)
		var yes: bool = await dlg.ask()
		if not yes:
			_cancel_targeting()
			return
	var err := ctrl.validate_item_use(slot, picked)
	var chosen := picked.duplicate()
	_cancel_targeting()
	if err != "":
		_invalid(-1, err)
		return
	_send_intent()
	stats["items"] += 1
	session.request_item(slot, chosen)


func _send_intent() -> void:
	_waiting = true
	busy = true
	board.set_hoverable([])
	board.show_cursor = false


func _on_rejected(err: String) -> void:
	_waiting = false
	if not _draining:
		busy = false
		if _pending_relayout:
			_pending_relayout = false
			_relayout()
	_invalid(-1, err)
	_refresh()


# ------------------------------------------------------------------ receiving batches
func _on_batch(b: Dictionary) -> void:
	_queue.append(b)
	if not _draining:
		_drain()


func _drain() -> void:
	_draining = true
	busy = true
	while not _queue.is_empty():
		if not is_inside_tree():
			return
		var b: Dictionary = _queue.pop_front()
		var seq := int(b.get("seq", -1))
		if b.get("resync", false) or not mirror.is_next(seq):
			# A resync, or a gap that should never happen on a reliable channel: take the host's
			# state as it is, without animation, rather than continue on a guess.
			if seq > mirror.seq or b.get("resync", false):
				if mirror.apply(b.get("snapshot", {})):
					_snap_board()
				else:
					session.request_resync()
			continue
		_acting = ctrl.current_player()   # whoever was on turn BEFORE this batch is who acted
		if not mirror.apply(b.get("snapshot", {})):
			session.request_resync()
			continue
		await _play(b.get("events", []))
		if not is_inside_tree():
			return
		_snap_board()
	_draining = false
	_waiting = false
	busy = false
	if _pending_relayout:
		_pending_relayout = false
		_relayout()
	if ctrl.state.is_over() and not ended:
		await _finish_match()
	else:
		_refresh()


func _snap_board() -> void:
	cfg = ctrl.config   # the host's config wins (it replaces the placeholder after a resync)
	if board == null:
		return
	if cfg.board_size != board.n:
		_pending_relayout = true   # board size changed (placeholder replaced by a resync)
		return
	board.set_view(ctrl.public_view())
	if ctrl.state.status == MatchState.Status.WON and not ctrl.state.win_cells.is_empty():
		board.set_win(ctrl.state.win_cells)


# ------------------------------------------------------------------ pauses and connection
func _on_paused(info: Dictionary) -> void:
	_close_dialog()
	if not info.is_empty() and not ended:
		_dialog = NetDialog.new(vp, "%s LOST CONNECTION. WAITING FOR THEM TO COME BACK..." % str(info.get("name", "?")),
			float(info.get("seconds", 60)), ["LEAVE"])
		_dialog.chosen.connect(func(_i): _confirm_leave())
		layer.add_child(_dialog)
	_refresh()


func _on_link_lost() -> void:
	_close_dialog()
	_dialog = NetDialog.new(vp, "LOST THE HOST. RECONNECTING...", session.reconnect_seconds, ["LEAVE"])
	_dialog.chosen.connect(func(_i): _leave_now())
	layer.add_child(_dialog)


func _close_dialog() -> void:
	if _dialog != null and is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null


func _on_changed() -> void:
	match session.phase:
		NetSession.PHASE_LOBBY:
			Router.go("lan_lobby")
		NetSession.PHASE_RESULT:
			# The host's result (ranking) arrived after our panel: show it once.
			if _result != null and is_instance_valid(_result) and session.last_result != _shown_result:
				_result.queue_free()
				_result = null
				_show_result(false)


# ------------------------------------------------------------------ menus
func _open_pause() -> void:
	_pause_menu = PauseMenu.new(vp, true)
	layer.add_child(_pause_menu)
	_pause_menu.resume.connect(_resume)
	_pause_menu.quit_menu.connect(_quit_from_pause)
	AudioManager.play("click")


func _quit_from_pause() -> void:
	_resume()
	_confirm_leave()


func _confirm_leave() -> void:
	var dlg := ConfirmDialog.new(vp, "CLOSE THE ROOM FOR EVERYONE?" if session.is_host() else "LEAVE THE ROOM? YOU ARE OUT OF A MATCH YOU PLAY.")
	layer.add_child(dlg)
	if await dlg.ask():
		_leave_now()


func _leave_now() -> void:
	session.leave()
	Router.go("lan_menu")


func _rematch() -> void:
	if session.is_host():
		session.play_again()


# ------------------------------------------------------------------ end of match
func _finish_match() -> void:
	ended = true
	busy = true
	targeting = {}
	_close_dialog()
	_refresh()
	board.set_hoverable([])
	var s := ctrl.state
	if not _recorded:
		_recorded = true
		var names: Array = []
		for st in seats:
			names.append(st["name"])
		SaveManager.add_match({
			"time": int(Time.get_unix_time_from_system()), "mode": cfg.mode, "size": cfg.board_size,
			"win": cfg.win_length, "winner": s.winner, "reason": s.end_reason, "turns": s.turn.turn_count,
			"players": names, "ranking": s.ranking.duplicate(), "p1": names[0],
			"p2": names[1] if names.size() > 1 else "", "cpu": false, "level": 0, "lan": true,
		})
	await _wait(0.5)
	if is_inside_tree() and (_result == null or not is_instance_valid(_result)):
		_show_result(true)


func _show_result(with_sound: bool) -> void:
	var s := ctrl.state
	var headline := "A DRAW!"
	var sub := ""
	var celebrate := true
	if s.status == MatchState.Status.WON:
		var w := s.winner
		headline = "VICTORY!" if w == my_seat else "%s WINS!" % _nm(w)
		match s.end_reason:
			"line": sub = "A LINE OF %d!" % s.win_cells.size()
			"tiebreak": sub = "BOARD FULL - LONGEST LINE WINS"
			"hp": sub = "LAST ONE STANDING!"
			"disconnect": sub = "EVERYONE ELSE LEFT"
			_: sub = "%s WINS!" % _nm(w)
		celebrate = my_seat == 0 or w == my_seat
	else:
		sub = "THE BOARD IS FULL" if s.end_reason == "board_full" else "NO MORE MOVES"
		if s.end_reason == "action_limit":
			sub = "TOO MANY MOVES"
	for p in s.ranking:
		if not out_reasons.has(p) and s.is_out(p):
			out_reasons[p] = "OUT"
	_shown_result = session.last_result.duplicate(true)
	var stat_text := "TURNS %d - ROUNDS %d - ITEMS %d" % [s.turn.turn_count, s.round_no, int(stats["items"])]
	var ranking: Array = s.ranking.duplicate()
	if ranking.is_empty():
		ranking = Array(session.last_result.get("ranking", []))
	if ranking.is_empty():
		ranking = s.seats()
	var host := session.is_host()
	_result = RankingPanel.new(vp, headline, sub, seats, ranking, out_reasons, s.draw_seats,
		stat_text if host else "WAITING FOR THE HOST...", celebrate, "PLAY AGAIN" if host else "", "LOBBY" if host else "LEAVE ROOM")
	layer.add_child(_result)
	_result.rematch.connect(_rematch)
	_result.menu.connect(func():
		if host:
			session.to_lobby()
		else:
			_confirm_leave())
	_result.view_board.connect(_view_board)
	if with_sound:
		AudioManager.play("win" if celebrate and s.status == MatchState.Status.WON else ("lose" if not celebrate else "draw"))
