class_name TurnManager
extends RefCounted
## Whose move it is, and how many banked extra moves they have.
## The ONLY place a turn can change hands, so extra turns can never skip or duplicate a turn.
## Seats 1..players move in order; eliminated seats (`out`) are skipped. With two players and
## nobody out this is plain alternation.

const MAX_EXTRA := 3

var players: int = 2
var current: int = 1
var extra_moves: int = 0
var turn_count: int = 1   # increments every time the turn passes to another player
var out: Dictionary = {}  # seat -> true once eliminated


func _init(n: int = 2) -> void:
	players = n


## Seats still in the match, in turn order starting from seat 1.
func active() -> Array:
	var a: Array = []
	for s in range(1, players + 1):
		if not out.has(s):
			a.append(s)
	return a


## The first active seat after `seat` (wrapping). Returns `seat` if nobody else is left.
func next_after(seat: int) -> int:
	for k in range(1, players + 1):
		var s := (seat - 1 + k) % players + 1
		if not out.has(s):
			return s
	return seat


## Active seats in the order they move after `seat` (seat itself first if active).
func order_from(seat: int) -> Array:
	var o: Array = []
	for k in players:
		var s := (seat - 1 + k) % players + 1
		if not out.has(s):
			o.append(s)
	return o


## The seat that moves after the current one (two players: the opponent).
func opponent() -> int:
	return next_after(current)


## Bank extra moves. Returns how many were actually added (the bank is capped).
func add_extra(n: int) -> int:
	var before := extra_moves
	extra_moves = mini(MAX_EXTRA, extra_moves + n)
	return extra_moves - before


## Called once after every completed placement.
## {"switched": bool, "previous": int, "used_extra": bool}
func advance() -> Dictionary:
	var prev := current
	if extra_moves > 0 and not out.has(current):
		extra_moves -= 1
		return {"switched": false, "previous": prev, "used_extra": true}
	_switch()
	return {"switched": true, "previous": prev, "used_extra": false}


## Used when a player has no legal placement (they pass) or is eliminated. Extra moves are lost.
func force_switch() -> int:
	var prev := current
	extra_moves = 0
	_switch()
	return prev


func eliminate(seat: int) -> void:
	out[seat] = true


func _switch() -> void:
	extra_moves = 0 if out.has(current) else extra_moves
	current = next_after(current)
	turn_count += 1


func to_dict() -> Dictionary:
	return {"current": current, "extra_moves": extra_moves, "turn_count": turn_count, "players": players,
		"out": out.keys()}


static func from_dict(d: Dictionary) -> TurnManager:
	var t := TurnManager.new(int(d.get("players", 2)))
	t.current = int(d.get("current", 1))
	t.extra_moves = int(d.get("extra_moves", 0))
	t.turn_count = int(d.get("turn_count", 1))
	for s in d.get("out", []):
		t.out[int(s)] = true
	return t
