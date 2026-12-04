extends "res://tests/test_case.gd"
## Real networking, in one process: several NetSessions, each under its own SceneMultiplayer, talking
## ENet over 127.0.0.1. Covers the handshake, passwords, a full room, lobby control, a whole
## authoritative match with mirrors checked against the host after every action, forged and
## out-of-turn intents, hidden-item privacy on the wire, reconnection, forfeits, the host leaving,
## latency, and a 4-player tournament. Runs from the runner via run_async().

var root: Node
var _n: int = 0
var _sessions: Array = []


func run_async(r: Node) -> void:
	root = r
	for t in ["live_handshake_and_rejections", "live_full_match", "live_reconnect_and_forfeit",
			"live_host_leaves", "live_latency", "live_tournament", "live_kick", "live_rejoin_after_result",
			"live_tournament_withdrawal"]:
		_current = "test_net_live.gd::" + t
		await call(t)
		_cleanup()
		await _frames(5)


# ------------------------------------------------------------------ helpers
func _mk(label: String) -> NetSession:
	_n += 1
	var holder := Node.new()
	holder.name = "NetTest%d_%s" % [_n, label]
	root.add_child(holder)
	var s := NetSession.new()
	s.name = "Session"
	holder.add_child(s)
	s.grace_seconds = 2.0
	s.reconnect_seconds = 2.5
	s.attempt_seconds = 1.0
	# Track what this session received, for privacy checks and mirrors.
	s.set_meta("leaks", [])
	s.set_meta("rejections", [])
	s.set_meta("ended", "")
	s.set_meta("lost", 0)
	s.batch.connect(func(b: Dictionary):
		var bad := NetProtocol.forbidden_path(b)
		if bad != "":
			s.get_meta("leaks").append(bad)
		var m: MatchMirror = s.get_meta("mirror") if s.has_meta("mirror") else null
		if m == null:
			return
		if b.get("resync", false) or int(b["seq"]) > m.seq:
			m.apply(b["snapshot"]))
	s.match_started.connect(func():
		var snap: Dictionary = s.match_info.get("snapshot", {})
		s.set_meta("mirror", MatchMirror.from_snapshot(snap)))
	s.rejected.connect(func(e: String): s.get_meta("rejections").append(e))
	s.ended.connect(func(r: String): s.set_meta("ended", r))
	s.link_lost.connect(func(): s.set_meta("lost", int(s.get_meta("lost")) + 1))
	_sessions.append(s)
	return s


func _cleanup() -> void:
	for s in _sessions:
		if is_instance_valid(s):
			s._shutdown()
			s.get_parent().queue_free()
	_sessions.clear()


func _frames(n: int) -> void:
	for i in n:
		await root.get_tree().process_frame


## Wait until cond() is true (or timeout seconds pass). Returns cond().
func _until(cond: Callable, timeout: float = 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000)
	while not cond.call() and Time.get_ticks_msec() < end:
		await root.get_tree().process_frame
	return cond.call()


func _room(cfg: GameConfig, cap: int = 4, pw: String = "") -> RoomSettings:
	var r := RoomSettings.new()
	r.name = "TEST ROOM"
	r.config = cfg
	r.capacity = cap
	r.set_password(pw)
	return r


func _join(c: NetSession, h: NetSession, name: String, pw: String = "", spectate: bool = false) -> Dictionary:
	var res := {"done": false, "ok": false, "reason": ""}
	var cb := func(ok: bool, reason: String):
		res["done"] = true
		res["ok"] = ok
		res["reason"] = reason
	c.join_result.connect(cb, CONNECT_ONE_SHOT)
	c.join("127.0.0.1", int(NetProtocol.GAME_PORTS[h.slot]), name, 2, pw, spectate)
	await _until(func(): return res["done"], 6.0)
	if res["ok"]:
		await _until(func(): return c.members.size() == h.members.size(), 3.0)
	return res


func _mirror(s: NetSession) -> MatchMirror:
	return s.get_meta("mirror") if s.has_meta("mirror") else null


## Play one whole action (optional item + placement) for whoever's turn it is.
## Returns false if nothing could be played.
func _play_turn(h: NetSession, players: Dictionary, ai: AIPlayer) -> bool:
	var seat := h._match.current_seat()
	var actor: NetSession = players[seat]
	var m := _mirror(actor)
	var before := h._match.seq
	var act := ai.choose_action(m.ctrl.public_view())
	if act["item"] >= 0:
		actor.request_item(act["item"], act["targets"])
		await _until(func(): return h._match.seq > before or actor.get_meta("rejections").size() > 0, 3.0)
		if h._match.is_over():
			return true
		before = h._match.seq
	if h._match.current_seat() != seat:
		return true
	var rej: int = actor.get_meta("rejections").size()
	actor.request_place(int(act["cell"]))
	var ok: bool = await _until(func(): return h._match.seq > before or actor.get_meta("rejections").size() > rej, 3.0)
	if h._match.seq == before:
		var legal := m.ctrl.legal_cells()
		if legal.is_empty():
			return false
		actor.request_place(int(legal[0]))
		ok = await _until(func(): return h._match.seq > before, 3.0)
	return ok


func _all_synced(h: NetSession, clients: Array) -> bool:
	for c in clients:
		var m := _mirror(c)
		if m == null or m.seq != h._match.seq:
			return false
	return true


# ------------------------------------------------------------------ scenarios
func live_handshake_and_rejections() -> void:
	var h := _mk("host")
	eq(h.host(_room(GameConfig.classic(), 3, "TEA"), "AYA", 0), "", "host opens a locked room")
	check(h.slot >= 0, "host got a slot")
	var no_pw := _mk("nopw")
	var r1: Dictionary = await _join(no_pw, h, "BO")
	check(not r1["ok"], "no password refused")
	eq(r1["reason"], "PASSWORD REQUIRED", "reason: password required")
	var bad_pw := _mk("badpw")
	var r2: Dictionary = await _join(bad_pw, h, "BO", "COFFEE")
	eq(r2["reason"], "WRONG PASSWORD", "reason: wrong password")
	var a := _mk("a")
	var r3: Dictionary = await _join(a, h, "BO", "TEA")
	check(r3["ok"], "right password accepted")
	eq(a.my_mid, 2, "client got a member id")
	eq(int(a.member(a.my_mid).get("seat", -1)), 2, "second person plays O")
	var b := _mk("b")
	var r4: Dictionary = await _join(b, h, "CY", "TEA")
	check(r4["ok"], "third joins")
	eq(int(h.member(b.my_mid).get("seat", -1)), 0, "third person spectates")
	var c := _mk("c")
	var r5: Dictionary = await _join(c, h, "DAN", "TEA")
	check(not r5["ok"], "capacity 3 is full")
	eq(r5["reason"], "ROOM IS FULL", "reason: full")
	eq(h.members.size(), 3, "host roster has 3")
	check(not h.can_start(), "O is not ready")
	a.set_ready(true)
	check(await _until(func(): return h.can_start()), "ready makes the room startable")
	eq(a.members.size(), 3, "client sees the roster")
	check(a.room.locked() and a.room.config.seed_value == 0, "client sees public room settings only")
	# a spectators-off 2-seat room refuses a third person even as a spectator
	var h2 := _mk("host2")
	var r2s := _room(GameConfig.classic(), 2)
	r2s.spectators = false
	eq(h2.host(r2s, "EVE", 1), "", "second host on another slot")
	check(h2.slot != h.slot, "different port slot")
	var d := _mk("d")
	check((await _join(d, h2, "FAY"))["ok"], "fills O")
	var e := _mk("e")
	eq((await _join(e, h2, "GUS"))["reason"], "ROOM IS FULL", "2-seat room full")
	var nobody := _mk("nobody")
	nobody.attempt_seconds = 1.0
	var res := {"done": false, "reason": ""}
	nobody.join_result.connect(func(ok, reason):
		res["done"] = true
		res["reason"] = reason, CONNECT_ONE_SHOT)
	nobody.join("127.0.0.1", 47199, "X", 0)
	await _until(func(): return res["done"], 4.0)
	eq(res["reason"], "NO ROOM AT THAT ADDRESS", "nothing listening")


func live_full_match() -> void:
	var h := _mk("host")
	eq(h.host(_room(GameConfig.battle(5, 4), 4), "AYA", 0), "", "host battle room")
	var a := _mk("a")
	var b := _mk("spec")
	check((await _join(a, h, "BO"))["ok"], "player joins")
	check((await _join(b, h, "CY", "", true))["ok"], "spectator joins")
	a.set_ready(true)
	await _until(func(): return h.can_start())
	check(h.start(), "host starts")
	check(await _until(func(): return _mirror(a) != null and _mirror(b) != null and _mirror(h) != null), "everyone got the match")
	eq(a.my_seat(), 2, "client is O")
	eq(b.my_seat(), 0, "spectator has no seat")
	eq(h.my_seat(), 1, "host is X")
	check(_mirror(a).ctrl.state.hidden.is_empty(), "client mirror has no hidden map")
	# someone walks in during the match: they watch from the current state
	h.request_place(12)
	await _until(func(): return _mirror(a).seq == 1)
	var late := _mk("late")
	check((await _join(late, h, "DAN"))["ok"], "late spectator admitted mid-match")
	check(await _until(func(): return _mirror(late) != null and _mirror(late).seq == 1), "late spectator got the current state")
	eq(late.my_seat(), 0, "late joiner only watches")
	eq(_mirror(late).ctrl.public_view(), h._match.ctrl.public_view(), "late joiner sees the same board")
	late._shutdown()
	await _until(func(): return h.members.size() == 3, 10.0)
	# forged / invalid intents
	b.request_place(0)
	check(await _until(func(): return b.get_meta("rejections").size() > 0), "spectator move rejected")
	# probe with whoever is NOT on turn (the first move may have found an extra-turn item)
	var off: NetSession = h if h._match.ctrl.current_player() != h.my_seat() else a
	off.request_place(0)
	check(await _until(func(): return off.get_meta("rejections").size() > 0), "out-of-turn move rejected (host too)")
	a.rpc_id(1, "_h_place", "0")   # wrong type straight onto the wire
	a.rpc_id(1, "_h_item", 0, "junk")
	a.rpc_id(1, "_h_place", 99999)
	await _frames(20)
	eq(h._match.seq, 1, "nothing was accepted")
	# play the whole match
	var ai := AIPlayer.new(1, 5)
	var players := {1: h, 2: a}
	var steps := 0
	var synced_every_step := true
	while not h._match.is_over() and steps < 120:
		steps += 1
		if not await _play_turn(h, players, ai):
			break
		if not await _until(func(): return _all_synced(h, [a, b, h]), 3.0):
			synced_every_step = false
			break
		for s in [a, b]:
			if _mirror(s).ctrl.public_view() != h._match.ctrl.public_view():
				synced_every_step = false
	check(synced_every_step, "all mirrors equal the host after every action")
	check(h._match.is_over(), "match finished (%d turns)" % steps)
	check(await _until(func(): return a.phase == NetSession.PHASE_RESULT and b.phase == NetSession.PHASE_RESULT), "everyone sees the result")
	eq(a.last_result.get("winner", -1), h.last_result.get("winner", -2), "same winner everywhere")
	for s in [a, b]:
		eq(s.get_meta("leaks"), [], "%s received no hidden-item data" % s.get_parent().name)
		check(_mirror(s).ctrl.state.hidden.is_empty(), "mirror stayed blind")
	# play again keeps the seats
	check(h.play_again(), "play again")
	check(await _until(func(): return a.phase == NetSession.PHASE_MATCH and _mirror(a).seq == 0), "new match reached the client")
	h.to_lobby()
	check(await _until(func(): return a.phase == NetSession.PHASE_LOBBY), "back to the lobby")


func live_reconnect_and_forfeit() -> void:
	var h := _mk("host")
	h.grace_seconds = 3.0
	# no hidden items: a revealed extra-move item would make "O moves next" depend on the seed
	var cfg := GameConfig.advanced(5, 4)
	cfg.items_enabled = false
	h.host(_room(cfg, 3), "AYA", 0)
	var a := _mk("a")
	check((await _join(a, h, "BO"))["ok"], "join")
	a.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return _mirror(a) != null)
	h.request_place(12)
	await _until(func(): return _mirror(a).seq == 1)
	var token := a.token()
	check(token != "", "client holds a rejoin token")
	# the client's app dies without saying goodbye
	a._mp.multiplayer_peer.close()
	a._shutdown()
	check(await _until(func(): return not h.members[1]["online"], 10.0), "host notices the drop")
	check(await _until(func(): return h._match.paused), "match pauses for the missing player")
	h.request_place(0)
	check(await _until(func(): return h.get_meta("rejections").size() > 0), "no moves while paused")
	# it restarts and rejoins with its token
	var a2 := _mk("a2")
	var res := {"ok": false}
	a2.join_result.connect(func(ok, _r): res["ok"] = ok, CONNECT_ONE_SHOT)
	a2.join("127.0.0.1", int(NetProtocol.GAME_PORTS[h.slot]), "BO", 2, "", false, token)
	check(await _until(func(): return res["ok"]), "rejoined")
	eq(a2.my_mid, 2, "same member id")
	check(await _until(func(): return _mirror(a2) != null and _mirror(a2).seq == 1), "rejoined client got the match state")
	eq(a2.my_seat(), 2, "same seat")
	check(await _until(func(): return not h._match.paused), "match resumes")
	eq(h.members.size(), 2, "no duplicate member")
	a2.request_place(6)
	check(await _until(func(): return h._match.seq == 2), "rejoined player can move")
	# now it drops for good: forfeit after the grace period
	a2._mp.multiplayer_peer.close()
	a2._shutdown()
	check(await _until(func(): return h._match.is_over(), 15.0), "forfeit after grace")
	eq(h._match.ctrl.state.end_reason, "disconnect", "reason")
	eq(h._match.ctrl.state.winner, 1, "the host wins by forfeit")
	eq(h.members.size(), 1, "the absent player is gone")


func live_host_leaves() -> void:
	var h := _mk("host")
	h.host(_room(GameConfig.classic(), 3), "AYA", 0)
	var a := _mk("a")
	var b := _mk("b")
	await _join(a, h, "BO")
	await _join(b, h, "CY")
	a.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return _mirror(a) != null and _mirror(b) != null)
	# polite close: everyone is told
	h.leave()
	check(await _until(func(): return a.get_meta("ended") != "" and b.get_meta("ended") != ""), "clients learn the room closed")
	eq(a.get_meta("ended"), "THE HOST CLOSED THE ROOM", "close reason")
	check(not a.is_active(), "client session is over")
	# abrupt: the host process vanishes mid-match
	var h2 := _mk("host2")
	h2.host(_room(GameConfig.classic(), 2), "AYA", 0)
	var c := _mk("c")
	await _join(c, h2, "DAN")
	c.set_ready(true)
	await _until(func(): return h2.can_start())
	h2.start()
	await _until(func(): return _mirror(c) != null)
	h2._mp.multiplayer_peer.close()
	h2._shutdown()
	check(await _until(func(): return int(c.get_meta("lost")) > 0, 10.0), "client notices and tries to reconnect")
	check(await _until(func(): return c.get_meta("ended") != "", 10.0), "client gives up")
	eq(c.get_meta("ended"), "HOST LEFT - MATCH CANCELLED", "match cancelled, never continued alone")


func live_latency() -> void:
	var h := _mk("host")
	h.host(_room(GameConfig.battle(4, 3), 2), "AYA", 0)
	var a := _mk("a")
	await _join(a, h, "BO")
	h.latency_ms = 150
	a.latency_ms = 150
	a.set_ready(true)
	check(await _until(func(): return h.can_start()), "ready arrives late but arrives")
	h.start()
	check(await _until(func(): return _mirror(a) != null), "match arrives")
	var ai := AIPlayer.new(1, 9)
	var players := {1: h, 2: a}
	var t0 := Time.get_ticks_msec()
	for i in 6:
		if h._match.is_over():
			break
		await _play_turn(h, players, ai)
	check(await _until(func(): return _all_synced(h, [a]), 3.0), "converges under 150 ms latency")
	eq(_mirror(a).ctrl.public_view(), h._match.ctrl.public_view(), "same view")
	check(Time.get_ticks_msec() - t0 > 300, "latency was really applied")


func live_tournament() -> void:
	var h := _mk("host")
	var r := _room(GameConfig.classic(), 5)
	r.tournament = true
	eq(h.host(r, "AYA", 0), "", "tournament room")
	var cs: Array = []
	for n in ["BO", "CY", "DAN"]:
		var c := _mk(n)
		check((await _join(c, h, n))["ok"], "%s joins" % n)
		eq(int(h.member(c.my_mid)["seat"]), NetProtocol.SEAT_ENTRANT, "%s is an entrant" % n)
		c.set_ready(true)
		cs.append(c)
	check(await _until(func(): return h.can_start()), "4 ready entrants")
	check(h.start(), "tournament starts")
	var everyone: Array = [h] + cs
	var by_mid := {}
	for s in everyone:
		by_mid[s.my_mid] = s
	var ai := AIPlayer.new(2, 3)
	var matches := 0
	var guard := 0
	while guard < 12:
		guard += 1
		await _until(func(): return h.phase == NetSession.PHASE_MATCH or h.phase == NetSession.PHASE_BRACKET)
		if h.phase == NetSession.PHASE_BRACKET:
			break
		await _until(func():
			for s in everyone:
				if _mirror(s) == null or _mirror(s).seq != 0 or s.phase != NetSession.PHASE_MATCH:
					return false
			return true)
		var mids: Dictionary = h.match_info["mids"]
		var players := {1: by_mid[int(mids[1])], 2: by_mid[int(mids[2])]}
		check(players[1] != players[2], "two different players")
		var steps := 0
		while not h._match.is_over() and steps < 30:
			steps += 1
			await _play_turn(h, players, ai)
		matches += 1
		check(await _until(func(): return h.phase == NetSession.PHASE_RESULT), "match %d result" % matches)
		await _until(func():
			for s in cs:
				if s.phase != NetSession.PHASE_RESULT:
					return false
			return true)
		if h.last_result.has("champion"):
			h.show_bracket()
			break
		h.next_match()
	check(matches >= 3, "at least 3 matches for 4 players (%d)" % matches)
	var t := Tournament.from_public(h.bracket)
	check(t.is_over(), "bracket finished")
	check(await _until(func(): return cs[0].phase == NetSession.PHASE_BRACKET), "clients see the final bracket")
	eq(Tournament.from_public(cs[0].bracket).champion(), t.champion(), "same champion everywhere")


func live_kick() -> void:
	var h := _mk("host")
	h.host(_room(GameConfig.classic(), 4), "AYA", 0)
	var a := _mk("a")
	var b := _mk("b")
	await _join(a, h, "BO")
	await _join(b, h, "CY")
	eq(h.set_seat(b.my_mid, 2), "", "host moves CY to O")
	check(await _until(func(): return int(a.member(a.my_mid)["seat"]) == 0), "BO swapped to spectator")
	h.kick(b.my_mid)
	check(await _until(func(): return b.get_meta("ended") != ""), "kicked client is told")
	eq(b.get_meta("ended"), "THE HOST REMOVED YOU", "kick reason")
	check(await _until(func(): return a.members.size() == 2), "others see them gone")
	check(h._mid_by_token(b.token()) == 0, "kicked token is void")


## A player whose app dies just as the match ends comes back during the result: they get the
## finished board (not a stale or empty one), and no pause.
func live_rejoin_after_result() -> void:
	var h := _mk("host")
	h.grace_seconds = 8.0
	h.host(_room(GameConfig.classic(), 3), "AYA", 0)
	var a := _mk("a")
	check((await _join(a, h, "BO"))["ok"], "join")
	a.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return _mirror(a) != null)
	var token := a.token()
	a._mp.multiplayer_peer.close()
	a._shutdown()
	check(await _until(func(): return not h.members[1]["online"], 10.0), "host notices the drop")
	# O is gone, so the match ends while they are away (here: the host forfeits it to them)
	h._match.forfeit(1, "disconnect")
	h._broadcast_batch({"seq": h._match.seq, "events": [], "snapshot": h._match.snapshot()})
	eq(h.phase, NetSession.PHASE_RESULT, "host shows the result")
	var a2 := _mk("a2")
	var res := {"ok": false}
	a2.join_result.connect(func(ok, _r): res["ok"] = ok, CONNECT_ONE_SHOT)
	a2.join("127.0.0.1", int(NetProtocol.GAME_PORTS[h.slot]), "BO", 2, "", false, token)
	check(await _until(func(): return res["ok"]), "rejoined during the result")
	check(await _until(func(): return _mirror(a2) != null), "got the match")
	check(await _until(func(): return a2.phase == NetSession.PHASE_RESULT), "in the result phase")
	check(_mirror(a2).ctrl.state.is_over(), "the board they see is the finished one")
	eq(_mirror(a2).ctrl.state.winner, 2, "with the right winner")
	eq(a2.my_seat(), 2, "still O")
	check(a2.pause_info.is_empty(), "not paused")
	eq(a2.last_result.get("winner", -1), 2, "result reached them")


## An entrant leaves in the middle of a bracket match: they forfeit THAT match, nothing else is
## decided, and the bracket goes on with the others.
func live_tournament_withdrawal() -> void:
	var h := _mk("host")
	var r := _room(GameConfig.classic(), 5)
	r.tournament = true
	h.host(r, "AYA", 0)
	var cs: Array = []
	for n in ["BO", "CY", "DAN"]:
		var c := _mk(n)
		check((await _join(c, h, n))["ok"], "%s joins" % n)
		c.set_ready(true)
		cs.append(c)
	await _until(func(): return h.can_start())
	check(h.start(), "tournament starts")
	var mids: Dictionary = h.match_info["mids"]
	var cur: Dictionary = h._tournament.playing.duplicate()
	check(not cur.is_empty(), "the host knows which match is being played")
	var leaver := int(mids[2])
	var stayer := int(mids[1])
	if leaver == h.my_mid:   # make sure a client leaves, not the host
		leaver = int(mids[1])
		stayer = int(mids[2])
	var before: Array = h._tournament.rounds.duplicate(true)
	var who: NetSession = null
	for c in cs:
		if c.my_mid == leaver:
			who = c
	who.leave()
	check(await _until(func(): return h.phase == NetSession.PHASE_RESULT, 5.0), "the match ends by forfeit")
	eq(h._match.ctrl.state.end_reason, "disconnect", "reason")
	var m: Dictionary = h._tournament.rounds[cur["round"]][cur["index"]]
	eq(int(h._tournament.entrants[m["winner"]]["mid"]), stayer, "the one who stayed wins that match")
	var changed := 0
	for ri in before.size():
		for i in before[ri].size():
			if int(h._tournament.rounds[ri][i]["winner"]) != int(before[ri][i]["winner"]):
				changed += 1
	eq(changed, 1, "no other match was decided")
	check(not h.last_result.has("champion"), "nobody crowned early")
	check(h.next_match(), "the next match starts")
	check(not h.next_match(), "a second press does nothing")
	var nm: Dictionary = h.match_info["mids"]
	check(int(nm[1]) != leaver and int(nm[2]) != leaver, "the leaver does not play again")
