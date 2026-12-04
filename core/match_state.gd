class_name MatchState
extends RefCounted
## All the state of one match. `hidden` is private: nothing outside core/ should read it.
## Presentation and AI get a redacted snapshot from PublicView instead.

enum Status { PLAYING, WON, DRAW }

var config: GameConfig
var board: Board
var turn: TurnManager = TurnManager.new()
var hidden: Dictionary = {}          # cell -> ItemTypes.Item   (PRIVATE, only empty cells)
var inventories: Dictionary = {1: [], 2: []}
var hp: Dictionary = {1: 0, 2: 0}
var energy: Dictionary = {1: 0, 2: 0}
var item_used: bool = false          # one inventory item per move
var status: int = Status.PLAYING
var winner: int = 0
var win_cells: Array = []
var end_reason: String = ""
var action_count: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var seed_used: int = 0


static func new_match(cfg: GameConfig) -> MatchState:
	var s := MatchState.new()
	s.config = cfg
	s.board = Board.new(cfg.board_size)
	if cfg.seed_value != 0:
		s.rng.seed = cfg.seed_value
	else:
		s.rng.randomize()
	s.seed_used = s.rng.seed
	s.hidden = ItemGenerator.generate(cfg, s.rng)
	s.hp = {1: cfg.max_hp, 2: cfg.max_hp}
	s.energy = {1: 1 if cfg.energy_enabled else 0, 2: 0}
	return s


func is_over() -> bool:
	return status != Status.PLAYING


func to_dict() -> Dictionary:
	var hid: Array = []
	for k in hidden:
		hid.append([int(k), int(hidden[k])])
	return {
		"config": config.to_dict(), "board": board.to_dict(), "turn": turn.to_dict(),
		"hidden": hid,
		"inv1": inventories[1].duplicate(), "inv2": inventories[2].duplicate(),
		"hp1": hp[1], "hp2": hp[2], "en1": energy[1], "en2": energy[2],
		"item_used": item_used, "status": status, "winner": winner, "win_cells": win_cells.duplicate(),
		"end_reason": end_reason, "action_count": action_count,
		"rng_seed": str(rng.seed), "rng_state": str(rng.state), "seed_used": str(seed_used),
	}


static func from_dict(d: Dictionary) -> MatchState:
	var s := MatchState.new()
	s.config = GameConfig.from_dict(d["config"])
	s.board = Board.from_dict(d["board"])
	s.turn = TurnManager.from_dict(d["turn"])
	s.hidden = {}
	for pair in d["hidden"]:
		s.hidden[int(pair[0])] = int(pair[1])
	s.inventories = {1: _ints(d["inv1"]), 2: _ints(d["inv2"])}
	s.hp = {1: int(d["hp1"]), 2: int(d["hp2"])}
	s.energy = {1: int(d["en1"]), 2: int(d["en2"])}
	s.item_used = bool(d["item_used"])
	s.status = int(d["status"])
	s.winner = int(d["winner"])
	s.win_cells = _ints(d["win_cells"])
	s.end_reason = str(d["end_reason"])
	s.action_count = int(d["action_count"])
	s.rng.seed = int(d["rng_seed"])
	s.rng.state = int(d["rng_state"])
	s.seed_used = int(d["seed_used"])
	return s


static func _ints(a: Array) -> Array:
	var out: Array = []
	for v in a:
		out.append(int(v))
	return out
