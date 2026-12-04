extends RefCounted
## Tiny assertion helper. Suites `extends "res://tests/test_case.gd"` and define test_* methods.

var checks: int = 0
var fails: Array = []
var _current: String = ""


func check(cond: bool, msg: String = "") -> void:
	checks += 1
	if not cond:
		fails.append("%s: %s" % [_current, msg])


func eq(actual, expected, msg: String = "") -> void:
	checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		fails.append("%s: %s (expected %s, got %s)" % [_current, msg, str(expected), str(actual)])


func ctrl(cfg: GameConfig, seed_value: int = 7) -> GameController:
	cfg.seed_value = seed_value
	var c := GameController.new(cfg)
	c.state.hidden.clear()   # tests place their own items
	return c


## Put a hidden item on a cell for the test.
func plant(c: GameController, cell: int, item: int) -> void:
	c.state.hidden[cell] = item


## Play a list of cells, alternating players, asserting every move is legal.
func play(c: GameController, cells: Array) -> void:
	for cell in cells:
		var r := c.place(cell)
		check(r["ok"], "move %d should be legal: %s" % [cell, r["error"]])


func has_event(events: Array, type: String) -> bool:
	for e in events:
		if e["type"] == type:
			return true
	return false


func count_events(events: Array, type: String) -> int:
	var n := 0
	for e in events:
		if e["type"] == type:
			n += 1
	return n
