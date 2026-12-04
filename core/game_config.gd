class_name GameConfig
extends RefCounted
## Everything that defines a match's rules. Pure data, no scene dependencies.
##
## CLASSIC / ADVANCED / BATTLE are the original two-player modes (fixed item pools, hidden items laid
## out once at the start). PARTY is the free-for-all for 2-8 players: boards up to 20x20, a
## configurable item pool and obstacle pool, and items/obstacles that keep spawning during the match.

enum Mode { CLASSIC, ADVANCED, BATTLE, PARTY }
enum Demon { MILD, WICKED, CHAOS }
enum Items { FEW, NORMAL, LOTS }
## How a match that fills up without a line ends: a shared draw, or ranked by longest line, then
## most symbols on the board (a tie at the top is still a shared draw).
enum Tiebreak { SHARED, RANKED }

const BASE_DENSITY := {Mode.ADVANCED: 0.15, Mode.BATTLE: 0.22}
const DENSITY_MULT := {Items.FEW: 0.6, Items.NORMAL: 1.0, Items.LOTS: 1.5}
const MAX_ENERGY := 5
const MIN_PLAYERS := 2
const MAX_PLAYERS := 8
const MIN_SIZE := 3
const MAX_SIZE := 20
## Recommended board side for each player count (the host may pick any valid size).
const RECOMMENDED_SIZE := {2: 7, 3: 7, 4: 10, 5: 10, 6: 14, 7: 14, 8: 20}

var mode: int = Mode.CLASSIC
var board_size: int = 3
var win_length: int = 3
var items_level: int = Items.NORMAL
var demon_level: int = Demon.WICKED
var hp_enabled: bool = false
var energy_enabled: bool = false
var max_hp: int = 5
var items_enabled: bool = true   # false = no hidden items at all
var seed_value: int = 0   # 0 = pick a fresh random seed for every match
# ---- PARTY only
var players: int = 2
var item_pool: Dictionary = {}       # item id -> {"on", "w", "min", "max", "cap", "rarity", "cd"}
var obstacle_pool: Dictionary = {}   # Obstacles.Kind -> {"on", "w", "min", "max", "cap", "timer"}
var item_density: float = 0.10       # share of open empty cells holding a hidden item
var item_cap: int = 0                # most hidden items at once (0 = automatic)
var obstacles_enabled: bool = false
var obstacle_density: float = 0.05
var obstacle_cap: int = 0            # most obstacles at once (0 = automatic)
var tiebreak: int = Tiebreak.SHARED


func _init() -> void:
	item_pool = default_item_pool()
	obstacle_pool = default_obstacle_pool()


static func classic() -> GameConfig:
	return GameConfig.new()


static func advanced(size: int, win: int) -> GameConfig:
	var c := GameConfig.new()
	c.mode = Mode.ADVANCED
	c.board_size = size
	c.win_length = win
	return c


static func battle(size: int, win: int, hp: bool = true, energy: bool = true) -> GameConfig:
	var c := advanced(size, win)
	c.mode = Mode.BATTLE
	c.hp_enabled = hp
	c.energy_enabled = energy
	return c


## A free-for-all for `n` players on the recommended board.
static func party(n: int, size: int = 0, win: int = 0) -> GameConfig:
	var c := GameConfig.new()
	c.mode = Mode.PARTY
	c.players = n
	c.board_size = size if size > 0 else recommended_size(n)
	c.win_length = win if win > 0 else recommended_win(c.board_size)
	c.tiebreak = Tiebreak.RANKED if n > 2 else Tiebreak.SHARED
	return c


static func recommended_size(n: int) -> int:
	return int(RECOMMENDED_SIZE.get(clampi(n, MIN_PLAYERS, MAX_PLAYERS), 7))


static func recommended_win(size: int) -> int:
	if size <= 3:
		return 3
	return 4 if size <= 7 else 5


static func default_item_pool() -> Dictionary:
	var d := {}
	for id in ItemRegistry.pool_ids():
		d[id] = ItemRegistry.get_def(id).spawn_defaults()
	return d


static func default_obstacle_pool() -> Dictionary:
	var d := {}
	for k in Obstacles.kinds():
		var o: Dictionary = Obstacles.DEFS[k]
		d[k] = {"on": true, "w": int(o["weight"]), "min": int(o["min"]), "max": int(o["max"]),
			"cap": int(o["cap"]), "timer": int(o["timer"])}
	return d


func is_party() -> bool:
	return mode == Mode.PARTY


func uses_items() -> bool:
	return mode != Mode.CLASSIC


## Items the Party spawner may use (enabled, positive weight), ascending ids.
func enabled_items() -> Array:
	var out: Array = []
	for id in ItemRegistry.pool_ids():
		var e: Dictionary = item_pool.get(id, {})
		if bool(e.get("on", false)) and int(e.get("w", 0)) > 0:
			out.append(id)
	return out


func enabled_obstacles() -> Array:
	var out: Array = []
	if not obstacles_enabled:
		return out
	for k in Obstacles.kinds():
		var e: Dictionary = obstacle_pool.get(k, {})
		if bool(e.get("on", false)) and int(e.get("w", 0)) > 0:
			out.append(k)
	return out


## Empty string when valid, otherwise a human-readable problem.
func validate() -> String:
	if mode == Mode.CLASSIC:
		if board_size != 3 or win_length != 3:
			return "Classic mode is always 3x3 with 3 in a row."
		if players != 2:
			return "Classic mode is for two players."
		return ""
	if mode == Mode.PARTY:
		return _validate_party()
	if players != 2:
		return "This mode is for two players."
	if board_size < 4 or board_size > 7:
		return "Board size must be between 4 and 7."
	if win_length < 3 or win_length > 5:
		return "Win length must be 3, 4 or 5."
	if win_length > board_size:
		return "Win length cannot be larger than the board."
	if max_hp < 1:
		return "Health must be at least 1."
	return ""


func _validate_party() -> String:
	if players < MIN_PLAYERS or players > MAX_PLAYERS:
		return "Players must be between 2 and 8."
	if board_size < MIN_SIZE or board_size > MAX_SIZE:
		return "Board size must be between 3 and 20."
	if win_length < 3 or win_length > 5:
		return "Win length must be 3, 4 or 5."
	if win_length > board_size:
		return "Win length cannot be larger than the board."
	if board_size * board_size < players * (win_length + 1):
		return "The board is too small for %d players. Try %dx%d." % [players, recommended_size(players), recommended_size(players)]
	if max_hp < 1 or max_hp > 20:
		return "Health must be between 1 and 20."
	if item_density < 0.0 or item_density > 0.5:
		return "Item density must be between 0% and 50%."
	if obstacle_density < 0.0 or obstacle_density > 0.3:
		return "Obstacle density must be between 0% and 30%."
	if item_cap < 0 or obstacle_cap < 0:
		return "Limits cannot be negative."
	for id in item_pool:
		var err := _validate_entry(item_pool[id], ItemTypes.name_of(int(id)))
		if err != "":
			return err
		var e: Dictionary = item_pool[id]
		if int(e.get("rarity", 0)) not in ItemDef.RARITY_MULT or int(e.get("cd", 0)) < 0 or int(e.get("cd", 0)) > 10:
			return "%s: bad rarity or cooldown." % ItemTypes.name_of(int(id))
	for k in obstacle_pool:
		var err := _validate_entry(obstacle_pool[k], Obstacles.name_of(int(k)))
		if err != "":
			return err
		if int(obstacle_pool[k].get("timer", 0)) < 0 or int(obstacle_pool[k].get("timer", 0)) > 20:
			return "%s: bad lifetime." % Obstacles.name_of(int(k))
	if items_enabled and enabled_items().is_empty():
		return "Turn on at least one item (or switch items off)."
	if obstacles_enabled and enabled_obstacles().is_empty():
		return "Turn on at least one obstacle (or switch obstacles off)."
	return ""


func _validate_entry(e: Dictionary, label: String) -> String:
	if int(e.get("w", 0)) < 0 or int(e.get("w", 0)) > 100:
		return "%s: weight must be 0-100." % label
	if int(e.get("min", 0)) < 0 or int(e.get("max", 0)) > 30 or int(e.get("min", 0)) > int(e.get("max", 0)):
		return "%s: spawn interval must be 0-30 rounds, min <= max." % label
	if int(e.get("cap", 0)) < 0 or int(e.get("cap", 0)) > 50:
		return "%s: limit must be 0-50." % label
	return ""


func cell_count() -> int:
	return board_size * board_size


## How many hidden items a match of an ORIGINAL mode contains (Party uses the spawner).
func item_count() -> int:
	if not uses_items() or not items_enabled or mode == Mode.PARTY:
		return 0
	var raw := float(cell_count()) * float(BASE_DENSITY[mode]) * float(DENSITY_MULT[items_level])
	return clampi(int(round(raw)), 1, maxi(1, cell_count() / 3))


## Party: most hidden items at once.
func item_limit() -> int:
	return item_cap if item_cap > 0 else maxi(2, cell_count() / 8)


## Party: most obstacles at once.
func obstacle_limit() -> int:
	return obstacle_cap if obstacle_cap > 0 else maxi(1, cell_count() / 12)


func to_dict() -> Dictionary:
	return {
		"mode": mode, "board_size": board_size, "win_length": win_length,
		"items_level": items_level, "demon_level": demon_level,
		"hp_enabled": hp_enabled, "energy_enabled": energy_enabled,
		"max_hp": max_hp, "seed_value": seed_value, "items_enabled": items_enabled,
		"players": players, "item_pool": _pool_out(item_pool), "obstacle_pool": _pool_out(obstacle_pool),
		"item_density": item_density, "item_cap": item_cap, "obstacles_enabled": obstacles_enabled,
		"obstacle_density": obstacle_density, "obstacle_cap": obstacle_cap, "tiebreak": tiebreak,
	}


static func from_dict(d: Dictionary) -> GameConfig:
	var c := GameConfig.new()
	c.mode = clampi(int(d.get("mode", Mode.CLASSIC)), Mode.CLASSIC, Mode.PARTY)
	c.board_size = int(d.get("board_size", 3))
	c.win_length = int(d.get("win_length", 3))
	c.items_level = int(d.get("items_level", Items.NORMAL))
	c.demon_level = int(d.get("demon_level", Demon.WICKED))
	c.hp_enabled = bool(d.get("hp_enabled", false))
	c.energy_enabled = bool(d.get("energy_enabled", false))
	c.max_hp = int(d.get("max_hp", 5))
	c.seed_value = int(d.get("seed_value", 0))
	c.items_enabled = bool(d.get("items_enabled", true))
	c.players = int(d.get("players", 2))
	c.item_pool = _pool_in(d.get("item_pool", {}), c.item_pool, ["on", "w", "min", "max", "cap", "rarity", "cd"])
	c.obstacle_pool = _pool_in(d.get("obstacle_pool", {}), c.obstacle_pool, ["on", "w", "min", "max", "cap", "timer"])
	c.item_density = float(d.get("item_density", 0.10))
	c.item_cap = int(d.get("item_cap", 0))
	c.obstacles_enabled = bool(d.get("obstacles_enabled", false))
	c.obstacle_density = float(d.get("obstacle_density", 0.05))
	c.obstacle_cap = int(d.get("obstacle_cap", 0))
	c.tiebreak = clampi(int(d.get("tiebreak", Tiebreak.SHARED)), Tiebreak.SHARED, Tiebreak.RANKED)
	return c


static func _pool_out(pool: Dictionary) -> Dictionary:
	var out := {}
	for k in pool:
		out[str(k)] = pool[k].duplicate()
	return out


## Read a pool from JSON-ish data: unknown kinds are ignored, missing ones keep their defaults,
## and every field is coerced to its type (so a hand-edited preset cannot smuggle in odd values).
static func _pool_in(src, defaults: Dictionary, keys: Array) -> Dictionary:
	var out := {}
	for k in defaults:
		out[k] = defaults[k].duplicate()
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for raw_k in src:
		var k := int(raw_k)
		if not out.has(k) or typeof(src[raw_k]) != TYPE_DICTIONARY:
			continue
		for f in keys:
			if src[raw_k].has(f):
				out[k][f] = bool(src[raw_k][f]) if f == "on" else int(src[raw_k][f])
	return out
