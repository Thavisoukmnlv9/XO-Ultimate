class_name NetProtocol
extends RefCounted
## Constants and input validation for LAN play. Pure functions, no networking.
##
## Everything that arrives from the network goes through one of the `valid_*` / `parse_*` helpers
## before the game looks at it, and everything the host sends goes through `forbidden_path()`, which
## refuses any payload that carries hidden-item information (the hidden map, the RNG or the seed).

const VERSION := 1
const GAME := "pixelxo"

## Slot k uses GAME_PORTS[k] for ENet and DISCOVERY_PORTS[k] for UDP discovery, so up to four hosts
## can share one machine (useful for testing).
const GAME_PORTS := [47150, 47152, 47154, 47156]
const DISCOVERY_PORTS := [47151, 47153, 47155, 47157]

const MAX_NAME := 10
const MAX_ROOM_NAME := 16
const MAX_PASSWORD := 16
const MAX_PACKET := 1024
const AVATARS := CharacterRegistry.COUNT
const MIN_CAPACITY := 2
const MAX_CAPACITY := 8       # most players in a match or tournament
const MAX_ROOM := 12          # most people in a party room (8 players + spectators)
const MIN_TOURNAMENT := 3

const NAME_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 -_."

## Seats inside a room.
const SEAT_NONE := 0      # spectator
const SEAT_X := 1
const SEAT_O := 2
const SEAT_ENTRANT := 3   # tournament participant (gets X or O per bracket match)
# In a PARTY room seats are simply 1..players (1-8); SEAT_ENTRANT is not used there.

const FORBIDDEN_KEYS := ["hidden", "hidden_map", "items_map"]
const FORBIDDEN_PREFIXES := ["rng", "seed", "spawn", "trap"]


## Upper-case, strip anything the bitmap font cannot draw, cap the length.
static func clean_name(raw, max_len: int = MAX_NAME) -> String:
	var s := str(raw).to_upper().strip_edges()
	var out := ""
	for ch in s:
		if NAME_CHARS.contains(ch):
			out += ch
	out = out.strip_edges()
	return out.substr(0, max_len)


## Hash of a room password as it is stored by the host. Empty password = no password.
static func password_hash(password: String) -> String:
	if password == "":
		return ""
	return _sha256("%s:pw:%s" % [GAME, password])


## Answer to the host's challenge: proves knowledge of the password without sending it.
static func password_proof(pw_hash: String, nonce: String) -> String:
	if pw_hash == "":
		return ""
	return _sha256("%s:proof:%s:%s" % [GAME, nonce, pw_hash])


static func _sha256(text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(text.to_utf8_buffer())
	return ctx.finish().hex_encode()


static func random_hex(bytes: int) -> String:
	var c := Crypto.new()
	return c.generate_random_bytes(bytes).hex_encode()


# ------------------------------------------------------------------ privacy guard
## Returns "" when `payload` is safe to send, otherwise the path of the first forbidden key.
static func forbidden_path(payload, path: String = "") -> String:
	match typeof(payload):
		TYPE_DICTIONARY:
			for k in payload:
				var ks := str(k).to_lower()
				if ks in FORBIDDEN_KEYS:
					return path + "/" + ks
				for pre in FORBIDDEN_PREFIXES:
					if ks.begins_with(pre):
						return path + "/" + ks
				var sub := forbidden_path(payload[k], path + "/" + ks)
				if sub != "":
					return sub
		TYPE_ARRAY:
			for i in payload.size():
				var sub := forbidden_path(payload[i], "%s[%d]" % [path, i])
				if sub != "":
					return sub
		TYPE_OBJECT:
			return path + "(object)"
	return ""


# ------------------------------------------------------------------ binary payloads (auth)
static func encode(d: Dictionary) -> PackedByteArray:
	return var_to_bytes(d)


## Decode bytes from a peer. Objects are never decoded; anything that is not a small Dictionary is {}.
static func decode(b: PackedByteArray) -> Dictionary:
	if b.size() < 8 or b.size() > MAX_PACKET:
		return {}
	var v = bytes_to_var(b)
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	return v


## The client's hello (second auth message). Returns a cleaned copy, or {} if invalid.
static func parse_hello(d: Dictionary) -> Dictionary:
	if int(d.get("v", -1)) != VERSION or str(d.get("game", "")) != GAME:
		return {}
	if typeof(d.get("name")) != TYPE_STRING or typeof(d.get("avatar")) != TYPE_INT:
		return {}
	var name := clean_name(d["name"])
	if name == "":
		return {}
	var token = d.get("token", "")
	var proof = d.get("proof", "")
	if typeof(token) != TYPE_STRING or typeof(proof) != TYPE_STRING or token.length() > 64 or proof.length() > 64:
		return {}
	return {
		"name": name,
		"avatar": clampi(int(d["avatar"]), 0, AVATARS - 1),
		"token": token,
		"proof": proof,
		"spectate": bool(d.get("spectate", false)),
	}


# ------------------------------------------------------------------ match intents
static func valid_cell(cell, cells: int) -> bool:
	return typeof(cell) == TYPE_INT and cell >= 0 and cell < cells


static func valid_targets(targets, cells: int) -> bool:
	if typeof(targets) != TYPE_ARRAY or targets.size() > 2:
		return false
	for t in targets:
		if not valid_cell(t, cells):
			return false
	return true


# ------------------------------------------------------------------ discovery (JSON over UDP)
static func discovery_query() -> PackedByteArray:
	return JSON.stringify({"game": GAME, "v": VERSION, "q": 1}).to_utf8_buffer()


static func is_query(pkt: PackedByteArray) -> bool:
	if pkt.size() == 0 or pkt.size() > MAX_PACKET:
		return false
	var d = _json(pkt)
	return typeof(d) == TYPE_DICTIONARY and d.get("game") == GAME and d.has("q")


static func discovery_reply(info: Dictionary) -> PackedByteArray:
	var d := info.duplicate()
	d["game"] = GAME
	d["v"] = VERSION
	d["r"] = 1
	return JSON.stringify(d).to_utf8_buffer()


## Quiet JSON parse (the static JSON.parse_string logs an error for every bad packet).
static func _json(pkt: PackedByteArray):
	var j := JSON.new()
	if j.parse(pkt.get_string_from_utf8()) != OK:
		return null
	return j.data


## A host's reply, cleaned into a room-list entry. {} when invalid.
static func parse_reply(pkt: PackedByteArray) -> Dictionary:
	if pkt.size() == 0 or pkt.size() > MAX_PACKET:
		return {}
	var d = _json(pkt)
	if typeof(d) != TYPE_DICTIONARY or d.get("game") != GAME or not d.has("r"):
		return {}
	var slot := int(d.get("slot", -1))
	if slot < 0 or slot >= GAME_PORTS.size():
		return {}
	var rid := str(d.get("id", ""))
	if rid.length() > 32 or not rid.is_valid_hex_number():
		rid = ""
	return {
		"id": rid,
		"version": int(d.get("v", 0)),
		"name": clean_name(d.get("name", "ROOM"), MAX_ROOM_NAME),
		"host": clean_name(d.get("host", "HOST")),
		"players": clampi(int(d.get("players", 0)), 0, MAX_ROOM),
		"capacity": clampi(int(d.get("capacity", 2)), MIN_CAPACITY, MAX_ROOM),
		"mode": clampi(int(d.get("mode", 0)), 0, 3),
		"tournament": bool(d.get("tournament", false)),
		"party": bool(d.get("party", false)),
		"seats": clampi(int(d.get("seats", 2)), 2, MAX_CAPACITY),
		"size": clampi(int(d.get("size", 3)), 3, 20),
		"win": clampi(int(d.get("win", 3)), 3, 5),
		"status": str(d.get("status", "open")) if str(d.get("status", "open")) in ["open", "full", "playing"] else "open",
		"locked": bool(d.get("locked", false)),
		"spectators": bool(d.get("spectators", true)),
		"slot": slot,
		"port": int(GAME_PORTS[slot]),
	}


## The text a room's QR code carries. Phones show it; typing the address or the code in the game works too.
static func join_link(ip: String, port: int, code: String) -> String:
	return "pixelxo://join/%s:%d/%s" % [ip, port, code.replace("-", "").replace(" ", "")]


## What a person typed or pasted into the join box: "192.168.1.20", "192.168.1.20:47152" or the
## whole join link. {"ip", "port"} or {} if it is none of those.
static func parse_join_text(text: String) -> Dictionary:
	var t := text.strip_edges()
	if t.to_lower().begins_with("pixelxo://join/"):
		t = t.substr(15).split("/")[0]
	return parse_address(t)


## "192.168.1.20", "192.168.1.20:47152" -> {"ip": ..., "port": ...}; {} if malformed.
static func parse_address(text: String) -> Dictionary:
	var t := text.strip_edges()
	var port := int(GAME_PORTS[0])
	var colon := t.rfind(":")
	if colon >= 0:
		var ps := t.substr(colon + 1)
		if not ps.is_valid_int():
			return {}
		port = int(ps)
		t = t.substr(0, colon)
		if port < 1 or port > 65535:
			return {}
	if t == "LOCALHOST" or t == "localhost":
		t = "127.0.0.1"
	if not t.is_valid_ip_address() or t.contains(":"):
		return {}
	return {"ip": t, "port": port}
