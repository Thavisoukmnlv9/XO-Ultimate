class_name MatchState
extends RefCounted
## All the state of one match. `hidden`, `rng` and `spawn` are private: nothing outside core/ should
## read them. Presentation, AI and the network get a redacted snapshot from PublicView instead.

enum Status { PLAYING, WON, DRAW }

var config: GameConfig
var board: Board
var turn: TurnManager = TurnManager.new()
var hidden: Dictionary = {}          # cell -> ItemTypes.Item   (PRIVATE, only empty cells; traps too)
var inventories: Dictionary = {1: [], 2: []}
var hp: Dictionary = {1: 0, 2: 0}
var energy: Dictionary = {1: 0, 2: 0}
var cooldowns: Dictionary = {}       # seat -> {item id: own turns left}
var item_used: bool = false          # one inventory item per move
var status: int = Status.PLAYING
var winner: int = 0
var win_cells: Array = []
var end_reason: String = ""
var action_count: int = 0
var round_no: int = 1                  # Party: +1 each time seat order wraps around
var spawn: Dictionary = {}           # PRIVATE Party spawn timers {"i": {id: round}, "o": {kind: round}}
var elim_order: Array = []           # seats in the order they were knocked out
var ranking: Array = []              # final standings, best first (filled when the match ends)
var draw_seats: Array = []           # seats sharing a draw
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var seed_used: int = 0


static func new_match(cfg: GameConfig) -> MatchState:
	var s := MatchState.new()
	s.config = cfg
	s.board = Board.new(cfg.board_size)
	s.turn = TurnManager.new(cfg.players)
	if cfg.seed_value != 0:
		s.rng.seed = cfg.seed_value
	else:
		s.rng.randomize()
	s.seed_used = s.rng.seed
	s._init_seats()
	if cfg.is_party():
		SpawnDirector.initial(s)
	else:
		s.hidden = ItemGenerator.generate(cfg, s.rng)
	return s


func _init_seats() -> void:
	inventories = {}
	hp = {}
	energy = {}
	cooldowns = {}
	for p in seats():
		inventories[p] = []
		hp[p] = config.max_hp
		energy[p] = 1 if config.energy_enabled and p == 1 else 0
		cooldowns[p] = {}


func players() -> int:
	return turn.players


func seats() -> Array:
	var a: Array = []
	for p in range(1, turn.players + 1):
		a.append(p)
	return a


func is_out(seat: int) -> bool:
	return turn.out.has(seat)


func is_over() -> bool:
	return status != Status.PLAYING


func to_dict() -> Dictionary:
	var hid: Array = []
	for k in hidden:
		hid.append([int(k), int(hidden[k])])
	var inv := {}
	var hp_ := {}
	var en := {}
	var cd := {}
	for p in seats():
		inv[str(p)] = inventories[p].duplicate()
		hp_[str(p)] = hp[p]
		en[str(p)] = energy[p]
		var c := {}
		for k in cooldowns.get(p, {}):
			c[str(k)] = cooldowns[p][k]
		cd[str(p)] = c
	return {
		"v": 2, "config": config.to_dict(), "board": board.to_dict(), "turn": turn.to_dict(),
		"hidden": hid, "inv": inv, "hp": hp_, "en": en, "cd": cd,
		"item_used": item_used, "status": status, "winner": winner, "win_cells": win_cells.duplicate(),
		"end_reason": end_reason, "action_count": action_count, "round": round_no,
		"spawn": _spawn_out(), "elim_order": elim_order.duplicate(), "ranking": ranking.duplicate(),
		"draw_seats": draw_seats.duplicate(),
		"rng_seed": str(rng.seed), "rng_state": str(rng.state), "seed_used": str(seed_used),
	}


static func from_dict(d: Dictionary) -> MatchState:
	var s := MatchState.new()
	s.config = GameConfig.from_dict(d["config"])
	s.board = Board.from_dict(d["board"])
	s.turn = TurnManager.from_dict(d["turn"])
	s.turn.players = s.config.players
	s.hidden = {}
	for pair in d["hidden"]:
		s.hidden[int(pair[0])] = int(pair[1])
	if d.has("inv1"):   # saved before N players existed
		s.inventories = {1: _ints(d["inv1"]), 2: _ints(d["inv2"])}
		s.hp = {1: int(d["hp1"]), 2: int(d["hp2"])}
		s.energy = {1: int(d["en1"]), 2: int(d["en2"])}
		s.cooldowns = {1: {}, 2: {}}
	else:
		s.inventories = {}
		s.hp = {}
		s.energy = {}
		s.cooldowns = {}
		for p in s.seats():
			s.inventories[p] = _ints(d["inv"].get(str(p), []))
			s.hp[p] = int(d["hp"].get(str(p), 0))
			s.energy[p] = int(d["en"].get(str(p), 0))
			var c := {}
			var src: Dictionary = d.get("cd", {}).get(str(p), {})
			for k in src:
				c[int(k)] = int(src[k])
			s.cooldowns[p] = c
	s.item_used = bool(d["item_used"])
	s.status = int(d["status"])
	s.winner = int(d["winner"])
	s.win_cells = _ints(d["win_cells"])
	s.end_reason = str(d["end_reason"])
	s.action_count = int(d["action_count"])
	s.round_no = int(d.get("round", 1))
	s.spawn = _spawn_in(d.get("spawn", {}))
	s.elim_order = _ints(d.get("elim_order", []))
	s.ranking = _ints(d.get("ranking", []))
	s.draw_seats = _ints(d.get("draw_seats", []))
	s.rng.seed = int(d["rng_seed"])
	s.rng.state = int(d["rng_state"])
	s.seed_used = int(d["seed_used"])
	return s


func _spawn_out() -> Dictionary:
	var out := {}
	for group in spawn:
		var g := {}
		for k in spawn[group]:
			g[str(k)] = spawn[group][k]
		out[group] = g
	return out


static func _spawn_in(d) -> Dictionary:
	var out := {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for group in d:
		var g := {}
		for k in d[group]:
			g[int(k)] = int(d[group][k])
		out[str(group)] = g
	return out


static func _ints(a: Array) -> Array:
	var out: Array = []
	for v in a:
		out.append(int(v))
	return out
