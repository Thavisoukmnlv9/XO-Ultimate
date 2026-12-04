class_name MatchMirror
extends RefCounted
## A client's copy of a networked match, rebuilt from the host's public snapshots.
## It has the same shape as a real match (MatchState + GameController) so the game screen, HUD and
## hints (legal cells, valid item targets) work unchanged, but its hidden map is always empty and
## it never decides anything: the host's snapshot always wins.

## The six per-cell arrays of a board. In party matches they travel as PackedByteArray.
const BOARD_KEYS := ["owner", "shield", "frozen_by", "cell_kind", "cell_timer", "zone"]

var ctrl: GameController
var seq: int = -1
var paused: bool = false


static func from_snapshot(snap: Dictionary) -> MatchMirror:
	var m := MatchMirror.new()
	m.apply(snap)
	return m


## Replace the local state with the host's. Returns false (and changes nothing) if `snap` is malformed.
func apply(snap: Dictionary) -> bool:
	var s := build_state(snap)
	if s == null:
		return false
	if ctrl == null:
		ctrl = GameController.new(null, s)
	else:
		ctrl.state = s
		ctrl.config = s.config
	seq = int(snap.get("seq", seq))
	paused = bool(snap.get("paused", false))
	return true


## True when `incoming` is the batch right after the one we have.
func is_next(incoming: int) -> bool:
	return incoming == seq + 1


static func build_state(snap: Dictionary) -> MatchState:
	var ot := typeof(snap.get("owner"))
	if typeof(snap.get("config")) != TYPE_DICTIONARY or (ot != TYPE_ARRAY and ot != TYPE_PACKED_BYTE_ARRAY):
		return null
	var cfg := GameConfig.from_dict(snap["config"])
	var size := int(snap.get("size", 0))
	if size != cfg.board_size or size < GameConfig.MIN_SIZE or size > GameConfig.MAX_SIZE:
		return null
	var players := int(snap.get("players", 2))
	if players != cfg.players or players < GameConfig.MIN_PLAYERS or players > GameConfig.MAX_PLAYERS:
		return null
	var n := size * size
	for key in BOARD_KEYS:
		var t := typeof(snap.get(key))
		if (t != TYPE_ARRAY and t != TYPE_PACKED_BYTE_ARRAY) or snap[key].size() != n:
			return null
	var s := MatchState.new()
	s.config = cfg
	s.board = PublicView.board_of(snap)
	s.hidden = {}
	s.turn = TurnManager.from_dict({
		"current": int(snap.get("current", 1)), "extra_moves": int(snap.get("extra_moves", 0)),
		"turn_count": int(snap.get("turn_count", 1)), "players": players, "out": _ints(snap.get("out", [])),
	})
	var inv = snap.get("inventories", {})
	var hp = snap.get("hp", {})
	var en = snap.get("energy", {})
	var cd = snap.get("cooldowns", {})
	s.inventories = {}
	s.hp = {}
	s.energy = {}
	s.cooldowns = {}
	for p in range(1, players + 1):
		s.inventories[p] = _ints(_side(inv, p))
		s.hp[p] = int(_side(hp, p, 0))
		s.energy[p] = int(_side(en, p, 0))
		var c := {}
		var src = _side(cd, p, {})
		if typeof(src) == TYPE_DICTIONARY:
			for k in src:
				c[int(k)] = int(src[k])
		s.cooldowns[p] = c
	s.item_used = bool(snap.get("item_used", false))
	s.status = int(snap.get("status", MatchState.Status.PLAYING))
	s.winner = int(snap.get("winner", 0))
	s.win_cells = _ints(snap.get("win_cells", []))
	s.end_reason = str(snap.get("end_reason", ""))
	s.action_count = int(snap.get("action_count", 0))
	s.round_no = int(snap.get("round", 1))
	s.ranking = _ints(snap.get("ranking", []))
	s.draw_seats = _ints(snap.get("draw_seats", []))
	return s


static func _side(d, p: int, fallback = []):
	if typeof(d) != TYPE_DICTIONARY:
		return fallback
	if d.has(p):
		return d[p]
	return d.get(str(p), fallback)


static func _ints(a) -> Array:
	var out: Array = []
	if typeof(a) != TYPE_ARRAY:
		return out
	for v in a:
		out.append(int(v))
	return out


# ------------------------------------------------------------------ compact boards and deltas
static func pack(a) -> PackedByteArray:
	if typeof(a) == TYPE_PACKED_BYTE_ARRAY:
		return a
	var out := PackedByteArray()
	if typeof(a) != TYPE_ARRAY:
		return out
	out.resize(a.size())
	for i in a.size():
		out[i] = clampi(int(a[i]), 0, 255)
	return out


## Short fingerprint of what a client's board must look like. The host sends it with every batch;
## a client that rebuilt its board from deltas compares and asks for a resync if it differs.
static func snapshot_hash(snap: Dictionary) -> String:
	var all := PackedByteArray()
	for key in BOARD_KEYS:
		all.append_array(pack(snap.get(key, [])))
	for k in ["current", "status", "winner", "extra_moves", "round"]:
		all.append(int(snap.get(k, 0)) & 255)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(all)
	return ctx.finish().hex_encode().substr(0, 16)


## `prev` (the last full snapshot) + a batch's delta -> the new full snapshot, or {} if it does
## not fit (wrong board size, cell index out of range).
static func merge_delta(prev: Dictionary, delta: Dictionary) -> Dictionary:
	var n := int(prev.get("size", 0)) * int(prev.get("size", 0))
	if n <= 0:
		return {}
	var idx = delta.get("idx")
	var vals = delta.get("vals")
	var rest = delta.get("rest")
	if typeof(idx) != TYPE_PACKED_INT32_ARRAY or typeof(vals) != TYPE_PACKED_BYTE_ARRAY or typeof(rest) != TYPE_DICTIONARY:
		return {}
	var k := BOARD_KEYS.size()
	if vals.size() != idx.size() * k:
		return {}
	var out: Dictionary = prev.duplicate()
	for key in rest:
		out[key] = rest[key]
	var cols: Array = []
	for key in BOARD_KEYS:
		var col := pack(prev.get(key, []))
		if col.size() != n:
			return {}
		cols.append(col.duplicate())
	for j in idx.size():
		var cell: int = idx[j]
		if cell < 0 or cell >= n:
			return {}
		for c in k:
			cols[c][cell] = vals[j * k + c]
	for c in k:
		out[BOARD_KEYS[c]] = cols[c]
	return out
