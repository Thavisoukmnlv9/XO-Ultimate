extends "res://tests/test_net_live.gd"
## LAN party over real sockets, in one process: a room with up to 8 seats (people and CPUs), character
## uniqueness, rules synced to every client, the synced countdown, delta batches that rebuild the host's
## board on every client, CPU seats played by the host, privacy, invalid requests, forfeit-elimination
## and recovery from a corrupted client. Same helpers as test_net_live.gd.


func run_async(r: Node) -> void:
	root = r
	for t in ["party_lobby_seats_and_characters", "party_countdown", "party_match_with_cpus",
			"party_forfeit_elimination", "party_resync_recovers", "party_eight_seats"]:
		_current = "test_net_party_live.gd::" + t
		await call(t)
		_cleanup()
		await _frames(5)


func _party(players: int, size: int = 7, preset: String = "CHAOS PARTY", cap: int = 10) -> RoomSettings:
	var rs := RoomSettings.new()
	rs.name = "PARTY TEST"
	var cfg := RuleSet.builtin(preset).config
	cfg.players = players
	cfg.board_size = size
	cfg.win_length = GameConfig.recommended_win(size)
	rs.config = cfg
	rs.capacity = cap
	rs.normalize()
	return rs


func _fast(s: NetSession) -> void:
	s.cpu_delay = 0.03
	s.countdown_seconds = 1


# ------------------------------------------------------------------ lobby
func party_lobby_seats_and_characters() -> void:
	var h := _mk("host")
	var rs := _party(5)
	rs.config.item_pool[ItemTypes.Item.BOMB]["w"] = 41
	eq(h.host(rs, "AYA", 3), "", "host opens a party room")
	eq(int(h.me().get("seat", -1)), 1, "the host takes seat 1")
	var a := _mk("a")
	var b := _mk("b")
	check((await _join(a, h, "BO"))["ok"], "first guest joins")   # _join asks for character 2
	check((await _join(b, h, "CY"))["ok"], "second guest joins")
	eq([int(h.me()["seat"]), int(a.me()["seat"]), int(b.me()["seat"])], [1, 2, 3], "guests fill the next seats")
	var av := {int(h.me()["avatar"]): true, int(a.me()["avatar"]): true, int(b.me()["avatar"]): true}
	eq(av.size(), 3, "three people, three different characters")
	check(int(h.me()["avatar"]) == 3 and int(a.me()["avatar"]) == 2, "the first to ask keeps their choice")
	# rules reach every client and are the host's, whole
	check(a.room.is_party() and a.room.config.players == 5, "guest sees a 5-seat party")
	eq(a.room.config.item_pool[ItemTypes.Item.BOMB]["w"], 41, "item weights are synced")
	eq(a.room.config.to_dict(), _no_seed(h.room.config), "the guest's rules equal the host's")
	check(a.room.config.seed_value == 0, "no seed on the guest")
	# character choice: taken ones are refused, free ones accepted
	a.request_avatar(int(h.me()["avatar"]))
	check(await _until(func(): return a.get_meta("rejections").size() > 0), "a taken character is refused")
	eq(a.get_meta("rejections")[0], "That character is taken.", "with a reason")
	var free := 7
	while free in av:
		free -= 1
	a.request_avatar(free)
	check(await _until(func(): return int(h.member(a.my_mid)["avatar"]) == free), "a free character is accepted")
	check(await _until(func(): return int(b.member(a.my_mid)["avatar"]) == free), "and everyone sees it")
	# the host may allow copies
	var rs2 := RoomSettings.from_dict(h.room.to_private())
	rs2.dup_avatars = true
	eq(h.update_settings(rs2), "", "host allows duplicate characters")
	await _until(func(): return b.room.dup_avatars)
	b.request_avatar(int(h.me()["avatar"]))
	check(await _until(func(): return int(h.member(b.my_mid)["avatar"]) == int(h.me()["avatar"])), "a copy is allowed now")
	var rs3 := RoomSettings.from_dict(h.room.to_private())
	rs3.dup_avatars = false
	h.update_settings(rs3)
	var seen := {}
	for m in h.members:
		check(not seen.has(int(m["avatar"])), "turning copies off makes characters unique again")
		seen[int(m["avatar"])] = true
	# CPUs
	check(not h.can_start(), "seats 4 and 5 are still open")
	eq(h.start_blocker(), "FILL EVERY SEAT", "the blocker says why")
	eq(h.add_cpu(0, 2), "", "CPU in the first open seat")
	eq(h.add_cpu(0, 0), "", "CPU in the next one")
	eq(h.add_cpu(0, 1), "No free seat.", "no seat left")
	await _until(func(): return a.cpus.size() == 2)
	eq(a.cpus.keys(), [4, 5], "clients see the CPU seats")
	check(int(a.cpus[4]["avatar"]) != int(a.cpus[5]["avatar"]), "CPUs get different characters too")
	eq(h.set_cpu_level(4, 0), "", "change a CPU level")
	eq(h.set_cpu_level(9, 0), "No CPU there.", "bad seat")
	check(not h.can_start(), "two people are not ready")
	a.set_ready(true)
	b.set_ready(true)
	check(await _until(func(): return h.can_start()), "everyone ready (CPUs always are)")
	# a person can take a CPU's chair
	eq(h.set_seat(b.my_mid, 5), "", "move a guest onto a CPU seat")
	check(not h.cpus.has(5), "the CPU made room")
	check(await _until(func(): return int(b.member(b.my_mid)["seat"]) == 5), "the guest sits in seat 5")
	check(not h.can_start(), "moving un-readies")
	check(h.party_seats()[2]["kind"] == "open", "their old seat is open")
	# shrinking the party moves people and CPUs out of seats that no longer exist
	var rs4 := RoomSettings.from_dict(h.room.to_private())
	rs4.config.players = 3
	eq(h.update_settings(rs4), "", "fewer seats")
	check(await _until(func(): return a.room.config.players == 3 and a.cpus.is_empty()), "extra CPU seats are gone")
	eq(int(b.member(b.my_mid)["seat"]), 3, "the guest from seat 5 is seated again")
	# a spectator
	var sp := _mk("watcher")
	var rs5 := RoomSettings.from_dict(h.room.to_private())
	rs5.config.players = 3
	h.update_settings(rs5)
	check((await _join(sp, h, "DAN", "", true))["ok"], "spectator joins a party room")
	eq(int(sp.me()["seat"]), 0, "spectators have no seat")
	eq(h.update_settings(_party(8, 14, "CHAOS PARTY", 2)), "More people are here than that room holds.", "capacity guards the roster")


func _no_seed(c: GameConfig) -> Dictionary:
	var d := c.to_dict()
	d["seed_value"] = 0
	return d


# ------------------------------------------------------------------ countdown
func party_countdown() -> void:
	var h := _mk("host")
	_fast(h)
	h.countdown_seconds = 3
	h.host(_party(3), "AYA", 0)
	var a := _mk("a")
	var b := _mk("b")
	await _join(a, h, "BO")
	await _join(b, h, "CY")
	var seen_a: Array = []
	a.changed.connect(func():
		if seen_a.is_empty() or seen_a[-1] != a.countdown:
			seen_a.append(a.countdown))
	a.set_ready(true)
	b.set_ready(true)
	await _until(func(): return h.can_start())
	check(h.start(), "host starts the countdown")
	check(not h.start(), "a second press does nothing")
	check(not h.can_start(), "cannot start twice")
	check(await _until(func(): return a.countdown == 3 and b.countdown == 3 and h.countdown == 3), "everyone sees 3")
	eq(h.update_settings(RoomSettings.from_dict(h.room.to_private())), "The match is about to start.", "rules are locked during the countdown")
	eq(h.set_seat(a.my_mid, 0), "The match is about to start.", "seats are locked too")
	check(await _until(func(): return _mirror(a) != null and _mirror(b) != null and _mirror(h) != null, 8.0), "the match began for all")
	check(2 in seen_a and 1 in seen_a, "the countdown went 3, 2, 1 on the client (%s)" % str(seen_a))
	eq(a.countdown, 0, "countdown is over")
	eq(a.phase, NetSession.PHASE_MATCH, "match phase")
	# cancelled: someone un-readies
	h.to_lobby()
	await _until(func(): return a.phase == NetSession.PHASE_LOBBY and b.phase == NetSession.PHASE_LOBBY)
	a.set_ready(true)
	b.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return a.countdown > 0)
	b.set_ready(false)
	check(await _until(func(): return a.countdown == 0 and h.countdown == 0 and b.countdown == 0), "un-readying cancels")
	await _frames(40)
	eq(h.phase, NetSession.PHASE_LOBBY, "still in the lobby")
	check(_mirror(h) != null and _mirror(h).seq == 0 or h.phase == NetSession.PHASE_LOBBY, "no match began")
	# cancelled: someone leaves
	b.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return a.countdown > 0)
	b.leave()
	check(await _until(func(): return a.countdown == 0 and h.countdown == 0), "leaving cancels")
	check(await _until(func(): return h.members.size() == 2), "the leaver is gone")
	check(h.party_seats()[2]["kind"] == "open", "their seat is open again")
	eq(h.start_blocker(), "FILL EVERY SEAT", "so the host cannot start yet")
	# the host can cancel too
	eq(h.add_cpu(0, 1), "", "a CPU fills the seat")
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return h.countdown > 0)
	h.cancel_countdown()
	check(await _until(func(): return a.countdown == 0), "host cancels")
	eq(h.phase, NetSession.PHASE_LOBBY, "still waiting")


# ------------------------------------------------------------------ a whole match
func party_match_with_cpus() -> void:
	var h := _mk("host")
	_fast(h)
	h.host(_party(4, 10), "AYA", 0)   # a 10x10 board: games last past the periodic snapshot even when the CPU gets lucky
	var a := _mk("a")
	var b := _mk("b")
	var spec := _mk("spec")
	await _join(a, h, "BO")
	await _join(b, h, "CY")
	h.add_cpu(0, 1)
	var resyncs := {"n": 0, "batches": 0, "deltas": 0}
	for s in [a, b, h]:
		s.batch.connect(func(bb: Dictionary):
			resyncs["batches"] += 1
			if bb.get("resync", false):
				resyncs["n"] += 1)
	a.set_ready(true)
	b.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	check(await _until(func(): return _mirror(a) != null and _mirror(b) != null and _mirror(h) != null, 8.0), "all three players got the match")
	check((await _join(spec, h, "EVE", "", true))["ok"], "a spectator joins during the match")
	check(await _until(func(): return _mirror(spec) != null), "spectator gets the board")
	eq([h.my_seat(), a.my_seat(), b.my_seat(), spec.my_seat()], [1, 2, 3, 0], "seats")
	eq(h.match_info["cpu"].keys(), [4], "seat 4 is a CPU")
	eq(a.match_info["names"][4], "CPU 4", "named")
	check(h.match_info["mids"][4] == 0, "no member behind the CPU seat")
	# invalid and repeated requests
	var off: NetSession = a if h._match.current_seat() != 2 else b
	off.request_place(0)
	check(await _until(func(): return off.get_meta("rejections").size() > 0), "out-of-turn move refused")
	spec.request_place(0)
	check(await _until(func(): return spec.get_meta("rejections").size() > 0), "spectator move refused")
	eq(spec.get_meta("rejections")[0], "Spectators cannot play.", "reason")
	spec.request_item(0, [])
	check(await _until(func(): return spec.get_meta("rejections").size() > 1), "spectator item refused")
	a.rpc_id(1, "_h_place", "0")
	a.rpc_id(1, "_h_item", 99, [1, 2, 3, 4, 5])
	a.rpc_id(1, "_h_place", -4)
	a.rpc_id(1, "_h_avatar", "x")
	await _frames(20)
	eq(h._match.seq, 0, "nothing was accepted")
	# play it all: humans drive their seats, the host drives its CPU
	var ais := {1: PartyAI.new(1, 11), 2: PartyAI.new(1, 12), 3: PartyAI.new(0, 13)}
	var players := {1: h, 2: a, 3: b}
	var steps := 0
	var synced := true
	while not h._match.is_over() and steps < 400:
		steps += 1
		var seat := h._match.current_seat()
		var before := h._match.seq
		if players.has(seat):
			var actor: NetSession = players[seat]
			var act: Dictionary = ais[seat].choose_action(_mirror(actor).ctrl.public_view())
			if int(act["item"]) >= 0:
				actor.request_item(int(act["item"]), act["targets"])
				await _until(func(): return h._match.seq > before or actor.get_meta("rejections").size() > 0, 3.0)
				if h._match.is_over() or h._match.current_seat() != seat:
					continue
			var b2 := h._match.seq
			actor.request_place(int(act["cell"]))
			await _until(func(): return h._match.seq > b2 or h._match.current_seat() != seat, 3.0)
			if h._match.seq == b2 and not h._match.is_over() and h._match.current_seat() == seat:
				actor.request_place(int(h._match.ctrl.legal_cells()[0]))
				await _until(func(): return h._match.seq > b2, 3.0)
		else:
			check(await _until(func(): return h._match.seq > before or h._match.is_over(), 4.0), "the CPU played its turn")
		if not await _until(func(): return _all_synced(h, [a, b, h, spec]), 3.0):
			synced = false
			break
		for s in [a, b, spec]:
			if _mirror(s).ctrl.public_view() != h._match.ctrl.public_view():
				synced = false
	check(synced, "every client equals the host after every batch")
	check(h._match.is_over(), "the match finished (%d steps, %d actions)" % [steps, h._match.seq])
	check(h._match.seq > MatchHost.FULL_EVERY, "long enough to cross a periodic full snapshot (%d)" % h._match.seq)
	eq(resyncs["n"], 0, "no resync was ever needed: deltas alone kept everyone in step")
	check(await _until(func(): return a.phase == NetSession.PHASE_RESULT and spec.phase == NetSession.PHASE_RESULT), "everyone sees the result")
	check(a.last_result.get("party", false) and a.last_result["ranking"].size() == 4, "the result carries a full ranking")
	eq(a.last_result["ranking"], h.last_result["ranking"], "same ranking everywhere")
	eq(a.last_result.get("winner", -1), h.last_result.get("winner", -2), "same winner everywhere")
	for s in [a, b, spec]:
		eq(s.get_meta("leaks"), [], "%s received no hidden data" % s.get_parent().name)
		check(_mirror(s).ctrl.state.hidden.is_empty(), "mirror stayed blind")
	# rematch keeps seats and CPUs
	check(h.play_again(), "rematch")
	check(await _until(func(): return a.phase == NetSession.PHASE_MATCH and _mirror(a).seq == 0), "new match reached a client")
	eq(a.match_info["cpu"].keys(), [4], "the CPU is still there")
	h.to_lobby()
	check(await _until(func(): return a.phase == NetSession.PHASE_LOBBY), "back to the lobby")
	eq(a.cpus.keys(), [4], "CPU seats survive the lobby")


# ------------------------------------------------------------------ leaving a free-for-all
func party_forfeit_elimination() -> void:
	var h := _mk("host")
	_fast(h)
	h.cpu_delay = 5.0   # the CPU stays out of the way: the test is about people leaving
	h.host(_party(4, 7, "CLASSIC BATTLE"), "AYA", 0)
	var a := _mk("a")
	var b := _mk("b")
	var c := _mk("c")
	await _join(a, h, "BO")
	await _join(b, h, "CY")
	await _join(c, h, "DAN")
	for s in [a, b, c]:
		s.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	check(await _until(func(): return _mirror(c) != null and _mirror(a) != null), "match started")
	# a leaves politely: only seat 2 is out, the game goes on
	a.leave()
	check(await _until(func(): return h._match.ctrl.state.is_out(2)), "the leaver is knocked out")
	check(not h._match.is_over(), "three seats remain, play continues")
	check(await _until(func(): return _mirror(b).ctrl.state.is_out(2)), "clients see them out")
	check(h._match.current_seat() != 2, "turns skip them")
	check(await _until(func(): return h.members.size() == 3), "their member is gone")
	# an abrupt loss waits for the grace period, then eliminates too
	h.grace_seconds = 1.0
	b._mp.multiplayer_peer.close()
	b._shutdown()
	check(await _until(func(): return h._match.paused), "the match pauses while b is away")
	check(await _until(func(): return h._match.ctrl.state.is_out(3), 10.0), "b is knocked out after the grace period")
	check(not h._match.paused, "play resumes")
	check(not h._match.is_over(), "two seats remain")
	# last one standing: c leaves, the host wins
	c.leave()
	check(await _until(func(): return h._match.is_over(), 5.0), "the match ends when one seat remains")
	eq(h._match.ctrl.state.winner, 1, "the host is the last one standing")
	eq(h._match.ctrl.state.end_reason, "disconnect", "reason")
	check(await _until(func(): return h.phase == NetSession.PHASE_RESULT), "result phase")
	eq(h.last_result["ranking"][0], 1, "winner ranked first")
	eq(h.last_result["ranking"].size(), 4, "everyone ranked")


# ------------------------------------------------------------------ a damaged client heals itself
func party_resync_recovers() -> void:
	var h := _mk("host")
	_fast(h)
	h.cpu_delay = 0.02
	h.host(_party(3, 7, "NO MERCY"), "AYA", 0)
	var a := _mk("a")
	await _join(a, h, "BO")
	h.add_cpu(0, 1)
	a.set_ready(true)
	await _until(func(): return h.can_start())
	h.start()
	await _until(func(): return _mirror(a) != null and a.phase == NetSession.PHASE_MATCH)
	var resyncs := {"n": 0}
	a.batch.connect(func(bb: Dictionary):
		if bb.get("resync", false):
			resyncs["n"] += 1)
	# play a few real batches first
	var ai := PartyAI.new(1, 3)
	for k in 6:
		var seat := h._match.current_seat()
		var before := h._match.seq
		if seat == 1:
			h.request_place(int(ai.choose_action(h._match.ctrl.public_view())["cell"]))
		elif seat == 2:
			a.request_place(int(ai.choose_action(_mirror(a).ctrl.public_view())["cell"]))
		await _until(func(): return h._match.seq > before, 3.0)
	await _until(func(): return _all_synced(h, [a]), 3.0)
	# damage the client's copy of the board: the next delta cannot hash to the host's value
	a.match_info["snapshot"]["owner"][0] = 7
	var mark := h._match.seq
	for k in 8:
		var seat := h._match.current_seat()
		var before := h._match.seq
		if seat == 1:
			h.request_place(int(ai.choose_action(h._match.ctrl.public_view())["cell"]))
		elif seat == 2:
			a.request_place(int(ai.choose_action(_mirror(a).ctrl.public_view())["cell"]))
		await _until(func(): return h._match.seq > before, 3.0)
	check(h._match.seq > mark, "the host kept playing")
	check(await _until(func(): return resyncs["n"] >= 1, 5.0), "the client noticed and asked for a resync")
	check(await _until(func(): return _mirror(a).seq == h._match.seq, 5.0), "and caught up")
	eq(_mirror(a).ctrl.public_view(), h._match.ctrl.public_view(), "its board equals the host's again")
	eq(a.match_info["snapshot"]["owner"], h._match.snapshot()["owner"], "so does the stored snapshot")
	# asking by hand works as well
	a.request_resync()
	check(await _until(func(): return resyncs["n"] >= 2, 3.0), "a manual resync is answered")


# ------------------------------------------------------------------ eight at once
func party_eight_seats() -> void:
	var h := _mk("host")
	_fast(h)
	h.cpu_delay = 0.0
	h.host(_party(8, 20, "CHAOS PARTY", 12), "AYA", 0)
	var clients: Array = []
	for i in 3:
		var c := _mk("c%d" % i)
		check((await _join(c, h, "P%d" % i))["ok"], "guest %d joined" % i)
		c.set_ready(true)
		clients.append(c)
	for k in 4:
		eq(h.add_cpu(0, k % 2), "", "CPU %d" % k)
	check(await _until(func(): return h.can_start()), "eight seats filled: 4 people, 4 CPUs")
	var chars := {}
	for s in h.party_seats():
		chars[int(s["avatar"])] = true
	eq(chars.size(), 8, "all eight characters are different")
	# four people in an 8 seat room: 3 guests + host, 4 CPUs
	h.start()
	check(await _until(func(): return _mirror(h) != null and _mirror(clients[2]) != null, 8.0), "8-seat 20x20 match began")
	eq(_mirror(h).ctrl.state.board.size, 20, "20x20 board on the client")
	eq(h.match_info["names"].size(), 8, "eight names")
	# the host's CPUs keep the game moving even when people are slow
	var ai := PartyAI.new(0, 5)
	var players := {1: h, 2: clients[0], 3: clients[1], 4: clients[2]}
	var steps := 0
	while not h._match.is_over() and steps < 70:
		steps += 1
		var seat := h._match.current_seat()
		var before := h._match.seq
		if players.has(seat):
			var actor: NetSession = players[seat]
			actor.request_place(int(ai.choose_action(_mirror(actor).ctrl.public_view())["cell"]))
		await _until(func(): return h._match.seq > before or h._match.is_over(), 4.0)
	check(h._match.seq >= 60, "ran %d actions with eight seats" % h._match.seq)
	check(await _until(func(): return _all_synced(h, clients + [h]), 5.0), "all clients caught up")
	for c in clients:
		eq(_mirror(c).ctrl.public_view(), h._match.ctrl.public_view(), "client equals host")
		eq(c.get_meta("leaks"), [], "no leaks")
