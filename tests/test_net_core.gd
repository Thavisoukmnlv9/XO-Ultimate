extends "res://tests/test_case.gd"
## LAN multiplayer logic without sockets: room codes, settings, protocol validation, the host's
## authority, hidden-item privacy, client mirrors and tournament brackets.

const I := ItemTypes.Item


# ------------------------------------------------------------------ room codes
func test_room_code_round_trip() -> void:
	for ip in ["192.168.1.20", "10.0.0.1", "0.0.0.0", "255.255.255.255", "127.0.0.1", "172.16.254.3"]:
		for slot in 4:
			var code := RoomCode.encode(ip, slot)
			eq(code.length(), RoomCode.LENGTH, "code length for %s" % ip)
			var d := RoomCode.decode(code)
			check(d["ok"], "decodes %s" % code)
			eq(d["ip"], ip, "ip round trip")
			eq(d["slot"], slot, "slot round trip")
			var p := RoomCode.decode(RoomCode.pretty(code).to_lower())
			eq(p.get("ip", ""), ip, "pretty / lower-case code decodes")


func test_room_code_rejects_garbage() -> void:
	for bad in ["", "ABC", "ABCDEFGH", "UUUUUUU", "!!!!!!!", "ZZZZZZZ"]:
		check(not RoomCode.decode(bad)["ok"], "rejects '%s'" % bad)
	eq(RoomCode.encode("1.2.3", 0), "", "bad ip")
	eq(RoomCode.encode("1.2.3.4", 4), "", "bad slot")
	eq(RoomCode.encode("1.2.3.256", 0), "", "octet range")
	# Crockford look-alikes: O -> 0, I / L -> 1
	var code := RoomCode.encode("10.1.1.1", 1)
	var alt := code.replace("0", "O").replace("1", "I")
	eq(RoomCode.decode(alt).get("ip", ""), "10.1.1.1", "look-alike letters accepted")


# ------------------------------------------------------------------ settings / protocol
func test_room_settings_validation() -> void:
	var r := RoomSettings.new()
	eq(r.validate(), "", "default room is valid")
	r.capacity = 9
	check(r.validate() != "", "capacity above 8")
	r.capacity = 1
	check(r.validate() != "", "capacity below 2")
	r.capacity = 4
	r.spectators = false
	check(r.validate() != "", "match room without spectators holds 2")
	r.normalize()
	eq(r.capacity, 2, "normalize clamps to 2")
	r.tournament = true
	r.normalize()
	eq(r.capacity, 3, "tournament needs 3")
	eq(r.validate(), "", "tournament valid")
	r.name = "!!!"
	check(r.validate() != "", "unprintable name")
	r.name = "DOJO"
	r.config = GameConfig.advanced(4, 5)
	check(r.validate() != "", "config validated too")


func test_room_settings_public_has_no_secrets() -> void:
	var r := RoomSettings.new()
	r.set_password("SAKURA")
	r.config = GameConfig.battle(5, 4)
	r.config.seed_value = 1234
	var pub := r.to_public()
	check(pub["locked"], "locked flag")
	check(not pub.has("pw_hash"), "no hash in public")
	check(not pub["config"].has("seed_value"), "no seed in public")
	eq(NetProtocol.forbidden_path(pub), "", "public room passes the privacy guard")
	var back := RoomSettings.from_dict(r.to_private())
	eq(back.pw_hash, r.pw_hash, "private round trip keeps the hash")
	eq(back.config.seed_value, 0, "seed never restored")


func test_password_proof() -> void:
	var h := NetProtocol.password_hash("SAKURA")
	check(h != "" and h != "SAKURA", "hashed")
	eq(NetProtocol.password_hash(""), "", "empty = open")
	var nonce := NetProtocol.random_hex(16)
	eq(nonce.length(), 32, "nonce hex")
	eq(NetProtocol.password_proof(h, nonce), NetProtocol.password_proof(NetProtocol.password_hash("SAKURA"), nonce), "same password, same proof")
	check(NetProtocol.password_proof(h, nonce) != NetProtocol.password_proof(NetProtocol.password_hash("SAKURa"), nonce), "different password")
	check(NetProtocol.password_proof(h, nonce) != NetProtocol.password_proof(h, NetProtocol.random_hex(16)), "proof bound to the nonce")


func test_clean_name() -> void:
	eq(NetProtocol.clean_name("  aya  "), "AYA", "upper + trim")
	eq(NetProtocol.clean_name("a<b>c{}"), "ABC", "unprintable dropped")
	eq(NetProtocol.clean_name("ABCDEFGHIJKLMNOP").length(), NetProtocol.MAX_NAME, "length cap")
	eq(NetProtocol.clean_name(12), "12", "non-string coerced")


func test_parse_hello() -> void:
	var good := {"game": NetProtocol.GAME, "v": NetProtocol.VERSION, "name": "aya", "avatar": 3, "token": "t", "proof": ""}
	var h := NetProtocol.parse_hello(good)
	eq(h.get("name", ""), "AYA", "valid hello")
	var bad_v := good.duplicate()
	bad_v["v"] = 99
	check(NetProtocol.parse_hello(bad_v).is_empty(), "wrong version")
	var bad_game := good.duplicate()
	bad_game["game"] = "other"
	check(NetProtocol.parse_hello(bad_game).is_empty(), "wrong game")
	var bad_name := good.duplicate()
	bad_name["name"] = "%%%"
	check(NetProtocol.parse_hello(bad_name).is_empty(), "empty name after cleaning")
	var bad_type := good.duplicate()
	bad_type["avatar"] = "3"
	check(NetProtocol.parse_hello(bad_type).is_empty(), "avatar must be int")
	var huge := good.duplicate()
	huge["token"] = "x".repeat(200)
	check(NetProtocol.parse_hello(huge).is_empty(), "oversized token")
	var av := good.duplicate()
	av["avatar"] = 99
	eq(NetProtocol.parse_hello(av)["avatar"], NetProtocol.AVATARS - 1, "avatar clamped")


func test_decode_bytes() -> void:
	var d := {"a": 1}
	eq(NetProtocol.decode(NetProtocol.encode(d)), d, "round trip")
	check(NetProtocol.decode(PackedByteArray()).is_empty(), "empty")
	check(NetProtocol.decode(PackedByteArray([1, 2, 3])).is_empty(), "garbage")
	check(NetProtocol.decode(var_to_bytes([1, 2])).is_empty(), "not a dictionary")
	var big := PackedByteArray()
	big.resize(NetProtocol.MAX_PACKET + 1)
	check(NetProtocol.decode(big).is_empty(), "oversized")


func test_discovery_packets() -> void:
	check(NetProtocol.is_query(NetProtocol.discovery_query()), "query recognised")
	check(not NetProtocol.is_query("hello".to_utf8_buffer()), "junk is not a query")
	check(not NetProtocol.is_query(JSON.stringify({"game": "x", "q": 1}).to_utf8_buffer()), "other game")
	var rep := NetProtocol.discovery_reply({"name": "dojo", "host": "aya", "players": 2, "capacity": 4, "mode": 2,
		"size": 5, "win": 4, "status": "open", "locked": true, "slot": 1, "id": "ab12"})
	var p := NetProtocol.parse_reply(rep)
	eq(p.get("name", ""), "DOJO", "reply parsed")
	eq(p.get("id", ""), "ab12", "room id")
	eq(NetProtocol.parse_reply(NetProtocol.discovery_reply({"slot": 0, "id": "<script>"}))["id"], "", "bad id dropped")
	eq(p.get("port", 0), NetProtocol.GAME_PORTS[1], "port from slot")
	check(p.get("locked", false), "locked")
	check(NetProtocol.parse_reply(NetProtocol.discovery_reply({"slot": 9})).is_empty(), "bad slot rejected")
	var weird := NetProtocol.parse_reply(NetProtocol.discovery_reply({"slot": 0, "players": 99, "status": "hacked", "size": 40}))
	eq(weird["players"], NetProtocol.MAX_ROOM, "players clamped")
	eq(weird["status"], "open", "unknown status")
	eq(weird["size"], 20, "size clamped")


func test_parse_address() -> void:
	eq(NetProtocol.parse_address("192.168.0.5"), {"ip": "192.168.0.5", "port": NetProtocol.GAME_PORTS[0]}, "plain ip")
	eq(NetProtocol.parse_address(" 10.0.0.2:47152 "), {"ip": "10.0.0.2", "port": 47152}, "ip:port")
	eq(NetProtocol.parse_address("localhost")["ip"], "127.0.0.1", "localhost")
	check(NetProtocol.parse_address("10.0.0").is_empty(), "short ip")
	check(NetProtocol.parse_address("10.0.0.1:abc").is_empty(), "bad port")
	check(NetProtocol.parse_address("10.0.0.1:70000").is_empty(), "port range")
	check(NetProtocol.parse_address("").is_empty(), "empty")


func test_privacy_guard() -> void:
	eq(NetProtocol.forbidden_path({"a": [1, {"b": 2}]}), "", "clean payload")
	check(NetProtocol.forbidden_path({"hidden": {}}) != "", "hidden key")
	check(NetProtocol.forbidden_path({"x": [{"rng_state": "1"}]}) != "", "nested rng")
	check(NetProtocol.forbidden_path({"config": {"seed_value": 3}}) != "", "seed")
	check(NetProtocol.forbidden_path({"o": RefCounted.new()}) != "", "objects never sent")


# ------------------------------------------------------------------ host authority
func _host(cfg: GameConfig, seed_value: int = 11) -> MatchHost:
	cfg.seed_value = seed_value
	return MatchHost.new(cfg)


func test_host_rejects_wrong_seat_and_bad_input() -> void:
	var h := _host(GameConfig.classic())
	check(not h.handle_place(2, 4)["ok"], "O cannot move first")
	check(not h.handle_place(0, 4)["ok"], "spectator cannot move")
	check(not h.handle_place(7, 4)["ok"], "nonsense seat")
	check(not h.handle_place(1, -1)["ok"], "off board")
	check(not h.handle_place(1, 9)["ok"], "off board high")
	check(not h.handle_place(1, "4")["ok"], "cell must be an int")
	check(not h.handle_place(1, 4.0)["ok"], "no floats")
	eq(h.seq, 0, "rejections do not advance seq")
	var r := h.handle_place(1, 4)
	check(r["ok"], "X plays")
	eq(r["seq"], 1, "seq 1")
	check(not h.handle_place(1, 0)["ok"], "X cannot move twice")
	check(not h.handle_place(2, 4)["ok"], "taken cell")
	check(not h.handle_item(2, 0, [0])["ok"], "no item to use")
	check(not h.handle_item(2, "0", [0])["ok"], "slot type")
	check(not h.handle_item(2, 0, [0, 1, 2])["ok"], "too many targets")
	check(not h.handle_item(2, 0, "x")["ok"], "targets type")


func test_host_paused_and_over() -> void:
	var h := _host(GameConfig.classic())
	h.paused = true
	check(not h.handle_place(1, 0)["ok"], "paused")
	h.paused = false
	for c in [0, 3, 1, 4, 2]:
		check(h.handle_place(h.current_seat(), c)["ok"], "line move %d" % c)
	check(h.is_over(), "X won")
	check(not h.handle_place(2, 8)["ok"], "no moves after the end")
	check(not h.forfeit(2)["ok"], "no forfeit after the end")


func test_host_forfeit() -> void:
	var h := _host(GameConfig.battle(5, 4))
	h.handle_place(1, 0)
	var r := h.forfeit(1, "disconnect")
	check(r["ok"], "forfeit accepted")
	eq(r["snapshot"]["winner"], 2, "the other side wins")
	eq(r["snapshot"]["end_reason"], "disconnect", "reason")
	check(has_event(r["events"], "win"), "win event")


func test_host_items_validated() -> void:
	var h := _host(GameConfig.battle(5, 4, false, false))
	h.ctrl.state.hidden.clear()
	h.ctrl.state.inventories[1].append(I.LASER)
	check(not h.handle_item(1, 0, [3])["ok"], "laser needs an enemy symbol")
	h.handle_place(1, 0)
	h.handle_place(2, 6)
	var r := h.handle_item(1, 0, [6])
	check(r["ok"], "laser at enemy")
	check(has_event(r["events"], "destroyed"), "destroyed")
	check(not h.handle_item(1, 0, [6])["ok"], "item consumed")


# ------------------------------------------------------------------ privacy
func _assert_clean(r: Dictionary, label: String) -> void:
	eq(NetProtocol.forbidden_path(r), "", "%s: privacy guard" % label)
	var snap: Dictionary = r.get("snapshot", {})
	for k in snap:
		check(not str(k).contains("hidden"), "%s: snapshot key %s" % [label, k])


func test_snapshot_never_depends_on_hidden_map() -> void:
	var h := _host(GameConfig.battle(6, 4), 21)
	check(not h.ctrl.state.hidden.is_empty(), "items exist")
	var before := h.snapshot()
	h.ctrl.state.hidden.clear()
	eq(h.snapshot(), before, "removing every hidden item changes nothing a client sees")
	h.ctrl.state.hidden[0] = I.BOMB
	h.ctrl.state.hidden[35] = I.DEMON
	eq(h.snapshot(), before, "adding hidden items changes nothing a client sees")
	check(not before["config"].has("seed_value"), "no seed")


func test_full_matches_never_leak() -> void:
	# Whole seeded AI-vs-AI Battle and Advanced matches through MatchHost: every batch passes the guard,
	# and unrevealed cells never show up in any event.
	for k in 12:
		var cfg := GameConfig.battle(5 + k % 3, 4) if k % 2 == 0 else GameConfig.advanced(5 + k % 3, 4)
		var h := _host(cfg, 100 + k)
		var ai := AIPlayer.new(1)
		var guard := 0
		while not h.is_over() and guard < 400:
			guard += 1
			var hidden_now: Dictionary = h.ctrl.state.hidden.duplicate()
			var act := ai.choose_action(h.ctrl.public_view())
			var seat := h.current_seat()
			if act["item"] >= 0:
				var ri := h.handle_item(seat, act["item"], act["targets"])
				if ri["ok"]:
					_assert_clean(ri, "item")
					if h.is_over():
						break
			var r := h.handle_place(seat, int(act["cell"]))
			if not r["ok"]:
				r = h.handle_place(seat, int(h.ctrl.legal_cells()[0]))
			check(r["ok"], "placement accepted")
			_assert_clean(r, "place")
			for e in r["events"]:
				if e["type"] == "revealed":
					check(hidden_now.has(e["cell"]), "only the stepped-on cell is revealed")
					eq(e["cell"], r["events"][0]["cell"], "revealed cell is the placed cell")
		check(h.is_over(), "match %d terminates" % k)


func test_mirror_tracks_host() -> void:
	var h := _host(GameConfig.battle(6, 4), 77)
	var m := MatchMirror.from_snapshot(h.snapshot())
	check(m.ctrl.state.hidden.is_empty(), "mirror has no hidden map")
	var ai := AIPlayer.new(2)
	var guard := 0
	while not h.is_over() and guard < 400:
		guard += 1
		var act := ai.choose_action(m.ctrl.public_view())   # clients decide from the mirror
		var seat := h.current_seat()
		if act["item"] >= 0:
			var ri := h.handle_item(seat, act["item"], act["targets"])
			if ri["ok"]:
				check(m.is_next(ri["seq"]), "item seq in order")
				m.apply(ri["snapshot"])
				if h.is_over():
					break
		var r := h.handle_place(seat, int(act["cell"]))
		if not r["ok"]:
			r = h.handle_place(seat, int(h.ctrl.legal_cells()[0]))
		check(m.is_next(r["seq"]), "seq in order")
		check(m.apply(r["snapshot"]), "snapshot applies")
		eq(m.ctrl.public_view(), h.ctrl.public_view(), "mirror equals host view")
		eq(m.ctrl.legal_cells(), h.ctrl.legal_cells(), "same legal cells")
	check(h.is_over(), "terminates")
	eq(m.ctrl.state.status, h.ctrl.state.status, "same result")
	check(not m.is_next(m.seq + 2), "gap detected")


func test_mirror_rejects_malformed() -> void:
	check(MatchMirror.build_state({}) == null, "empty")
	var h := _host(GameConfig.classic())
	var s := h.snapshot()
	s["owner"] = [0, 0]
	check(MatchMirror.build_state(s) == null, "wrong board length")
	var s2 := h.snapshot()
	s2["size"] = 40
	check(MatchMirror.build_state(s2) == null, "size mismatch")
	var m := MatchMirror.from_snapshot(h.snapshot())
	check(not m.apply({"junk": 1}), "apply refuses junk")
	check(m.ctrl != null, "keeps the old state")


# ------------------------------------------------------------------ tournament
func _people(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"mid": 10 + i, "name": "P%d" % i, "avatar": i % 8})
	return out


func _play_out(t: Tournament, pick_x: bool = true) -> int:
	var guard := 0
	while not t.is_over() and guard < 50:
		guard += 1
		var cur := t.current()
		if cur.is_empty():
			break
		check(cur["x"] != cur["o"], "nobody plays themself")
		t.report(1 if pick_x else 2)
	return guard


func test_tournament_sizes() -> void:
	for n in range(3, 9):
		var t := Tournament.create(_people(n), 5 + n)
		eq(t.entrants.size(), n, "entrants %d" % n)
		var matches := _play_out(t)
		check(t.is_over(), "finishes with %d" % n)
		eq(matches, n - 1, "%d entrants play %d matches" % [n, n - 1])
		check(t.champion() >= 0 and t.champion() < n, "real champion")
		eq(t.round_name(t.rounds.size() - 1), "FINAL", "last round is the final")


func test_tournament_byes_and_advancement() -> void:
	var t := Tournament.create(_people(5), 3)
	eq(t.rounds.size(), 3, "8-slot bracket has 3 rounds")
	var byes := 0
	for m in t.rounds[0]:
		if m["note"] == "BYE":
			byes += 1
			check(m["winner"] == m["a"], "bye winner is the seeded player")
	eq(byes, 3, "5 entrants -> 3 byes")
	var cur := t.current()
	eq(cur["round"], 0, "first real match is in round 1")
	var x: int = cur["x"]
	var res := t.report(1)
	check(res["decided"], "decided")
	eq(res["winner"], x, "X won")
	var found := false
	for m in t.rounds[1]:
		if m["a"] == x or m["b"] == x:
			found = true
	check(found, "winner advanced to round 2")


func test_tournament_draws_and_walkovers() -> void:
	var t := Tournament.create(_people(4), 9)
	var cur := t.current()
	var r1 := t.report(0)
	check(not r1["decided"], "draw is replayed")
	var again := t.current()
	eq(again["x"], cur["o"], "sides swap after a draw")
	t.report(0)
	var r3 := t.report(0)
	check(r3["decided"], "third draw decided")
	eq(r3["note"], "COIN TOSS", "coin toss announced")
	# withdraw someone in the next pending match
	var nxt := t.current()
	t.withdraw_mid(int(t.entrants[nxt["x"]]["mid"]))
	var after := t.current()
	check(after.is_empty() or after["round"] > nxt["round"] or after["index"] != nxt["index"], "walkover skipped the match")
	var m: Dictionary = t.rounds[nxt["round"]][nxt["index"]]
	eq(m["note"], "WALKOVER", "walkover noted")
	eq(m["winner"], nxt["o"], "the opponent advances")
	_play_out(t)
	check(t.is_over(), "still finishes")


func test_tournament_public_round_trip() -> void:
	var t := Tournament.create(_people(6), 4)
	t.report(2)
	var pub := t.to_public()
	eq(NetProtocol.forbidden_path(pub), "", "no rng in public bracket")
	var back := Tournament.from_public(pub)
	eq(back.rounds, t.rounds, "rounds")
	eq(back.current(), t.current(), "same current match")


## Someone leaves DURING a bracket match: that match is forfeited, and no other match is decided.
func test_tournament_withdraw_mid_match() -> void:
	for n in [3, 4, 5, 8]:
		var t := Tournament.create(_people(n), 11 + n)
		var cur := t.begin()
		var before: Array = t.to_public()["rounds"].duplicate(true)
		var leaver: int = cur["o"]
		t.withdraw_mid(int(t.entrants[leaver]["mid"]))   # the host withdraws first, then forfeits
		var res := t.report(1)
		check(res["decided"], "%d: the running match is decided" % n)
		eq(res["winner"], cur["x"], "%d: the one who stayed wins it" % n)
		var m: Dictionary = t.rounds[cur["round"]][cur["index"]]
		eq(m["winner"], cur["x"], "%d: recorded on the right match" % n)
		var decided := 0
		for r in t.rounds.size():
			for i in t.rounds[r].size():
				if int(t.rounds[r][i]["winner"]) != int(before[r][i]["winner"]):
					decided += 1
		eq(decided, 1, "%d: exactly one match changed" % n)
		check(not t.is_over() or n == 2, "%d: nobody was crowned by it" % n)
		_play_out(t)
		check(t.is_over(), "%d: still finishes" % n)
		check(t.champion() != leaver, "%d: the leaver is not champion" % n)


func test_tournament_both_finalists_leave() -> void:
	var t := Tournament.create(_people(4), 21)
	t.report(1)
	t.report(1)
	var fin := t.current()
	eq(fin["round"], 1, "the final is next")
	t.withdraw_mid(int(t.entrants[fin["x"]]["mid"]))
	t.withdraw_mid(int(t.entrants[fin["o"]]["mid"]))
	check(t.current().is_empty(), "nothing left to play")
	eq(t.champion(), -1, "no champion when both finalists left")
	check(not t.is_over(), "not reported as won")
	eq(t.rounds[1][0]["note"], "BOTH LEFT", "noted")
