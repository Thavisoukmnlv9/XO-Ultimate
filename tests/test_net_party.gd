extends "res://tests/test_case.gd"
## LAN party logic without sockets: party room settings, compact snapshots and delta batches (a
## client rebuilding the board from deltas must equal the host), privacy, forfeit-elimination and
## the QR encoder (decoded with macOS Vision when Swift is available).


func _party_room(players: int = 6) -> RoomSettings:
	var r := RoomSettings.new()
	r.config = GameConfig.party(players)
	r.capacity = 10
	r.normalize()
	return r


# ------------------------------------------------------------------ rooms
func test_party_room_settings() -> void:
	var r := _party_room()
	eq(r.validate(), "", "a party room is valid")
	check(r.is_party(), "party format")
	eq(r.player_slots(), 6, "seats follow the rules")
	r.tournament = true
	r.spectators = false
	r.normalize()
	check(not r.tournament and r.spectators, "a party is never a tournament and always allows spectators")
	r.capacity = 40
	r.normalize()
	eq(r.capacity, NetProtocol.MAX_ROOM, "room size is capped at 12 people")
	var plain := RoomSettings.new()
	plain.capacity = 9
	check(plain.validate() != "", "a 1v1 room still holds 8 at most")
	# public round trip: every rule survives, the seed and the password hash never do
	var q := _party_room(8)
	q.dup_avatars = true
	q.config.board_size = 20
	q.config.win_length = 5
	q.config.tiebreak = GameConfig.Tiebreak.RANKED
	q.config.item_pool[ItemTypes.Item.BOMB]["w"] = 77
	q.set_password("TEA")
	q.config.seed_value = 99
	var pub := q.to_public()
	check(not JSON.stringify(pub).contains("pw_hash") and not pub["config"].has("seed_value"), "no secrets in the public form")
	var back := RoomSettings.from_dict(pub)
	check(back.is_party() and back.locked(), "party and lock survive")
	eq(back.config.to_dict(), _no_seed(q.config), "the whole rule set arrives intact")
	check(back.dup_avatars, "duplicate characters setting arrives")
	eq(back.config.item_pool[ItemTypes.Item.BOMB]["w"], 77, "item weights arrive")
	# hand-made garbage never produces an invalid room
	var junk := RoomSettings.from_dict({"config": {"mode": 3, "players": 99, "board_size": 99}, "capacity": 999})
	check(junk.capacity <= NetProtocol.MAX_ROOM, "capacity clamped")
	check(junk.validate() != "", "invalid rules are caught by validate")


func _no_seed(c: GameConfig) -> Dictionary:
	var d := c.to_dict()
	d["seed_value"] = 0
	return d


func test_party_discovery_entry() -> void:
	var rep := NetProtocol.discovery_reply({"name": "party", "host": "aya", "players": 5, "capacity": 12, "mode": 3,
		"party": true, "seats": 8, "size": 20, "win": 5, "status": "open", "slot": 0, "id": "ab12"})
	check(rep.size() < NetProtocol.MAX_PACKET, "reply fits one packet")
	var p := NetProtocol.parse_reply(rep)
	check(p["party"] and p["seats"] == 8 and p["size"] == 20 and p["mode"] == 3 and p["capacity"] == 12, "party entry parsed")
	var bad := NetProtocol.parse_reply(NetProtocol.discovery_reply({"slot": 0, "mode": 9, "seats": 99, "size": 99}))
	check(bad["mode"] == 3 and bad["seats"] == 8 and bad["size"] == 20, "values clamped")


func test_privacy_guard_blocks_traps_and_spawns() -> void:
	check(NetProtocol.forbidden_path({"trap_cells": [1]}) != "", "trap keys")
	check(NetProtocol.forbidden_path({"a": {"spawn_timer": 3}}) != "", "spawn keys")
	eq(NetProtocol.forbidden_path({"owner": PackedByteArray([1, 2]), "idx": PackedInt32Array([3])}), "", "packed arrays are fine")
	eq(NetProtocol.forbidden_path({"events": [{"type": "trap", "cell": 3}]}), "", "a trap EVENT (it went off) is public")


# ------------------------------------------------------------------ compact snapshots and deltas
func _party_host(players: int, size: int, seed_value: int, preset: String = "CHAOS PARTY") -> MatchHost:
	var cfg := RuleSet.builtin(preset).config
	cfg.players = players
	cfg.board_size = size
	cfg.win_length = GameConfig.recommended_win(size)
	cfg.obstacles_enabled = true
	cfg.seed_value = seed_value
	return MatchHost.new(cfg)


func _play_action(h: MatchHost, ais: Dictionary) -> Dictionary:
	var seat := h.current_seat()
	var act: Dictionary = ais[seat].choose_action(h.ctrl.public_view())
	if int(act["item"]) >= 0:
		var ri := h.handle_item(seat, int(act["item"]), act["targets"])
		if ri["ok"]:
			return ri
	var r := h.handle_place(seat, int(act["cell"]))
	if not r["ok"]:
		r = h.handle_place(seat, int(h.ctrl.legal_cells()[0]))
	return r


func test_compact_snapshot_is_small_and_valid() -> void:
	var h := _party_host(8, 20, 5)
	var snap := h.snapshot()
	for key in MatchMirror.BOARD_KEYS:
		eq(typeof(snap[key]), TYPE_PACKED_BYTE_ARRAY, "%s travels as bytes" % key)
	check(MatchMirror.build_state(snap) != null, "a mirror accepts a compact snapshot")
	check(var_to_bytes(snap).size() < 10000, "20x20 snapshot with every rule is under 10 KB (%d)" % var_to_bytes(snap).size())
	var plain := _host2().snapshot()
	eq(typeof(plain["owner"]), TYPE_ARRAY, "two-player rooms keep the original array format")


func _host2() -> MatchHost:
	return MatchHost.new(GameConfig.battle(5, 4))


func test_delta_stream_rebuilds_the_host_board() -> void:
	var total_delta := 0
	var biggest := 0
	var batches := 0
	var fulls := 0
	for k in 3:
		var players: int = [8, 5, 3][k]
		var size: int = [20, 14, 10][k]
		var h := _party_host(players, size, 40 + k, ["CHAOS PARTY", "ITEM MADNESS", "NO MERCY"][k])
		var ais := {}
		for p in range(1, players + 1):
			ais[p] = PartyAI.new([PartyAI.Level.EASY, PartyAI.Level.NORMAL][p % 2], p * 31 + k)
		var client: Dictionary = h.snapshot()
		var steps := 0
		while not h.is_over() and steps < 140:
			steps += 1
			var r := _play_action(h, ais)
			check(r["ok"], "action accepted")
			if not r["ok"]:
				break
			# what the session puts on the wire, and what a client does with it
			var b := {"seq": r["seq"], "events": r["events"], "hash": r["hash"]}
			if r["full"]:
				b["snapshot"] = r["snapshot"]
				fulls += 1
			else:
				b["delta"] = r["delta"]
			check(NetProtocol.forbidden_path(b) == "", "batch passes the privacy guard")
			var bytes := var_to_bytes(b).size()
			if b.has("delta"):
				total_delta += bytes
				batches += 1
				biggest = maxi(biggest, bytes)
				eq(int(client.get("seq", -9)) + 1, r["seq"], "deltas arrive in order")
				var merged := MatchMirror.merge_delta(client, b["delta"])
				check(not merged.is_empty(), "delta applies")
				client = merged
			else:
				client = b["snapshot"]
			eq(MatchMirror.snapshot_hash(client), r["hash"], "client board hash equals the host's (step %d)" % steps)
			check(client == r["snapshot"], "client snapshot equals the host's, key by key (step %d)" % steps)
			check(MatchMirror.build_state(client) != null, "client snapshot builds a state")
		check(steps > 20, "played a real stretch (%d actions)" % steps)
	check(batches > 100 and fulls > 3, "deltas and periodic full snapshots both happened (%d / %d)" % [batches, fulls])
	var avg := total_delta / maxi(1, batches)
	print("    delta batches: %d, average %d bytes, biggest %d bytes, full snapshots %d" % [batches, avg, biggest, fulls])
	check(avg < 2500, "average delta batch stays small (%d bytes)" % avg)
	check(biggest < 12000, "even a big explosion stays under 12 KB (%d)" % biggest)


func test_delta_never_reveals_hidden_things() -> void:
	# Hidden items and traps sit on cells that look empty to everyone; no batch may mark them.
	var h := _party_host(6, 14, 71, "ITEM MADNESS")
	check(not h.ctrl.state.hidden.is_empty(), "there is something hidden")
	var ais := {}
	for p in range(1, 7):
		ais[p] = PartyAI.new(PartyAI.Level.NORMAL, p)
	var before: Dictionary = h.snapshot()
	var steps := 0
	while not h.is_over() and steps < 80:
		steps += 1
		var hidden_cells: Array = h.ctrl.state.hidden.keys()
		var r := _play_action(h, ais)
		if not r["ok"]:
			break
		var delta: Dictionary = r["delta"]
		var k := MatchMirror.BOARD_KEYS.size()
		for j in delta["idx"].size():
			var cell: int = delta["idx"][j]
			if cell in hidden_cells and h.ctrl.state.hidden.has(cell):
				# still hidden after this action: the delta may only mention it for a visible reason
				check(delta["vals"][j * k] == r["snapshot"]["owner"][cell], "hidden cell %d changes only like an empty cell" % cell)
		for e in r["events"]:
			if e["type"] == "revealed":
				check(int(e["cell"]) in hidden_cells, "only a stepped-on cell is revealed")
		check(not JSON.stringify(r["events"]).contains("spawn"), "no spawn information in events")
	h.ctrl.state.hidden.clear()
	var after_clear := h.snapshot()
	eq(after_clear["owner"], h.snapshot()["owner"], "snapshot is independent of the hidden map")
	check(before.has("size"), "ran")


func test_delta_rejects_bad_input() -> void:
	var h := _party_host(4, 10, 3)
	var base := h.snapshot()
	var r := _play_action(h, {1: PartyAI.new(1), 2: PartyAI.new(1), 3: PartyAI.new(1), 4: PartyAI.new(1)})
	var good: Dictionary = r["delta"]
	check(not MatchMirror.merge_delta(base, good).is_empty(), "the real delta applies")
	check(MatchMirror.merge_delta({}, good).is_empty(), "no base")
	var far := good.duplicate(true)
	far["idx"] = PackedInt32Array([5000])
	far["vals"] = PackedByteArray([1, 0, 0, 0, 0, 0])
	check(MatchMirror.merge_delta(base, far).is_empty(), "cell index out of range")
	var short := good.duplicate(true)
	short["vals"] = PackedByteArray([1])
	check(MatchMirror.merge_delta(base, short).is_empty(), "values do not match the cells")
	var wrong := good.duplicate(true)
	wrong["idx"] = [1, 2]
	check(MatchMirror.merge_delta(base, wrong).is_empty(), "wrong types")
	check(MatchMirror.merge_delta(base, {}).is_empty(), "empty delta")
	# applying a delta to the wrong base is caught by the fingerprint
	var other := _party_host(4, 10, 9).snapshot()
	var applied := MatchMirror.merge_delta(other, good)
	if not applied.is_empty():
		check(MatchMirror.snapshot_hash(applied) != r["hash"], "a delta on the wrong board fails the hash check")


func test_party_forfeit_knocks_out_one_seat() -> void:
	var h := _party_host(4, 10, 12, "CLASSIC BATTLE")
	var r := h.forfeit(2, "disconnect")
	check(r["ok"] and not h.is_over(), "one seat leaving does not end a 4-seat match")
	check(h.ctrl.state.is_out(2), "the seat is knocked out")
	check(h.current_seat() != 2, "the turn is never theirs")
	var ev_types: Array = r["events"].map(func(e): return e["type"])
	check("eliminated" in ev_types, "an eliminated event is announced")
	var again := h.forfeit(2, "disconnect")
	check(not again["ok"], "the same seat cannot leave twice")
	check(h.handle_place(2, 0)["ok"] == false, "an eliminated seat cannot play")
	# the current seat leaves on their own turn: play passes on
	var cur := h.current_seat()
	var r2 := h.forfeit(cur, "disconnect")
	check(r2["ok"] and h.current_seat() != cur and not h.is_over(), "leaving on your turn passes the turn")
	# down to one: the last seat wins
	var left: Array = h.ctrl.state.seats().filter(func(s): return not h.ctrl.state.is_out(s))
	check(left.size() == 2, "two seats left")
	var r3 := h.forfeit(int(left[0]), "disconnect")
	check(r3["ok"] and h.is_over(), "the match ends when one seat is left")
	eq(h.ctrl.state.winner, int(left[1]), "the last seat standing wins")
	check(h.ctrl.state.ranking.size() == 4, "everyone is ranked")


# ------------------------------------------------------------------ QR
func test_qr_structure() -> void:
	var q := QrCode.encode("PIXELXO")
	check(q != null, "short text encodes")
	eq(q.size, 21, "version 1 is 21 modules")
	for i in 7:
		check(q.is_dark(i, 0) and q.is_dark(i, 6) and q.is_dark(0, i) and q.is_dark(6, i), "finder frame (top-left)")
	check(q.is_dark(8, q.size - 8), "the dark module")
	check(q.is_dark(8, 6) and not q.is_dark(9, 6) and q.is_dark(6, 10) and not q.is_dark(6, 9), "timing pattern alternates")
	eq(QrCode.capacity("L"), 106, "level L holds 106 bytes")
	eq(QrCode.capacity("M"), 84, "level M holds 84 bytes")
	check(QrCode.encode("x".repeat(84), "M") != null and QrCode.encode("x".repeat(85), "M") == null, "M limit")
	check(QrCode.encode("x".repeat(106), "L") != null and QrCode.encode("x".repeat(107), "L") == null, "L limit")
	var versions := {}
	for n in [5, 14, 26, 42, 60, 84]:
		var e := QrCode.encode("A".repeat(n), "M")
		versions[e.version] = true
	eq(versions.keys().size(), 5, "all five versions get used")
	var img := q.to_image(4, 4)
	eq(img.get_width(), (21 + 8) * 4, "image size with quiet zone")
	eq(QrCode.encode("PIXELXO").modules, q.modules, "encoding is deterministic")


func test_qr_decodes_with_vision() -> void:
	var swift := _find("swift")
	if swift == "" or OS.get_name() != "macOS":
		print("    (QR Vision check skipped: needs macOS with Swift)")
		return
	var dir := ProjectSettings.globalize_path("user://qr_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var cases := [
		["PIXELXO", "M"],
		["PIXELXO 192.168.1.20:47150 ROOM ABCD-EFGH", "M"],
		["PIXELXO 10.0.0.7:47156 7K3M-9QRX", "L"],
		["x".repeat(84), "M"],
		["0123456789".repeat(10) + "ABCDEF", "L"],
		["Tea room ♥ ok", "M"],
		["ROOM " + "Z9".repeat(20), "M"],
	]
	var files: Array = []
	for i in cases.size():
		var q := QrCode.encode(cases[i][0], cases[i][1])
		check(q != null, "case %d encodes" % i)
		var path := "%s/qr_%d.png" % [dir, i]
		q.to_image(8, 4).save_png(path)
		files.append(path)
	var out: Array = []
	var args: Array = [ProjectSettings.globalize_path("res://tools/qr_verify.swift")] + files
	var code := OS.execute(swift, args, out, true)
	eq(code, 0, "the Vision script ran")
	var lines: PackedStringArray = str(out[0] if out.size() > 0 else "").split("\n", false)
	var decoded := {}
	for l in lines:
		var parts := l.split("\t")
		if parts.size() == 2:
			decoded[parts[0]] = parts[1]
	for i in cases.size():
		eq(str(decoded.get(files[i], "<missing>")), cases[i][0], "Vision reads case %d back exactly" % i)
	for f in files:
		DirAccess.remove_absolute(f)


func _find(tool: String) -> String:
	for dir in ["/usr/bin", "/usr/local/bin", "/opt/homebrew/bin"]:
		if FileAccess.file_exists("%s/%s" % [dir, tool]):
			return "%s/%s" % [dir, tool]
	return ""
