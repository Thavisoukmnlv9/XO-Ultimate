class_name NetSession
extends Node
## One LAN room, as seen from this machine: either the HOST (authoritative) or a CLIENT.
##
## Transport: ENetMultiplayerPeer under a private SceneMultiplayer rooted at this node's parent, so
## several sessions can live in one process (tests) and RPC paths are always "<parent>/Session".
##
## Handshake (SceneMultiplayer authentication, before a peer may send any RPC):
##   host -> {t: challenge, nonce, locked}
##   client -> {t: hello, game, v, name, avatar, token, proof, spectate}
##   host -> {t: ok} | {t: no, reason}      proof = sha256(nonce + password hash), never the password
##
## After that every match action is an INTENT sent to the host (`_h_place`, `_h_item`); the host maps
## the sender's peer id to a seat, validates with MatchHost and broadcasts `{seq, events, snapshot}`.
## Nothing here touches the UI: screens listen to the signals below.
##
## PARTY rooms (config.mode == PARTY) add: seats 1..8 filled by people or by CPUs that run on the
## host, character (avatar) choice with uniqueness, a synced 3-2-1 countdown before the match, and
## batches that carry only the changed cells (`{seq, events, delta, hash}`) with a full snapshot at
## the start, on resync and every 20 batches. Clients rebuild the full snapshot (`_c_batch`), so the
## screens always see the same `{seq, events, snapshot}` shape.

signal changed                         # roster, room, phase, bracket or result changed
signal notice(text: String)            # short message for a toast ("AYA JOINED")
signal join_result(ok: bool, reason: String)
signal match_started                   # a match began (or we rejoined one): build the game screen
signal batch(b: Dictionary)            # {"seq", "events", "snapshot", "resync"?}
signal rejected(error: String)         # one of OUR intents was refused
signal match_paused(info: Dictionary)  # {"name", "seconds"} while a player reconnects, {} when resumed
signal link_lost                       # client: lost the host, trying to reconnect
signal link_restored                   # client: back in the room
signal ended(reason: String)           # client: the session is over (kicked, host gone, gave up)
signal pings_updated                   # members' "ping" fields changed (every 2 s; no rebuild needed)

enum Role { NONE, HOST, CLIENT }

const PHASE_LOBBY := "lobby"
const PHASE_MATCH := "match"
const PHASE_RESULT := "result"
const PHASE_BRACKET := "bracket"

# Tunables (tests shorten them).
var grace_seconds: float = 60.0        # how long a dropped player keeps their seat
var reconnect_seconds: float = 20.0    # how long a client keeps trying to reach a lost host
var attempt_seconds: float = 3.0       # one connection attempt
var auth_seconds: float = 5.0          # peers that do not finish the handshake are dropped
var latency_ms: int = 0                # simulated one-way delay on everything WE send (testing)
var enet_timeout_ms: Vector2i = Vector2i(3000, 8000)
var countdown_seconds: int = 3         # party: length of the synced countdown
var cpu_delay: float = 0.8             # party: pause before a CPU seat plays

# ---- shared state (both roles)
var role: int = Role.NONE
var room: RoomSettings = RoomSettings.new()
var room_id: String = ""
var members: Array = []                # public member dicts, see _public_member()
var phase: String = PHASE_LOBBY
var my_mid: int = 0
var match_info: Dictionary = {}        # {"names", "mids", "avatars", "label", "snapshot"}
var bracket: Dictionary = {}           # Tournament.to_public() or {}
var last_result: Dictionary = {}
var pause_info: Dictionary = {}
var cpus: Dictionary = {}              # party: seat -> {"name", "avatar", "level"} (CPUs run on the host)
var countdown: int = 0                 # party: 3, 2, 1 while the match is about to start, else 0
var slot: int = -1
var host_ip: String = ""
var host_port: int = 0

# ---- host only
var _match: MatchHost = null
var _seat_of: Dictionary = {}          # mid -> 1 / 2 in the current match
var _tournament: Tournament = null
var _tokens: Dictionary = {}           # mid -> secret token
var _peer_of: Dictionary = {}          # mid -> peer id (0 = offline)
var _pending: Dictionary = {}          # peer -> {"nonce", "hello", "accepted"}
var _grace: Dictionary = {}            # mid -> seconds left
var _kicking: Dictionary = {}          # peer -> true (disconnect is expected)
var _leaving_mids: Dictionary = {}     # mid -> true (said goodbye)
var _next_mid: int = 1
var _ping_timer: float = 0.0
var _discovery: LanDiscovery = null
var _countdown_left: float = 0.0
var _cpu_ai: Dictionary = {}           # seat -> PartyAI
var _cpu_wait: float = 0.0
var _cpu_plan: Dictionary = {}         # the CPU's chosen {item, targets, cell, seat} still to play

# ---- client only
var _token: String = ""
var _name: String = "PLAYER"
var _avatar: int = 0
var _password: String = ""
var _spectate: bool = false
var _reject_reason: String = ""
var _end_reason: String = ""
var _leaving: bool = false
var _joined: bool = false
var _reconnecting: bool = false
var _reconnect_left: float = 0.0
var _attempt_left: float = 0.0
var _retry_wait: float = 0.0

var _epoch: int = 0
var _resync_pending: bool = false      # asked the host for a snapshot and still waiting for it
var _outq: Array = []                  # latency simulation: [{"due", "peer", "method", "args"}]
var _mp: SceneMultiplayer


func _enter_tree() -> void:
	_mp = SceneMultiplayer.new()
	get_tree().set_multiplayer(_mp, get_parent().get_path())
	_mp.server_relay = false
	_mp.peer_connected.connect(_on_peer_connected)
	_mp.peer_disconnected.connect(_on_peer_disconnected)
	_mp.peer_authenticating.connect(_on_peer_authenticating)
	_mp.peer_authentication_failed.connect(_on_auth_failed)
	_mp.connected_to_server.connect(_on_connected_to_server)
	_mp.connection_failed.connect(_on_connection_failed)
	_mp.server_disconnected.connect(_on_server_disconnected)


func _exit_tree() -> void:
	_shutdown()


# ================================================================== public API (both roles)
func is_host() -> bool:
	return role == Role.HOST


func is_active() -> bool:
	return role != Role.NONE


func member(mid: int) -> Dictionary:
	for m in members:
		if int(m["mid"]) == mid:
			return m
	return {}


func me() -> Dictionary:
	return member(my_mid)


## Our seat (1-2, or 1-8 in a party) if we play in the current match, 0 if we watch.
func my_seat() -> int:
	var mids: Dictionary = match_info.get("mids", {})
	for s in range(1, NetProtocol.MAX_CAPACITY + 1):
		if int(mids.get(s, -1)) == my_mid:
			return s
	return 0


func room_code() -> String:
	if role == Role.HOST:
		return RoomCode.encode(LanDiscovery.best_local_ip(), slot)
	return RoomCode.encode(host_ip, NetProtocol.GAME_PORTS.find(host_port))


func address() -> String:
	if role == Role.HOST:
		return "%s:%d" % [LanDiscovery.best_local_ip(), NetProtocol.GAME_PORTS[slot]]
	return "%s:%d" % [host_ip, host_port]


func ping_ms() -> int:
	if role != Role.CLIENT or not _mp.has_multiplayer_peer():
		return 0
	var p := _enet()
	if p == null or p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return -1
	var sp := p.get_peer(1)
	return int(sp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if sp != null else -1


func set_ready(on: bool) -> void:
	_intent("_h_ready", [on])


func request_place(cell: int) -> void:
	_intent("_h_place", [cell])


func request_item(slot_: int, targets: Array) -> void:
	_intent("_h_item", [slot_, targets])


func request_resync() -> void:
	_intent("_h_resync", [])


## Party lobby: pick our character. The host refuses one that another seat already has (unless the
## room allows duplicates); the answer arrives as `rejected` or as a roster update.
func request_avatar(avatar: int) -> void:
	_intent("_h_avatar", [avatar])


## Party lobby: sit in an open seat (1..N), or 0 to watch.
func request_seat(seat: int) -> void:
	_intent("_h_seat", [seat])


## Leave the room (clients) or close it (host). Safe to call at any time.
func leave() -> void:
	if role == Role.HOST:
		for m in members:
			if int(m["mid"]) != my_mid and int(_peer_of.get(int(m["mid"]), 0)) > 0:
				_send(int(_peer_of[int(m["mid"])]), "_c_closed", ["THE HOST CLOSED THE ROOM"])
		_flush_then_shutdown()
	elif role == Role.CLIENT:
		_leaving = true
		if _joined and not _reconnecting:
			_send(1, "_h_leave", [])
			_flush_then_shutdown()
		else:
			_shutdown()


# ================================================================== HOST: setup and room control
## Open a room. Returns "" or a reason.
func host(settings: RoomSettings, name_: String, avatar: int) -> String:
	_shutdown()
	settings.normalize()
	var err := settings.validate()
	if err != "":
		return err
	room = settings
	room_id = NetProtocol.random_hex(6)
	for s in NetProtocol.GAME_PORTS.size():
		var probe := PacketPeerUDP.new()   # skip ports in use without ENet logging an error
		var free := probe.bind(int(NetProtocol.GAME_PORTS[s])) == OK
		probe.close()
		if not free:
			continue
		var peer := ENetMultiplayerPeer.new()
		if peer.create_server(int(NetProtocol.GAME_PORTS[s]), NetProtocol.MAX_ROOM + 2) != OK:
			continue
		var disc := LanDiscovery.new()
		disc.name = "Discovery"
		add_child(disc)
		if not disc.start_host(s, _discovery_info):
			disc.queue_free()
			peer.close()
			continue
		_discovery = disc
		slot = s
		_mp.auth_callback = _on_auth
		_mp.auth_timeout = auth_seconds
		_mp.multiplayer_peer = peer
		role = Role.HOST
		break
	if role != Role.HOST:
		return "No free network port (is another room open?)"
	phase = PHASE_LOBBY
	my_mid = _next_mid
	_next_mid += 1
	_tokens[my_mid] = ""
	_peer_of[my_mid] = 1
	var host_seat := NetProtocol.SEAT_ENTRANT if room.tournament else NetProtocol.SEAT_X
	members = [_new_member(my_mid, NetProtocol.clean_name(name_), avatar, host_seat, true)]
	set_process(true)
	changed.emit()
	return ""


func can_start() -> bool:
	if role != Role.HOST or phase != PHASE_LOBBY:
		return false
	if room.is_party():
		return countdown == 0 and _party_ready()
	if room.tournament:
		var n := 0
		for m in members:
			if int(m["seat"]) == NetProtocol.SEAT_ENTRANT:
				if not m["online"] or not (m["ready"] or m["host"]):
					return false
				n += 1
		return Tournament.valid_size(n)
	for s in [1, 2]:
		var m := _member_in_seat(s)
		if m.is_empty() or not m["online"] or not (m["ready"] or m["host"]):
			return false
	return true


## Human-readable reason the host cannot start yet ("" when it can).
func start_blocker() -> String:
	if can_start():
		return ""
	if room.is_party():
		if countdown > 0:
			return "STARTING..."
		for seat in party_seats():
			if seat["kind"] == "open":
				return "FILL EVERY SEAT"
		return "WAITING FOR READY"
	if room.tournament:
		var n := 0
		for m in members:
			if int(m["seat"]) == NetProtocol.SEAT_ENTRANT:
				n += 1
		if n < NetProtocol.MIN_TOURNAMENT:
			return "NEED 3+ PLAYERS"
		return "WAITING FOR READY"
	if _member_in_seat(1).is_empty() or _member_in_seat(2).is_empty():
		return "WAITING FOR A PLAYER"
	return "WAITING FOR READY"


func start() -> bool:
	if not can_start():
		return false
	if room.is_party():
		# Everyone sees 3-2-1 first; leaving, un-readying or a roster change cancels it.
		_countdown_left = float(countdown_seconds)
		if countdown_seconds <= 0:
			_begin_party("")
			return true
		countdown = countdown_seconds
		_broadcast("_c_countdown", [countdown])
		return true
	if room.tournament:
		var people: Array = []
		for m in members:
			if int(m["seat"]) == NetProtocol.SEAT_ENTRANT:
				people.append({"mid": m["mid"], "name": m["name"], "avatar": m["avatar"]})
		_tournament = Tournament.create(people)
		bracket = _tournament.to_public()
		return next_match()
	_begin_match(int(_member_in_seat(1)["mid"]), int(_member_in_seat(2)["mid"]), "")
	return true


## Tournament: play the next bracket match (or show the bracket if it is over).
func next_match() -> bool:
	if role != Role.HOST or _tournament == null or phase == PHASE_MATCH:
		return false   # (a second press while the first match is starting does nothing)
	# Entrants who are gone get walkovers.
	for e in _tournament.entrants:
		var m := member(int(e["mid"]))
		if m.is_empty():
			_tournament.withdraw_mid(int(e["mid"]))
	var cur := _tournament.begin()
	bracket = _tournament.to_public()
	if cur.is_empty():
		phase = PHASE_BRACKET
		_push_state()
		return false
	var x: Dictionary = _tournament.entrants[cur["x"]]
	var o: Dictionary = _tournament.entrants[cur["o"]]
	_begin_match(int(x["mid"]), int(o["mid"]), _tournament.round_name(int(cur["round"])))
	return true


func play_again() -> bool:
	if role != Role.HOST or phase != PHASE_RESULT or _tournament != null:
		return false
	if room.is_party():
		for seat in party_seats():
			if seat["kind"] == "open" or (seat["kind"] == "human" and not member(int(seat["mid"])).get("online", false)):
				to_lobby()
				return false
		_begin_party("")
		return true
	var mids: Dictionary = match_info.get("mids", {})
	var x := member(int(mids.get(1, 0)))
	var o := member(int(mids.get(2, 0)))
	if x.is_empty() or o.is_empty() or not x["online"] or not o["online"]:
		to_lobby()
		return false
	_begin_match(int(x["mid"]), int(o["mid"]), "")
	return true


func show_bracket() -> void:
	if role == Role.HOST and _tournament != null:
		phase = PHASE_BRACKET
		bracket = _tournament.to_public()
		_push_state()


func to_lobby() -> void:
	if role != Role.HOST:
		return
	_match = null
	_seat_of.clear()
	_tournament = null
	_cpu_ai.clear()
	_cpu_plan = {}
	bracket = {}
	match_info = {}
	pause_info = {}
	phase = PHASE_LOBBY
	for m in members:
		m["ready"] = false
	# drop seats of people who left during the match
	_push_state()


func kick(mid: int) -> void:
	if role != Role.HOST or mid == my_mid:
		return
	var m := member(mid)
	if m.is_empty():
		return
	var peer := int(_peer_of.get(mid, 0))
	if peer > 0:
		_kicking[peer] = true
		_send(peer, "_c_kicked", ["THE HOST REMOVED YOU"])
		get_tree().create_timer(0.3 + latency_ms / 1000.0).timeout.connect(func(): _disconnect_peer(peer))
	_depart(mid, "%s WAS REMOVED" % m["name"])


## Host: put a member in a seat. Standard rooms: 1 = X, 2 = O, 0 = watch (swaps if taken).
## Tournaments: 3 = plays, 0 = watches.
func set_seat(mid: int, seat: int) -> String:
	if role != Role.HOST or phase != PHASE_LOBBY:
		return "Only in the lobby."
	var m := member(mid)
	if m.is_empty():
		return "No such player."
	if room.is_party():
		return _party_set_seat(m, seat)
	if room.tournament:
		if seat != NetProtocol.SEAT_ENTRANT and seat != NetProtocol.SEAT_NONE:
			return "Bad seat."
		if seat == NetProtocol.SEAT_ENTRANT and _count_seat(NetProtocol.SEAT_ENTRANT) >= NetProtocol.MAX_CAPACITY:
			return "The bracket is full."
	else:
		if seat < 0 or seat > 2:
			return "Bad seat."
		if seat == 0 and not room.spectators:
			return "This room has no spectators."
		if seat != 0:
			var other := _member_in_seat(seat)
			if not other.is_empty() and other != m:
				other["seat"] = m["seat"]
				other["ready"] = false
	m["seat"] = seat
	m["ready"] = false
	_push_state()
	return ""


## Host: change the room between matches.
func update_settings(s: RoomSettings) -> String:
	if role != Role.HOST or phase != PHASE_LOBBY:
		return "Only in the lobby."
	s.normalize()
	var err := s.validate()
	if err != "":
		return err
	if countdown > 0:
		return "The match is about to start."
	if members.size() > s.capacity:
		return "More people are here than that room holds."
	if not s.spectators and not s.tournament and members.size() > 2:
		return "Spectators are in the room."
	var was_t := room.tournament
	var was_party := room.is_party()
	var was_players := room.config.players
	room = s
	if s.is_party():
		# Rules changed under everyone: seats may shrink and nobody stays ready for rules they have not seen.
		if not was_party or was_players != s.config.players or s.tournament != was_t:
			_reseat()
		for m in members:
			m["ready"] = false
		_dedupe_avatars()
	elif s.tournament != was_t or was_party:
		cpus.clear()
		_reseat()
	_push_state()
	return ""


# ================================================================== HOST: party rooms
## Who sits where (works on host and clients): [{"seat", "kind": "human"|"cpu"|"open", "mid", "name",
## "avatar", "level"}] for seats 1..players.
func party_seats() -> Array:
	var out: Array = []
	if not room.is_party():
		return out
	for s in range(1, room.config.players + 1):
		if cpus.has(s):
			var c: Dictionary = cpus[s]
			out.append({"seat": s, "kind": "cpu", "mid": 0, "name": c["name"], "avatar": int(c["avatar"]), "level": int(c["level"])})
			continue
		var m := _member_in_seat(s)
		if m.is_empty():
			out.append({"seat": s, "kind": "open", "mid": 0, "name": "", "avatar": 0, "level": 0})
		else:
			out.append({"seat": s, "kind": "human", "mid": int(m["mid"]), "name": m["name"], "avatar": int(m["avatar"]), "level": 0})
	return out


func _party_ready() -> bool:
	var humans := 0
	for seat in party_seats():
		match seat["kind"]:
			"open":
				return false
			"human":
				var m := member(int(seat["mid"]))
				if not m["online"] or not (m["ready"] or m["host"]):
					return false
				humans += 1
	return humans >= 1


## Host: a CPU in a seat (the first open one when `seat` is 0). Returns "" or a reason.
func add_cpu(seat: int = 0, level: int = 1) -> String:
	var err := _party_lobby_error()
	if err != "":
		return err
	if seat == 0:
		for s in party_seats():
			if s["kind"] == "open":
				seat = int(s["seat"])
				break
	if seat < 1 or seat > room.config.players:
		return "No free seat."
	if cpus.has(seat) or not _member_in_seat(seat).is_empty():
		return "That seat is taken."
	cpus[seat] = {"name": "CPU %d" % seat, "avatar": _pick_free_avatar((seat * 3) % NetProtocol.AVATARS, 0, seat),
		"level": clampi(level, 0, 2)}
	_push_state()
	return ""


func remove_cpu(seat: int) -> String:
	var err := _party_lobby_error()
	if err != "":
		return err
	if not cpus.has(seat):
		return "No CPU there."
	cpus.erase(seat)
	_push_state()
	return ""


func set_cpu_level(seat: int, level: int) -> String:
	var err := _party_lobby_error()
	if err != "":
		return err
	if not cpus.has(seat):
		return "No CPU there."
	cpus[seat]["level"] = clampi(level, 0, 2)
	_push_state()
	return ""


## Host: give a CPU the next character nobody has.
func cycle_cpu_avatar(seat: int) -> String:
	var err := _party_lobby_error()
	if err != "":
		return err
	if not cpus.has(seat):
		return "No CPU there."
	cpus[seat]["avatar"] = _pick_free_avatar((int(cpus[seat]["avatar"]) + 1) % NetProtocol.AVATARS, 0, seat)
	_push_state()
	return ""


func cancel_countdown() -> void:
	if role == Role.HOST:
		_cancel_countdown("COUNTDOWN CANCELLED")


func _party_lobby_error() -> String:
	if role != Role.HOST or phase != PHASE_LOBBY or not room.is_party():
		return "Only in a party lobby."
	if countdown > 0:
		return "The match is about to start."
	return ""


func _party_set_seat(m: Dictionary, seat: int) -> String:
	if countdown > 0:
		return "The match is about to start."
	if seat < 0 or seat > room.config.players:
		return "Bad seat."
	if seat != 0:
		var other := _member_in_seat(seat)
		if not other.is_empty() and other != m:
			other["seat"] = m["seat"]
			other["ready"] = false
		cpus.erase(seat)   # a person takes a CPU's chair
	m["seat"] = seat
	m["ready"] = false
	if seat != 0:
		m["avatar"] = _pick_free_avatar(int(m["avatar"]), int(m["mid"]), 0)
		_dedupe_avatars()
	_push_state()
	return ""


## Lobby: a player picks a character. Unique among seated players and CPUs unless the room allows copies.
func _do_avatar(mid: int, avatar: int) -> void:
	var m := member(mid)
	if m.is_empty():
		return
	var err := ""
	if phase != PHASE_LOBBY or not room.is_party():
		err = "You can only change character in a party lobby."
	elif countdown > 0:
		err = "The match is about to start."
	elif avatar < 0 or avatar >= NetProtocol.AVATARS:
		err = "No such character."
	elif int(m["seat"]) > 0 and _avatar_taken(avatar, mid, 0):
		err = "That character is taken."
	if err != "":
		_reply_rejected(mid, err)
		return
	m["avatar"] = avatar
	_push_state()


func _do_seat(mid: int, seat: int) -> void:
	var m := member(mid)
	var err := ""
	if m.is_empty() or phase != PHASE_LOBBY or not room.is_party():
		err = "You can only change seats in a party lobby."
	elif countdown > 0:
		err = "The match is about to start."
	elif seat < 0 or seat > room.config.players:
		err = "Bad seat."
	elif seat == int(m["seat"]):
		return
	elif seat != 0 and (cpus.has(seat) or not _member_in_seat(seat).is_empty()):
		err = "That seat is taken."
	if err != "":
		_reply_rejected(mid, err)
		return
	_party_set_seat(m, seat)


func _avatar_taken(avatar: int, except_mid: int, except_seat: int) -> bool:
	if room.dup_avatars:
		return false
	for m in members:
		if int(m["seat"]) > 0 and int(m["mid"]) != except_mid and int(m["avatar"]) == avatar:
			return true
	for s in cpus:
		if int(s) != except_seat and int(cpus[s]["avatar"]) == avatar:
			return true
	return false


## `want` if free, else the next free character.
func _pick_free_avatar(want: int, except_mid: int, except_seat: int) -> int:
	for k in NetProtocol.AVATARS:
		var a := (want + k) % NetProtocol.AVATARS
		if not _avatar_taken(a, except_mid, except_seat):
			return a
	return want


## Make characters unique again (seat order wins) after seats or the duplicate rule changed.
func _dedupe_avatars() -> void:
	if room.dup_avatars:
		return
	var used := {}
	for seat in party_seats():
		match seat["kind"]:
			"human":
				var m := member(int(seat["mid"]))
				var a := int(m["avatar"])
				if used.has(a):
					for k in NetProtocol.AVATARS:
						var b := (a + k) % NetProtocol.AVATARS
						if not used.has(b):
							a = b
							break
					m["avatar"] = a
				used[a] = true
			"cpu":
				var c: Dictionary = cpus[int(seat["seat"])]
				var a := int(c["avatar"])
				if used.has(a):
					for k in NetProtocol.AVATARS:
						var b := (a + k) % NetProtocol.AVATARS
						if not used.has(b):
							a = b
							break
					c["avatar"] = a
				used[a] = true


## After the format or the number of seats changed: seat everybody again.
func _reseat() -> void:
	if room.is_party():
		for s in cpus.keys():
			if int(s) > room.config.players:
				cpus.erase(s)
		var taken := {}
		for s in cpus:
			taken[int(s)] = true
		var waiting: Array = []
		for m in members:
			var s := int(m["seat"])
			if s >= 1 and s <= room.config.players and not taken.has(s):
				taken[s] = true
			else:
				m["seat"] = 0
				waiting.append(m)
		for m in waiting:
			for s in range(1, room.config.players + 1):
				if not taken.has(s):
					taken[s] = true
					m["seat"] = s
					break
	else:
		var k := 0
		for m in members:
			if room.tournament:
				m["seat"] = NetProtocol.SEAT_ENTRANT if int(m["seat"]) != 0 or not room.spectators else 0
			else:
				m["seat"] = [1, 2][k] if k < 2 else 0
				k += 1
	for m in members:
		m["ready"] = false


func _cancel_countdown(text: String) -> void:
	if _countdown_left <= 0.0 and countdown == 0:
		return
	_countdown_left = 0.0
	countdown = 0
	_broadcast("_c_countdown", [0])
	if text != "":
		_notice_all(text)


func _countdown_tick(delta: float) -> void:
	_countdown_left -= delta
	if not _party_ready():
		_cancel_countdown("COUNTDOWN CANCELLED")
		return
	if _countdown_left <= 0.0:
		_countdown_left = 0.0
		countdown = 0
		_begin_party("")
		return
	var n := ceili(_countdown_left)
	if n != countdown:
		countdown = n
		_broadcast("_c_countdown", [n])


## One CPU decision per `cpu_delay`: item first (if it wants one), then the placement.
func _cpu_tick(delta: float) -> void:
	if _match == null or phase != PHASE_MATCH or _match.paused or _match.is_over():
		return
	_cpu_wait -= delta
	if _cpu_wait > 0.0:
		return
	var seat := _match.current_seat()
	if not cpus.has(seat):
		_cpu_plan = {}
		return
	_cpu_wait = cpu_delay
	if _cpu_plan.is_empty() or int(_cpu_plan["seat"]) != seat:
		var ai = _cpu_ai.get(seat)
		if ai == null:
			return
		_cpu_plan = ai.choose_action(_match.ctrl.public_view())
		_cpu_plan["seat"] = seat
	if int(_cpu_plan.get("item", -1)) >= 0:
		var slot_ := int(_cpu_plan["item"])
		_cpu_plan["item"] = -1
		var ri := _match.handle_item(seat, slot_, _cpu_plan.get("targets", []))
		if ri["ok"]:
			if _match.is_over() or _match.current_seat() != seat:
				_cpu_plan = {}
			_broadcast_batch(ri)
			return
	var rp := _match.handle_place(seat, int(_cpu_plan.get("cell", -1)))
	_cpu_plan = {}
	if not rp["ok"]:
		var legal := _match.ctrl.legal_cells()
		if legal.is_empty():
			return
		rp = _match.handle_place(seat, int(legal[0]))
		if not rp["ok"]:
			return
	_broadcast_batch(rp)


# ================================================================== CLIENT: joining
## Connect to a room. The result arrives as `join_result`.
func join(ip: String, port: int, name_: String, avatar: int, password: String = "", spectate: bool = false, token: String = "") -> String:
	_shutdown()
	host_ip = ip
	host_port = port
	_name = NetProtocol.clean_name(name_)
	if _name == "":
		_name = "PLAYER"
	_avatar = clampi(avatar, 0, NetProtocol.AVATARS - 1)
	_password = password
	_spectate = spectate
	_token = token
	role = Role.CLIENT
	set_process(true)
	var err := _connect()
	if err != "":
		_shutdown()
	return err


func token() -> String:
	return _token


func _connect() -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host_ip, host_port) != OK:
		return "Could not open a connection."
	_reject_reason = ""
	_mp.auth_callback = _on_auth
	_mp.auth_timeout = auth_seconds
	_mp.multiplayer_peer = peer
	_attempt_left = attempt_seconds
	return ""


# ================================================================== authentication
func _on_peer_authenticating(peer: int) -> void:
	if role != Role.HOST:
		return   # clients wait for the host's challenge
	var nonce := NetProtocol.random_hex(16)
	_pending[peer] = {"nonce": nonce, "accepted": false}
	_mp.send_auth(peer, NetProtocol.encode({"t": "challenge", "nonce": nonce, "locked": room.locked()}))


func _on_auth(peer: int, data: PackedByteArray) -> void:
	var d := NetProtocol.decode(data)
	if role == Role.HOST:
		_host_auth(peer, d)
	elif role == Role.CLIENT and peer == 1:
		match str(d.get("t", "")):
			"challenge":
				var nonce := str(d.get("nonce", ""))
				_mp.send_auth(1, NetProtocol.encode({
					"t": "hello", "game": NetProtocol.GAME, "v": NetProtocol.VERSION, "name": _name,
					"avatar": _avatar, "token": _token, "spectate": _spectate,
					"proof": NetProtocol.password_proof(NetProtocol.password_hash(_password), nonce),
				}))
			"ok":
				_mp.complete_auth(1)
			"no":
				_reject_reason = NetProtocol.clean_name(d.get("reason", "REFUSED"), 40)


func _host_auth(peer: int, d: Dictionary) -> void:
	var p: Dictionary = _pending.get(peer, {})
	if p.is_empty() or p["accepted"] or str(d.get("t", "")) != "hello":
		return
	var hello := NetProtocol.parse_hello(d)
	if hello.is_empty():
		var v := int(d.get("v", -1))
		_refuse(peer, "DIFFERENT GAME VERSION" if v != NetProtocol.VERSION else "BAD REQUEST")
		return
	if room.locked():
		if hello["proof"] == "":
			_refuse(peer, "PASSWORD REQUIRED")
			return
		if hello["proof"] != NetProtocol.password_proof(room.pw_hash, p["nonce"]):
			_refuse(peer, "WRONG PASSWORD")
			return
	var back := _mid_by_token(hello["token"])
	if back == 0:
		if members.size() + _accepted_pending() >= room.capacity:
			_refuse(peer, "ROOM IS FULL")
			return
		var watching: bool = hello["spectate"] or phase != PHASE_LOBBY or _free_seat() == 0
		if watching and not room.spectators:
			_refuse(peer, "MATCH IN PROGRESS" if phase != PHASE_LOBBY else "ROOM IS FULL")
			return
	p["hello"] = hello
	p["accepted"] = true
	p["back"] = back
	_mp.send_auth(peer, NetProtocol.encode({"t": "ok"}))
	_mp.complete_auth(peer)


func _refuse(peer: int, reason: String) -> void:
	_pending.erase(peer)
	_kicking[peer] = true
	_mp.send_auth(peer, NetProtocol.encode({"t": "no", "reason": reason}))
	get_tree().create_timer(0.3).timeout.connect(func(): _disconnect_peer(peer))


func _on_auth_failed(peer: int) -> void:
	_pending.erase(peer)
	_kicking.erase(peer)   # refused peers never "connect", so their disconnect never clears this


# ================================================================== connection events
func _on_peer_connected(peer: int) -> void:
	if role != Role.HOST:
		return
	var p: Dictionary = _pending.get(peer, {})
	_pending.erase(peer)
	if p.is_empty() or not p.get("accepted", false):
		_disconnect_peer(peer)
		return
	_set_timeouts(peer)
	var hello: Dictionary = p["hello"]
	var mid: int = int(p["back"])
	if mid != 0 and member(mid).is_empty():
		mid = 0   # their seat expired (or they were removed) while this connection was being accepted
	if mid != 0:
		# Rejoin: take the seat back (and replace a stale connection if it never timed out).
		var old := int(_peer_of.get(mid, 0))
		if old > 0 and old != peer:
			_kicking[old] = true
			_disconnect_peer(old)
		_peer_of[mid] = peer
		var m := member(mid)
		m["online"] = true
		m["name"] = hello["name"]
		if not room.is_party():
			m["avatar"] = hello["avatar"]   # (a party seat keeps the character it was given)
		_grace.erase(mid)
		_send(peer, "_c_welcome", [{"mid": mid, "token": _tokens[mid], "room": room.to_public(), "room_id": room_id, "back": true}])
		_notice_all("%s IS BACK" % m["name"])
		_refresh_pause()
	else:
		mid = _next_mid
		_next_mid += 1
		var tok := NetProtocol.random_hex(12)
		_tokens[mid] = tok
		_peer_of[mid] = peer
		var seat := 0 if hello["spectate"] or phase != PHASE_LOBBY else _free_seat()
		var avatar := int(hello["avatar"])
		if room.is_party() and seat > 0:
			avatar = _pick_free_avatar(avatar, mid, 0)
		members.append(_new_member(mid, hello["name"], avatar, seat, false))
		_send(peer, "_c_welcome", [{"mid": mid, "token": tok, "room": room.to_public(), "room_id": room_id, "back": false}])
		_notice_all("%s JOINED" % hello["name"])
	# The match (running or just finished) first, so the screen is built from the host's truth;
	# then the room. Someone who rejoins during the result still sees how the match ended.
	if _match != null and phase in [PHASE_MATCH, PHASE_RESULT]:
		_send(peer, "_c_match", [{"info": _info_public(), "snapshot": _match.snapshot(), "phase": phase}])
		_send(peer, "_c_paused", [_pause_now()])
	_push_state()


func _on_peer_disconnected(peer: int) -> void:
	if role != Role.HOST:
		return
	_pending.erase(peer)
	if _kicking.has(peer):
		_kicking.erase(peer)
		return
	var mid := _mid_of_peer(peer)
	if mid == 0:
		return
	if _leaving_mids.has(mid):
		_leaving_mids.erase(mid)
		_depart(mid, "%s LEFT" % member(mid).get("name", "?"))
		return
	_drop(mid)


func _on_connected_to_server() -> void:
	if role != Role.CLIENT:
		return
	_attempt_left = 0.0
	_set_timeouts(1)


func _on_connection_failed() -> void:
	if role != Role.CLIENT:
		return
	_lost_host()


func _on_server_disconnected() -> void:
	if role != Role.CLIENT:
		return
	_lost_host()


func _lost_host() -> void:
	_attempt_left = 0.0
	if _leaving:
		_shutdown()
		return
	if _reject_reason != "":
		var r := _reject_reason
		var was_joined := _joined
		_shutdown()
		if was_joined:
			ended.emit(r)
		else:
			join_result.emit(false, r)
		return
	if _end_reason != "":
		var e := _end_reason
		_shutdown()
		ended.emit(e)
		return
	if not _joined:
		_shutdown()
		join_result.emit(false, "NO ROOM AT THAT ADDRESS")
		return
	if not _reconnecting:
		_reconnecting = true
		_reconnect_left = reconnect_seconds
		link_lost.emit()
	_mp.multiplayer_peer = OfflineMultiplayerPeer.new()
	_retry_wait = 1.0


# ================================================================== host: departures
## Unexpected disconnect: keep the seat for `grace_seconds`.
func _drop(mid: int) -> void:
	var m := member(mid)
	if m.is_empty():
		return
	_peer_of[mid] = 0
	if phase == PHASE_LOBBY:
		_depart(mid, "%s LEFT" % m["name"])
		return
	m["online"] = false
	m["ready"] = false
	_grace[mid] = grace_seconds
	_notice_all("%s LOST CONNECTION" % m["name"])
	_refresh_pause()
	_push_state()


## Gone for good: free the seat, forfeit a running match, withdraw from the bracket.
func _depart(mid: int, text: String) -> void:
	var m := member(mid)
	if m.is_empty():
		return
	members.erase(m)
	_grace.erase(mid)
	_tokens.erase(mid)
	_peer_of.erase(mid)
	if int(m["seat"]) > 0 and _countdown_left > 0.0:
		_cancel_countdown("COUNTDOWN CANCELLED")
	if _tournament != null:
		_tournament.withdraw_mid(mid)
		bracket = _tournament.to_public()
	_notice_all(text)
	if phase == PHASE_MATCH and _match != null and _seat_of.has(mid) and not _match.is_over():
		var r := _match.forfeit(int(_seat_of[mid]), "disconnect")
		if r["ok"]:
			_refresh_pause()
			_broadcast_batch(r)
			return
	_refresh_pause()
	_push_state()


## pause_info with the seconds that are actually left (for someone who arrives mid-pause).
func _pause_now() -> Dictionary:
	if pause_info.is_empty():
		return {}
	var d := pause_info.duplicate()
	for mid in _grace:
		if _seat_of.has(mid):
			d["seconds"] = int(ceil(float(_grace[mid])))
	return d


func _refresh_pause() -> void:
	if _match == null or _match.is_over():
		if not pause_info.is_empty():
			pause_info = {}
			_broadcast("_c_paused", [{}])
		return
	var waiting: Dictionary = {}
	for mid in _grace:
		if _seat_of.has(mid):
			waiting = {"name": member(mid).get("name", "?"), "seconds": int(ceil(float(_grace[mid])))}
	_match.paused = not waiting.is_empty()
	if waiting.is_empty() and pause_info.is_empty():
		return
	if not waiting.is_empty() and not pause_info.is_empty() and waiting["name"] == pause_info["name"]:
		return
	pause_info = waiting
	_broadcast("_c_paused", [pause_info])


# ================================================================== host: match
func _begin_match(x_mid: int, o_mid: int, label: String) -> void:
	var cfg := GameConfig.from_dict(room.config.to_dict())
	cfg.seed_value = 0   # fresh random hidden map every match
	_match = MatchHost.new(cfg)
	_seat_of = {x_mid: 1, o_mid: 2}
	var x := member(x_mid)
	var o := member(o_mid)
	match_info = {
		"names": {1: x.get("name", "X"), 2: o.get("name", "O")},
		"mids": {1: x_mid, 2: o_mid},
		"avatars": {1: x.get("avatar", 0), 2: o.get("avatar", 1)},
		"label": label,
		"tournament": _tournament != null,
	}
	last_result = {}
	pause_info = {}
	phase = PHASE_MATCH
	for m in members:
		m["ready"] = false
	# _c_match before _c_state: clients must never pair the new names with the old board.
	_broadcast("_c_match", [{"info": _info_public(), "snapshot": _match.snapshot(), "phase": PHASE_MATCH}])
	_push_state()
	_refresh_pause()   # an entrant who is still reconnecting pauses the new match straight away


## Party: seats 1..N, filled by the people sitting there and by the host's CPUs.
func _begin_party(label: String) -> void:
	var cfg := GameConfig.from_dict(room.config.to_dict())
	cfg.seed_value = 0
	_match = MatchHost.new(cfg)
	_seat_of = {}
	_cpu_ai = {}
	_cpu_plan = {}
	_cpu_wait = cpu_delay
	var names := {}
	var mids := {}
	var avatars := {}
	var levels := {}
	for s in range(1, cfg.players + 1):
		if cpus.has(s):
			var c: Dictionary = cpus[s]
			names[s] = c["name"]
			mids[s] = 0
			avatars[s] = c["avatar"]
			levels[s] = c["level"]
			_cpu_ai[s] = PartyAI.new(int(c["level"]), s * 7919 + randi() % 100000)
		else:
			var m := _member_in_seat(s)
			names[s] = m.get("name", "PLAYER")
			mids[s] = int(m.get("mid", 0))
			avatars[s] = int(m.get("avatar", 0))
			_seat_of[int(m.get("mid", 0))] = s
	match_info = {"names": names, "mids": mids, "avatars": avatars, "cpu": levels, "label": label,
		"tournament": false, "party": true, "players": cfg.players}
	last_result = {}
	pause_info = {}
	countdown = 0
	_countdown_left = 0.0
	phase = PHASE_MATCH
	for m in members:
		m["ready"] = false
	_broadcast("_c_match", [{"info": _info_public(), "snapshot": _match.snapshot(), "phase": PHASE_MATCH}])
	_push_state()
	_refresh_pause()


func _info_public() -> Dictionary:
	var d := match_info.duplicate(true)
	d.erase("snapshot")
	return d


func _handle_place(mid: int, cell) -> void:
	if _match == null or phase != PHASE_MATCH:
		_reply_rejected(mid, "No match is running.")
		return
	_handle_result(mid, _match.handle_place(int(_seat_of.get(mid, 0)), cell))


func _handle_item(mid: int, slot_, targets) -> void:
	if _match == null or phase != PHASE_MATCH:
		_reply_rejected(mid, "No match is running.")
		return
	_handle_result(mid, _match.handle_item(int(_seat_of.get(mid, 0)), slot_, targets))


func _handle_result(mid: int, r: Dictionary) -> void:
	if not r["ok"]:
		_reply_rejected(mid, r["error"])
		return
	_broadcast_batch(r)


func _broadcast_batch(r: Dictionary) -> void:
	var b := {"seq": r["seq"], "events": r["events"]}
	if _match.compact:
		# Party: changed cells only, plus a fingerprint the clients check; a full snapshot now and then.
		b["hash"] = r["hash"]
		if r["full"]:
			b["snapshot"] = r["snapshot"]
		else:
			b["delta"] = r["delta"]
	else:
		b["snapshot"] = r["snapshot"]
	_broadcast("_c_batch", [b])
	_cpu_wait = cpu_delay
	if _match.is_over():
		_after_match(r["snapshot"])


func _after_match(snap: Dictionary) -> void:
	var w := int(snap.get("winner", 0)) if int(snap.get("status", 0)) == MatchState.Status.WON else 0
	var names: Dictionary = match_info.get("names", {})
	last_result = {"winner": w, "reason": str(snap.get("end_reason", "")), "label": match_info.get("label", ""),
		"name": names.get(w, "") if w != 0 else "", "note": ""}
	if bool(match_info.get("party", false)):
		last_result["party"] = true
		last_result["ranking"] = Array(snap.get("ranking", []))
		last_result["draw_seats"] = Array(snap.get("draw_seats", []))
	if _tournament != null:
		var rep := _tournament.report(w)
		last_result["note"] = rep["note"]
		if rep["decided"] and rep["note"] == "COIN TOSS":
			var e: Dictionary = _tournament.entrants[rep["winner"]]
			last_result["note"] = "COIN TOSS: %s GOES THROUGH" % e["name"]
		elif not rep["decided"]:
			last_result["note"] = "DRAW: REPLAY WITH SIDES SWAPPED"
		bracket = _tournament.to_public()
		if _tournament.is_over():
			last_result["champion"] = _tournament.entrants[_tournament.champion()]["name"]
	_grace_cleanup_after_match()
	phase = PHASE_RESULT
	_push_state()


func _grace_cleanup_after_match() -> void:
	pause_info = {}
	if _match != null:
		_match.paused = false


# ================================================================== host: RPC handlers (from clients)
@rpc("any_peer", "call_remote", "reliable")
func _h_ready(on) -> void:
	var mid := _sender_mid()
	if mid != 0 and typeof(on) == TYPE_BOOL:
		_do_ready(mid, on)


@rpc("any_peer", "call_remote", "reliable")
func _h_place(cell) -> void:
	var mid := _sender_mid()
	if mid != 0:
		_handle_place(mid, cell)


@rpc("any_peer", "call_remote", "reliable")
func _h_item(slot_, targets) -> void:
	var mid := _sender_mid()
	if mid != 0:
		_handle_item(mid, slot_, targets)


@rpc("any_peer", "call_remote", "reliable")
func _h_resync() -> void:
	var mid := _sender_mid()
	if mid == 0:
		return
	var peer := int(_peer_of.get(mid, 0))
	if _match != null and phase in [PHASE_MATCH, PHASE_RESULT]:
		_send(peer, "_c_batch", [{"seq": _match.seq, "events": [], "snapshot": _match.snapshot(), "resync": true}])
	_send(peer, "_c_state", [_public_state()])


@rpc("any_peer", "call_remote", "reliable")
func _h_avatar(avatar) -> void:
	var mid := _sender_mid()
	if mid != 0 and typeof(avatar) == TYPE_INT:
		_do_avatar(mid, avatar)


@rpc("any_peer", "call_remote", "reliable")
func _h_seat(seat) -> void:
	var mid := _sender_mid()
	if mid != 0 and typeof(seat) == TYPE_INT:
		_do_seat(mid, seat)


@rpc("any_peer", "call_remote", "reliable")
func _h_leave() -> void:
	var mid := _sender_mid()
	if mid != 0:
		_leaving_mids[mid] = true


func _do_ready(mid: int, on: bool) -> void:
	if phase != PHASE_LOBBY:
		return
	var m := member(mid)
	if m.is_empty() or m["ready"] == on:
		return
	m["ready"] = on
	if not on and int(m["seat"]) > 0 and _countdown_left > 0.0:
		_cancel_countdown("%s IS NOT READY - COUNTDOWN CANCELLED" % m["name"])
	_push_state()


func _sender_mid() -> int:
	if role != Role.HOST or _leaving:
		return 0
	return _mid_of_peer(_mp.get_remote_sender_id())


# ================================================================== client: RPC handlers (from the host)
@rpc("authority", "call_remote", "reliable")
func _c_welcome(d: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	var new_room := str(d.get("room_id", ""))
	if _reconnecting and new_room != room_id:
		# Same address, different room (the host restarted): ours is gone.
		var was_match := phase == PHASE_MATCH
		_send(1, "_h_leave", [])
		_flush_then_shutdown()
		ended.emit("HOST LEFT - MATCH CANCELLED" if was_match else "THE ROOM WAS CLOSED")
		return
	my_mid = int(d.get("mid", 0))
	_token = str(d.get("token", ""))
	room_id = new_room
	room = RoomSettings.from_dict(d.get("room", {}))
	if _reconnecting:
		_reconnecting = false
		link_restored.emit()
		if not bool(d.get("back", false)):
			notice.emit("YOU WERE AWAY TOO LONG - YOUR SEAT WAS GIVEN UP")
	elif not _joined:
		_joined = true
		join_result.emit(true, "")


@rpc("authority", "call_remote", "reliable")
func _c_state(d: Dictionary) -> void:
	if role == Role.CLIENT:
		members = d.get("members", [])
		cpus = d.get("cpus", {})
		countdown = int(d.get("countdown", 0))
		phase = str(d.get("phase", PHASE_LOBBY))
		bracket = d.get("bracket", {})
		last_result = d.get("result", {})
		room = RoomSettings.from_dict(d.get("room", {}))
		var info: Dictionary = d.get("info", {})
		if not info.is_empty():
			var snap = match_info.get("snapshot", {})
			if str(info.get("mids", {})) != str(match_info.get("mids", {})) or \
					str(info.get("label", "")) != str(match_info.get("label", "")):
				snap = {}   # a different match: never show the old board under the new names
			match_info = info
			match_info["snapshot"] = snap
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _c_match(d: Dictionary) -> void:
	match_info = d.get("info", {}).duplicate(true)
	match_info["snapshot"] = d.get("snapshot", {})
	phase = PHASE_RESULT if str(d.get("phase", "")) == PHASE_RESULT else PHASE_MATCH
	pause_info = {}
	countdown = 0
	_resync_pending = false
	match_started.emit()


@rpc("authority", "call_remote", "reliable")
func _c_countdown(n: int) -> void:
	countdown = clampi(n, 0, 9)
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _c_batch(b: Dictionary) -> void:
	if b.has("delta"):
		# Rebuild the full snapshot from the one we hold plus the changed cells, and check the
		# host's fingerprint. Anything that does not fit means we missed something: ask for a resync.
		if _resync_pending:
			return
		var prev: Dictionary = match_info.get("snapshot", {})
		var snap := {}
		if not prev.is_empty() and int(prev.get("seq", -9)) + 1 == int(b.get("seq", -1)):
			snap = MatchMirror.merge_delta(prev, b["delta"])
		if snap.is_empty() or MatchMirror.snapshot_hash(snap) != str(b.get("hash", "")):
			_resync_pending = true
			request_resync()
			return
		b = {"seq": b["seq"], "events": b.get("events", []), "snapshot": snap}
	elif b.has("hash") and not b.get("resync", false) and MatchMirror.snapshot_hash(b.get("snapshot", {})) != str(b["hash"]):
		if not _resync_pending:
			_resync_pending = true
			request_resync()
		return
	if b.get("resync", false):
		_resync_pending = false
	if not match_info.is_empty():
		match_info["snapshot"] = b.get("snapshot", {})
	batch.emit(b)


@rpc("authority", "call_remote", "reliable")
func _c_rejected(err: String) -> void:
	rejected.emit(err)


@rpc("authority", "call_remote", "reliable")
func _c_paused(info: Dictionary) -> void:
	pause_info = info
	match_paused.emit(info)


@rpc("authority", "call_remote", "reliable")
func _c_pings(d: Dictionary) -> void:
	for m in members:
		if d.has(int(m["mid"])):
			m["ping"] = int(d[int(m["mid"])])
	pings_updated.emit()


@rpc("authority", "call_remote", "reliable")
func _c_notice(text: String) -> void:
	notice.emit(text)


@rpc("authority", "call_remote", "reliable")
func _c_kicked(reason: String) -> void:
	_end_reason = reason


@rpc("authority", "call_remote", "reliable")
func _c_closed(reason: String) -> void:
	_end_reason = reason


# ================================================================== plumbing
func _process(delta: float) -> void:
	_flush_queue()
	if role == Role.HOST:
		_host_tick(delta)
	elif role == Role.CLIENT:
		_client_tick(delta)


func _host_tick(delta: float) -> void:
	if _countdown_left > 0.0:
		_countdown_tick(delta)
	if not cpus.is_empty():
		_cpu_tick(delta)
	var expired: Array = []
	for mid in _grace.keys():
		_grace[mid] = float(_grace[mid]) - delta
		if float(_grace[mid]) <= 0.0:
			expired.append(mid)
	for mid in expired:
		_depart(mid, "%s DID NOT COME BACK" % member(mid).get("name", "?"))
	_ping_timer += delta
	if _ping_timer >= 2.0:
		_ping_timer = 0.0
		var pings: Dictionary = {}
		var enet := _enet()
		for m in members:
			var mid := int(m["mid"])
			var peer := int(_peer_of.get(mid, 0))
			var ms := 0
			if mid != my_mid:
				ms = -1
				if peer > 0 and enet != null:
					var pp := enet.get_peer(peer)
					if pp != null:
						ms = int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
			m["ping"] = ms
			pings[mid] = ms
		_broadcast("_c_pings", [pings])


func _client_tick(delta: float) -> void:
	if _attempt_left > 0.0:
		_attempt_left -= delta
		if _attempt_left <= 0.0:
			_attempt_left = 0.0
			# this attempt is hanging: give up on it
			_mp.multiplayer_peer = OfflineMultiplayerPeer.new()
			_lost_host()
			return
	if _reconnecting:
		_reconnect_left -= delta
		if _reconnect_left <= 0.0:
			var during_match := phase == PHASE_MATCH
			_shutdown()
			ended.emit("HOST LEFT - MATCH CANCELLED" if during_match else "LOST CONNECTION TO THE HOST")
			return
		if _retry_wait > 0.0:
			_retry_wait -= delta
			if _retry_wait <= 0.0 and _attempt_left <= 0.0:
				if _connect() != "":
					_retry_wait = 1.0


func _intent(method: String, args: Array) -> void:
	if role == Role.HOST:
		match method:
			"_h_ready": _do_ready(my_mid, bool(args[0]))
			"_h_avatar": _do_avatar(my_mid, int(args[0]))
			"_h_seat": _do_seat(my_mid, int(args[0]))
			"_h_place": _handle_place(my_mid, args[0])
			"_h_item": _handle_item(my_mid, args[0], args[1])
			"_h_resync":
				if _match != null:
					batch.emit({"seq": _match.seq, "events": [], "snapshot": _match.snapshot(), "resync": true})
	elif role == Role.CLIENT and _joined and not _reconnecting:
		_send(1, method, args)


func _reply_rejected(mid: int, err: String) -> void:
	if mid == my_mid:
		rejected.emit(err)
	else:
		_send(int(_peer_of.get(mid, 0)), "_c_rejected", [err])


## Send to every connected member, then run the same handler locally (the host is a viewer too).
func _broadcast(method: String, args: Array) -> void:
	var bad := NetProtocol.forbidden_path(args)
	if bad != "":
		push_error("NetSession: refusing to broadcast %s (%s)" % [method, bad])
		return
	for m in members:
		var mid := int(m["mid"])
		var peer := int(_peer_of.get(mid, 0))
		if mid != my_mid and peer > 0:
			_send(peer, method, args)
	callv(method, args)


func _notice_all(text: String) -> void:
	_broadcast("_c_notice", [text])


func _push_state() -> void:
	_broadcast("_c_state", [_public_state()])


func _public_state() -> Dictionary:
	var ms: Array = []
	for m in members:
		ms.append(m.duplicate())
	return {"members": ms, "phase": phase, "bracket": bracket, "result": last_result, "room": room.to_public(),
		"info": _info_public(), "cpus": cpus.duplicate(true), "countdown": countdown}


func _send(peer: int, method: String, args: Array) -> void:
	if peer <= 0:
		return
	if latency_ms > 0:
		_outq.append({"due": Time.get_ticks_msec() + latency_ms, "peer": peer, "method": method, "args": args.duplicate(true)})
		return
	_do_send(peer, method, args)


func _do_send(peer: int, method: String, args: Array) -> void:
	if not _mp.has_multiplayer_peer():
		return
	if _mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if role == Role.HOST and not peer in _mp.get_peers():
		return
	callv("rpc_id", [peer, method] + args)


func _flush_queue() -> void:
	var now := Time.get_ticks_msec()
	while not _outq.is_empty() and int(_outq[0]["due"]) <= now:
		var o: Dictionary = _outq.pop_front()
		_do_send(int(o["peer"]), o["method"], o["args"])


func _flush_then_shutdown() -> void:
	_leaving = true
	var epoch := _epoch
	# Wait out the simulated latency, hand ENet the last messages, then give it time to send them
	# before closing (closing drops anything still queued).
	get_tree().create_timer(0.1 + latency_ms / 1000.0).timeout.connect(func():
		if epoch != _epoch:
			return
		_flush_queue()
		get_tree().create_timer(0.25).timeout.connect(func():
			if epoch == _epoch:
				_shutdown()))


func _shutdown() -> void:
	_epoch += 1
	if _discovery != null:
		_discovery.stop()
		_discovery.queue_free()
		_discovery = null
	if _mp != null and _mp.has_multiplayer_peer():
		var p := _mp.multiplayer_peer
		_mp.multiplayer_peer = OfflineMultiplayerPeer.new()
		if p != null:
			p.close()
	if _mp != null:
		_mp.auth_callback = Callable()
	role = Role.NONE
	members = []
	phase = PHASE_LOBBY
	my_mid = 0
	match_info = {}
	bracket = {}
	last_result = {}
	pause_info = {}
	_match = null
	_seat_of.clear()
	_tournament = null
	cpus = {}
	countdown = 0
	_countdown_left = 0.0
	_cpu_ai.clear()
	_cpu_plan = {}
	_resync_pending = false
	_tokens.clear()
	_peer_of.clear()
	_pending.clear()
	_grace.clear()
	_kicking.clear()
	_leaving_mids.clear()
	_next_mid = 1
	_outq.clear()
	_reject_reason = ""
	_end_reason = ""
	_leaving = false
	_joined = false
	_reconnecting = false
	_attempt_left = 0.0
	_retry_wait = 0.0
	slot = -1
	set_process(false)


func _disconnect_peer(peer: int) -> void:
	if role == Role.HOST and _mp.has_multiplayer_peer():
		_mp.disconnect_peer(peer)


func _set_timeouts(peer: int) -> void:
	var e := _enet()
	if e == null:
		return
	var pp := e.get_peer(peer)
	if pp != null:
		pp.set_timeout(0, enet_timeout_ms.x, enet_timeout_ms.y)


func _enet() -> ENetMultiplayerPeer:
	if _mp == null or not _mp.has_multiplayer_peer():
		return null
	return _mp.multiplayer_peer as ENetMultiplayerPeer


func _new_member(mid: int, name_: String, avatar: int, seat: int, is_host: bool) -> Dictionary:
	return {"mid": mid, "name": name_, "avatar": avatar, "seat": seat, "ready": false, "host": is_host,
		"online": true, "ping": 0}


func _member_in_seat(seat: int) -> Dictionary:
	for m in members:
		if int(m["seat"]) == seat:
			return m
	return {}


func _count_seat(seat: int) -> int:
	var n := 0
	for m in members:
		if int(m["seat"]) == seat:
			n += 1
	return n


## Seat for a newcomer in the lobby: X, then O (match rooms), entrant (tournaments), else watch.
func _free_seat() -> int:
	if room.is_party():
		for seat in party_seats():
			if seat["kind"] == "open":
				return int(seat["seat"])
		return 0
	if room.tournament:
		return NetProtocol.SEAT_ENTRANT if _count_seat(NetProtocol.SEAT_ENTRANT) < NetProtocol.MAX_CAPACITY else 0
	for s in [1, 2]:
		if _member_in_seat(s).is_empty():
			return s
	return 0


func _accepted_pending() -> int:
	var n := 0
	for p in _pending.values():
		if p.get("accepted", false) and int(p.get("back", 0)) == 0:
			n += 1
	return n


func _mid_of_peer(peer: int) -> int:
	if peer <= 0:
		return 0
	for mid in _peer_of:
		if int(_peer_of[mid]) == peer:
			return int(mid)
	return 0


func _mid_by_token(tok: String) -> int:
	if tok == "":
		return 0
	for mid in _tokens:
		if _tokens[mid] != "" and _tokens[mid] == tok and not member(int(mid)).is_empty():
			return int(mid)
	return 0


func _discovery_info() -> Dictionary:
	var online := 0
	for m in members:
		if m["online"]:
			online += 1
	var status := "open"
	if phase != PHASE_LOBBY:
		status = "playing"
	elif members.size() >= room.capacity:
		status = "full"
	return {
		"id": room_id, "name": room.name, "host": me().get("name", "HOST"), "players": online,
		"capacity": room.capacity, "mode": room.config.mode, "tournament": room.tournament,
		"party": room.is_party(), "seats": room.config.players,
		"size": room.config.board_size, "win": room.config.win_length, "status": status,
		"locked": room.locked(), "spectators": room.spectators,
	}
