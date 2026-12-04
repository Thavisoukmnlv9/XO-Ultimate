class_name MatchHost
extends RefCounted
## The host's authoritative match. Wraps GameController and is the ONLY place a networked match
## changes. Pure logic (no networking), so it is unit-tested directly.
##
## The MatchState inside, with its hidden item map and RNG, never leaves this object: everything
## it returns is built from the controller's event list and PublicView, then checked by
## NetProtocol.forbidden_path() before it is handed to the network layer.

const FULL_EVERY := 20      # compact matches: a full snapshot every 20 batches (the rest are deltas)

var ctrl: GameController
var seq: int = 0              # increments with every accepted action; clients detect gaps with it
var paused: bool = false      # a seated player is reconnecting
## Compact matches (party rooms) send boards as PackedByteArray and batches as deltas. Two-player
## rooms keep the original full-snapshot batches.
var compact: bool = false
var _sent: Array = []         # the board columns as of the last accepted batch (what clients hold)


func _init(cfg: GameConfig) -> void:
	var c := GameConfig.from_dict(cfg.to_dict())
	c.seed_value = cfg.seed_value
	ctrl = GameController.new(c)
	compact = c.mode == GameConfig.Mode.PARTY
	_sent = _columns(PublicView.from_state(ctrl.state))


func is_over() -> bool:
	return ctrl.state.is_over()


func current_seat() -> int:
	return ctrl.current_player()


func handle_place(seat: int, cell) -> Dictionary:
	var err := _check_turn(seat)
	if err != "":
		return _fail(err)
	if not NetProtocol.valid_cell(cell, ctrl.state.board.count()):
		return _fail("That cell is off the board.")
	return _accept(ctrl.place(int(cell)))


func handle_item(seat: int, slot, targets) -> Dictionary:
	var err := _check_turn(seat)
	if err != "":
		return _fail(err)
	if typeof(slot) != TYPE_INT:
		return _fail("No such item.")
	if not NetProtocol.valid_targets(targets, ctrl.state.board.count()):
		return _fail("Invalid target.")
	return _accept(ctrl.use_item(int(slot), Array(targets)))


## `loser` left or ran out of time to come back. Two players: the other wins. More: that seat is
## knocked out and the match goes on while two or more remain.
func forfeit(loser: int, reason: String = "disconnect") -> Dictionary:
	if is_over() or loser < 1 or loser > ctrl.players() or ctrl.state.is_out(loser):
		return _fail("The match is over.")
	var r := ctrl.concede(loser, reason)
	if r["ok"] and is_over():
		paused = false
	return _accept(r)


## Everything a client needs to show the match. No hidden-item information.
func snapshot() -> Dictionary:
	var s := ctrl.state
	var v := PublicView.from_state(s)
	var c := s.config.to_dict()
	c.erase("seed_value")
	v["config"] = c
	v["seq"] = seq
	v["action_count"] = s.action_count
	v["end_reason"] = s.end_reason
	v["paused"] = paused
	if compact:
		for key in MatchMirror.BOARD_KEYS:
			v[key] = MatchMirror.pack(v[key])
	return v


func _columns(view: Dictionary) -> Array:
	var cols: Array = []
	for key in MatchMirror.BOARD_KEYS:
		cols.append(MatchMirror.pack(view[key]))
	return cols


## Only what changed since the last batch: the changed cell indexes, their six values each, and the
## small non-board part of the snapshot (turn, inventories, hp...). `config` never travels again.
func _delta_of(snap: Dictionary) -> Dictionary:
	var cols := _columns(snap)
	var idx := PackedInt32Array()
	var vals := PackedByteArray()
	var n: int = cols[0].size()
	for i in n:
		var changed := false
		for c in cols.size():
			if i >= _sent[c].size() or cols[c][i] != _sent[c][i]:
				changed = true
				break
		if changed:
			idx.append(i)
			for c in cols.size():
				vals.append(cols[c][i])
	_sent = cols
	var rest := snap.duplicate()
	for key in MatchMirror.BOARD_KEYS:
		rest.erase(key)
	rest.erase("config")
	return {"idx": idx, "vals": vals, "rest": rest}


func _check_turn(seat: int) -> String:
	if is_over():
		return "The match is over."
	if paused:
		return "Waiting for a player to reconnect."
	if seat < 1 or seat > ctrl.players():
		return "Spectators cannot play."
	if seat != ctrl.current_player():
		return "It is not your turn."
	return ""


func _accept(r: Dictionary) -> Dictionary:
	if not r["ok"]:
		return _fail(r["error"])
	seq += 1
	var snap := snapshot()
	var out := {"ok": true, "error": "", "seq": seq, "events": r["events"], "snapshot": snap}
	if compact:
		out["hash"] = MatchMirror.snapshot_hash(snap)
		out["delta"] = _delta_of(snap)
		out["full"] = seq % FULL_EVERY == 0 or is_over()
	var bad := NetProtocol.forbidden_path(out)
	assert(bad == "", "MatchHost would leak %s" % bad)
	if bad != "":
		push_error("MatchHost: refusing to send %s" % bad)
		return _fail("Internal error.")
	return out


func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "seq": seq, "events": [], "snapshot": {}}
