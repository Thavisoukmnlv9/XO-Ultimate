class_name GameConfig
extends RefCounted
## Everything that defines a match's rules. Pure data, no scene dependencies.

enum Mode { CLASSIC, ADVANCED, BATTLE }
enum Demon { MILD, WICKED, CHAOS }
enum Items { FEW, NORMAL, LOTS }

const BASE_DENSITY := {Mode.ADVANCED: 0.15, Mode.BATTLE: 0.22}
const DENSITY_MULT := {Items.FEW: 0.6, Items.NORMAL: 1.0, Items.LOTS: 1.5}
const MAX_ENERGY := 5

var mode: int = Mode.CLASSIC
var board_size: int = 3
var win_length: int = 3
var items_level: int = Items.NORMAL
var demon_level: int = Demon.WICKED
var hp_enabled: bool = false
var energy_enabled: bool = false
var max_hp: int = 5
var seed_value: int = 0   # 0 = pick a fresh random seed for every match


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


func uses_items() -> bool:
	return mode != Mode.CLASSIC


## Empty string when valid, otherwise a human-readable problem.
func validate() -> String:
	if mode == Mode.CLASSIC:
		if board_size != 3 or win_length != 3:
			return "Classic mode is always 3x3 with 3 in a row."
		return ""
	if board_size < 4 or board_size > 7:
		return "Board size must be between 4 and 7."
	if win_length < 3 or win_length > 5:
		return "Win length must be 3, 4 or 5."
	if win_length > board_size:
		return "Win length cannot be larger than the board."
	if max_hp < 1:
		return "Health must be at least 1."
	return ""


func cell_count() -> int:
	return board_size * board_size


## How many hidden items a match of this config contains.
func item_count() -> int:
	if not uses_items():
		return 0
	var raw := float(cell_count()) * float(BASE_DENSITY[mode]) * float(DENSITY_MULT[items_level])
	return clampi(int(round(raw)), 1, maxi(1, cell_count() / 3))


func to_dict() -> Dictionary:
	return {
		"mode": mode, "board_size": board_size, "win_length": win_length,
		"items_level": items_level, "demon_level": demon_level,
		"hp_enabled": hp_enabled, "energy_enabled": energy_enabled,
		"max_hp": max_hp, "seed_value": seed_value,
	}


static func from_dict(d: Dictionary) -> GameConfig:
	var c := GameConfig.new()
	c.mode = int(d.get("mode", Mode.CLASSIC))
	c.board_size = int(d.get("board_size", 3))
	c.win_length = int(d.get("win_length", 3))
	c.items_level = int(d.get("items_level", Items.NORMAL))
	c.demon_level = int(d.get("demon_level", Demon.WICKED))
	c.hp_enabled = bool(d.get("hp_enabled", false))
	c.energy_enabled = bool(d.get("energy_enabled", false))
	c.max_hp = int(d.get("max_hp", 5))
	c.seed_value = int(d.get("seed_value", 0))
	return c
