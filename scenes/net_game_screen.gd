extends "res://scenes/game_screen.gd"
## A LAN match. Same board, HUD and animations as local play, but this screen never decides
## anything: clicks become intents for the host, and the host's batches ({seq, events, snapshot})
## are played back in order. Before each batch is animated, the client mirror takes the host's
## snapshot, so the HUD always shows the host's truth, and the board is snapped to it afterwards.

var session: NetSession
var mirror: MatchMirror
var my_seat: int = 0
var _queue: Array = []
var _draining: bool = false
var _waiting: bool = false
var _links: Array = []
var _dialog: NetDialog = null
var _conn: ConnIndicator
var _label: String = ""
var _shown_result: Dictionary = {}


func setup(_args: Dictionary) -> void:
	session = Net.session
	var info: Dictionary = session.match_info
	mirror = MatchMirror.new()
	if not mirror.apply(info.get("snapshot", {})):
		mirror.apply(MatchHost.new(GameConfig.classic()).snapshot())   # placeholder until a resync arrives
		call_deferred("_request_resync")
	ctrl = mirror.ctrl
	cfg = ctrl.config
	var nm: Dictionary = info.get("names", {})
	names = {1: str(nm.get(1, "X")), 2: str(nm.get(2, "O"))}
	is_cpu = {1: false, 2: false}
	my_seat = session.my_seat()
	_label = str(info.get("label", ""))
	ai = AIPlayer.new(1)
	started = true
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
	_link(session.match_started, func(): Router.go("net_game_screen"))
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
	_conn.position = Vector2(4, v.y - 18) if v.x > v.y else Vector2(v.x - 60, 52)
	content.add_child(_conn)
	if not session.pause_info.is_empty() and not ended:
		_on_paused(session.pause_info)


func _start_flow() -> void:
	if ended:
		return
	var who := "YOU PLAY %s" % ("X - YOU MOVE FIRST" if my_seat == 1 else "O") if my_seat != 0 else "YOU ARE WATCHING"
	hud.toast((_label + ": " if _label != "" else "") + who)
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
	if cur == my_seat:
		if ctrl.state.turn.extra_moves > 0:
			return "EXTRA MOVES: %d" % ctrl.state.turn.extra_moves
		return "YOUR TURN"
	return "WAITING..."


func _is_local_turn() -> bool:
	return my_seat != 0 and ctrl.current_player() == my_seat and not _waiting and not _draining \
		and session.pause_info.is_empty()


func _autosave() -> void:
	pass   # a LAN match lives on the host; there is nothing to resume locally


# ------------------------------------------------------------------ sending intents
func _submit_place(i: int) -> void:
	var b := ctrl.state.board
	if b.owner[i] != 0:
		_invalid(i, "That cell is taken.")
		return
	if b.frozen_by[i] != 0 and b.frozen_by[i] != my_seat:
		_invalid(i, "That cell is frozen for you.")
		return
	_send_intent()
	session.request_place(i)


func _submit_item(slot: int, targets: Array) -> void:
	var err := ctrl.validate_item_use(slot, targets)
	_cancel_targeting()
	if err != "":
		_invalid(-1, err)
		return
	_send_intent()
	stats["items"] += 1
	session.request_item(slot, targets)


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
	var view := ctrl.public_view()
	if int(view["size"]) != board.n:
		_pending_relayout = true   # board size changed (placeholder replaced by a resync)
		return
	board.sync_from(view)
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
		NetSession.PHASE_BRACKET:
			Router.go("lan_bracket")
		NetSession.PHASE_RESULT:
			# The host's result (champion, replay note) arrived after our panel: show it once.
			if _result != null and is_instance_valid(_result) and session.last_result != _shown_result:
				_result.queue_free()
				_result = null
				_show_result(false)


# ------------------------------------------------------------------ menus
func _make_pause_menu() -> PauseMenu:
	return PauseMenu.new(vp, true)


func _quit_from_pause() -> void:
	_resume()
	_confirm_leave()


func _confirm_leave() -> void:
	var dlg := ConfirmDialog.new(vp, "CLOSE THE ROOM FOR EVERYONE?" if session.is_host() else "LEAVE THE ROOM? YOU FORFEIT A MATCH YOU ARE PLAYING.")
	layer.add_child(dlg)
	if await dlg.ask():
		_leave_now()


func _leave_now() -> void:
	session.leave()
	Router.go("lan_menu")


func _rematch() -> void:
	if session.is_host():
		if cfg != null and session.room.tournament:
			session.show_bracket()
		else:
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
		SaveManager.add_match({
			"time": int(Time.get_unix_time_from_system()), "mode": cfg.mode, "size": cfg.board_size,
			"win": cfg.win_length, "winner": s.winner, "reason": s.end_reason, "turns": s.turn.turn_count,
			"p1": names[1], "p2": names[2], "cpu": false, "level": 0, "lan": true,
		})
	await _wait(0.5)
	# (a resize during the wait rebuilds the screen, which already shows the panel)
	if is_inside_tree() and (_result == null or not is_instance_valid(_result)):
		_show_result(true)


func _show_result(with_sound: bool) -> void:
	var s := ctrl.state
	var kind := "draw"
	var headline := "A DRAW!"
	var sub := "THE BOARD IS FULL. NOBODY WINS." if s.end_reason != "action_limit" else "TOO MANY MOVES. CALLED A DRAW."
	if s.status == MatchState.Status.WON:
		var w := s.winner
		if my_seat == 0:
			kind = "victory"
			headline = "%s WINS!" % _nm(w)
		elif w == my_seat:
			kind = "victory"
			headline = "VICTORY!"
		else:
			kind = "defeat"
			headline = "DEFEAT..."
		match s.end_reason:
			"line": sub = "%s WINS WITH A LINE OF %d!" % [_nm(w), s.win_cells.size()]
			"hp": sub = "%s WINS - THE FOE IS OUT OF HEALTH!" % _nm(w)
			"disconnect": sub = "%s WINS - THE OTHER PLAYER LEFT." % _nm(w)
			_: sub = "%s WINS!" % _nm(w)
	var lr: Dictionary = session.last_result
	_shown_result = lr.duplicate(true)
	if str(lr.get("champion", "")) != "":
		sub += " %s IS CHAMPION!" % str(lr["champion"])
	elif str(lr.get("note", "")) != "":
		sub += " " + str(lr["note"])
	var stat_text := "TURNS %d - ITEMS %d - SMASHED %d" % [s.turn.turn_count, int(stats["items"]), int(stats["destroyed"])]
	var primary := ""
	var secondary := "LEAVE ROOM"
	if session.is_host():
		primary = "BRACKET" if session.room.tournament else "PLAY AGAIN"
		secondary = "LOBBY"
	else:
		stat_text = "WAITING FOR THE HOST..."
	_result_kind = kind
	_result = ResultPanel.new(vp, kind, s.winner, headline, sub, stat_text, primary, secondary)
	layer.add_child(_result)
	_result.rematch.connect(_rematch)
	_result.menu.connect(func():
		if session.is_host():
			session.to_lobby()
		else:
			_confirm_leave())
	_result.view_board.connect(_view_board)
	if with_sound:
		AudioManager.play("win" if kind == "victory" else ("lose" if kind == "defeat" else "draw"))
