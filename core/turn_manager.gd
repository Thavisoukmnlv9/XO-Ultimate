class_name TurnManager
extends RefCounted
## Whose move it is, and how many banked extra moves they have.
## The ONLY place a turn can change hands, so extra turns can never skip or duplicate a turn.

const MAX_EXTRA := 3

var current: int = 1
var extra_moves: int = 0
var turn_count: int = 1   # increments every time the turn passes to the other player


func opponent() -> int:
	return 3 - current


## Bank extra moves. Returns how many were actually added (the bank is capped).
func add_extra(n: int) -> int:
	var before := extra_moves
	extra_moves = mini(MAX_EXTRA, extra_moves + n)
	return extra_moves - before


## Called once after every completed placement.
## {"switched": bool, "previous": int, "used_extra": bool}
func advance() -> Dictionary:
	var prev := current
	if extra_moves > 0:
		extra_moves -= 1
		return {"switched": false, "previous": prev, "used_extra": true}
	_switch()
	return {"switched": true, "previous": prev, "used_extra": false}


## Used when a player has no legal placement (they pass). Their extra moves are forfeited.
func force_switch() -> int:
	var prev := current
	extra_moves = 0
	_switch()
	return prev


func _switch() -> void:
	current = 3 - current
	turn_count += 1


func to_dict() -> Dictionary:
	return {"current": current, "extra_moves": extra_moves, "turn_count": turn_count}


static func from_dict(d: Dictionary) -> TurnManager:
	var t := TurnManager.new()
	t.current = int(d.get("current", 1))
	t.extra_moves = int(d.get("extra_moves", 0))
	t.turn_count = int(d.get("turn_count", 1))
	return t
