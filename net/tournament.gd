class_name Tournament
extends RefCounted
## Single-elimination bracket for 3 to 8 entrants. Pure logic, owned by the host.
##
## * The bracket is the next power of two; the top seeds get byes in round one.
## * Matches are played one at a time; `current()` is the next match to play.
## * In each match side "a" plays X and moves first, side "b" plays O. A drawn match is replayed with
##   the sides swapped; after MAX_DRAWS draws in a row the host's RNG decides and says so.
## * An entrant who leaves is withdrawn: their pending matches become walkovers.

const MAX_DRAWS := 3

var entrants: Array = []      # [{"mid": int, "name": String, "avatar": int}], index = entrant id
var rounds: Array = []        # rounds[r] = [{"a": id|-1, "b": id|-1, "winner": id|-1, "draws": int, "swap": bool, "note": String}]
var withdrawn: Dictionary = {}
var playing: Dictionary = {}  # the match begin() handed out, until report() settles it
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(people: Array, seed_value: int = 0) -> Tournament:
	var t := Tournament.new()
	if seed_value != 0:
		t.rng.seed = seed_value
	else:
		t.rng.randomize()
	var order := ItemGenerator.shuffled(people, t.rng)
	for p in order:
		t.entrants.append({"mid": int(p["mid"]), "name": str(p["name"]), "avatar": int(p.get("avatar", 0))})
	var n := t.entrants.size()
	var size := 1
	while size < n:
		size *= 2
	# Seed pairs 1 v size, 2 v size-1, ... so byes (seeds > n) go to the top seeds.
	var first: Array = []
	for i in size / 2:
		var a := i
		var b := size - 1 - i
		first.append(_match(a if a < n else -1, b if b < n else -1))
	t.rounds.append(first)
	var count := size / 4
	while count >= 1:
		var r: Array = []
		for i in count:
			r.append(_match(-1, -1))
		t.rounds.append(r)
		count /= 2
	for i in first.size():
		var m: Dictionary = first[i]
		if m["b"] == -1:
			t._decide(0, i, m["a"], "BYE")
	return t


static func _match(a: int, b: int) -> Dictionary:
	return {"a": a, "b": b, "winner": -1, "draws": 0, "swap": false, "note": ""}


static func valid_size(n: int) -> bool:
	return n >= NetProtocol.MIN_TOURNAMENT and n <= NetProtocol.MAX_CAPACITY


func is_over() -> bool:
	return champion() >= 0


func champion() -> int:
	if rounds.is_empty():
		return -1
	var fin: Dictionary = rounds[rounds.size() - 1][0]
	if str(fin["note"]) == "BOTH LEFT":
		return -1   # nobody was left to crown
	return int(fin["winner"])



func index_of_mid(mid: int) -> int:
	for i in entrants.size():
		if int(entrants[i]["mid"]) == mid:
			return i
	return -1


## The next match to play: {"round", "index", "x": entrant id, "o": entrant id}, or {} if none.
## Walkovers against withdrawn entrants are settled on the way.
func current() -> Dictionary:
	for r in rounds.size():
		for i in rounds[r].size():
			var m: Dictionary = rounds[r][i]
			if m["winner"] != -1 or m["a"] == -1 or m["b"] == -1:
				continue
			var wa: bool = withdrawn.has(m["a"])
			var wb: bool = withdrawn.has(m["b"])
			if wa or wb:
				# Both gone: one of them is carried forward only to give the next opponent a walkover.
				var w: int = m["b"] if wa and not wb else m["a"]
				_decide(r, i, w, "BOTH LEFT" if wa and wb else "WALKOVER")
				return current()
			var x: int = m["b"] if m["swap"] else m["a"]
			var o: int = m["a"] if m["swap"] else m["b"]
			return {"round": r, "index": i, "x": x, "o": o}
	return {}


## Start the next match: returns current() and remembers it, so report() settles exactly that
## match even if entrants withdraw while it is played.
func begin() -> Dictionary:
	playing = current()
	return playing


## Report the result of the match begin() returned (or current()). winner_seat: 1 = X won,
## 2 = O won, 0 = draw. Returns {"decided": bool, "winner": entrant id, "note": String}
func report(winner_seat: int) -> Dictionary:
	var cur := playing if not playing.is_empty() else current()
	playing = {}
	if cur.is_empty() or int(rounds[cur["round"]][cur["index"]]["winner"]) != -1:
		return {"decided": false, "winner": -1, "note": ""}
	var m: Dictionary = rounds[cur["round"]][cur["index"]]
	if winner_seat == 1 or winner_seat == 2:
		var w: int = cur["x"] if winner_seat == 1 else cur["o"]
		_decide(cur["round"], cur["index"], w, "")
		return {"decided": true, "winner": w, "note": ""}
	m["draws"] = int(m["draws"]) + 1
	if int(m["draws"]) >= MAX_DRAWS:
		var pick: int = m["a"] if rng.randi_range(0, 1) == 0 else m["b"]
		_decide(cur["round"], cur["index"], pick, "COIN TOSS")
		return {"decided": true, "winner": pick, "note": "COIN TOSS"}
	m["swap"] = not m["swap"]
	return {"decided": false, "winner": -1, "note": "REPLAY"}


func withdraw_mid(mid: int) -> void:
	var i := index_of_mid(mid)
	if i >= 0:
		withdrawn[i] = true


func _decide(r: int, i: int, winner: int, note: String) -> void:
	var m: Dictionary = rounds[r][i]
	m["winner"] = winner
	m["note"] = note
	if r + 1 < rounds.size():
		var nxt: Dictionary = rounds[r + 1][i / 2]
		if i % 2 == 0:
			nxt["a"] = winner
		else:
			nxt["b"] = winner


func round_name(r: int) -> String:
	var left := rounds.size() - r
	match left:
		1: return "FINAL"
		2: return "SEMI-FINAL"
		3: return "QUARTER-FINAL"
	return "ROUND %d" % (r + 1)


## Public description for clients (no RNG).
func to_public() -> Dictionary:
	return {"entrants": entrants.duplicate(true), "rounds": rounds.duplicate(true), "withdrawn": withdrawn.keys()}


static func from_public(d: Dictionary) -> Tournament:
	var t := Tournament.new()
	t.entrants = d.get("entrants", []).duplicate(true)
	t.rounds = d.get("rounds", []).duplicate(true)
	for k in d.get("withdrawn", []):
		t.withdrawn[int(k)] = true
	return t
