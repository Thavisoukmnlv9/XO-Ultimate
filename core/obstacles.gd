class_name Obstacles
extends RefCounted
## Obstacle catalogue and rules. Obstacles live on the board (Board.cell_kind / cell_timer / zone),
## except the Trap, which is hidden under a cell like an item (it is ItemTypes.Item.TRAP in the
## secret map) and never shown until someone steps on it.
##
## | Obstacle         | Kind      | Can place? | Lines              | Occupied cells / shields                 |
## |------------------|-----------|------------|--------------------|------------------------------------------|
## | Locked Cell      | permanent | no         | breaks them        | only spawns on empty cells               |
## | Temporary Block  | temporary | no         | breaks them        | vanishes after its rounds                |
## | Poison Cell      | permanent | yes        | counts while alive | symbol crumbles after 2 of its owner's   |
## |                  |           |            |                    | turns; a shield absorbs it instead       |
## | Black Hole       | temporary | no         | breaks them        | each round destroys one adjacent symbol  |
## |                  |           |            |                    | (a shield absorbs it)                    |
## | Destruction Zone | temporary | yes        | counts until blast | 3x3, telegraphed; destroys every symbol  |
## |                  |           |            |                    | inside when its countdown ends           |
## | Trap Cell        | hidden    | yes        | never (the symbol  | the symbol placed on it is destroyed;    |
## |                  |           |            | is destroyed)      | no HP is lost; the trap is spent         |
## Environmental destruction (poison, black hole, zone) costs HP in Battle rules.

enum Kind { NONE, LOCKED, TEMP_BLOCK, POISON, BLACK_HOLE, ZONE, TRAP }

const POISON_TURNS := 2

## Defaults for the obstacle pool editor: weight, active cap, interval (rounds), lifetime (rounds).
const DEFS := {
	Kind.LOCKED: {"name": "Locked Cell", "short": "LOCK", "category": "permanent", "weight": 10, "cap": 6,
		"min": 3, "max": 6, "timer": 0, "desc": "Nobody can play here. Breaks lines."},
	Kind.TEMP_BLOCK: {"name": "Temporary Block", "short": "BLOCK", "category": "temporary", "weight": 10,
		"cap": 4, "min": 2, "max": 4, "timer": 3, "desc": "Blocks the cell for a few rounds."},
	Kind.POISON: {"name": "Poison Cell", "short": "POISON", "category": "permanent", "weight": 8, "cap": 4,
		"min": 3, "max": 6, "timer": 0, "desc": "A symbol placed here crumbles after 2 of its owner's turns."},
	Kind.BLACK_HOLE: {"name": "Black Hole", "short": "HOLE", "category": "temporary", "weight": 5, "cap": 2,
		"min": 4, "max": 8, "timer": 3, "desc": "Swallows one neighbouring symbol every round."},
	Kind.ZONE: {"name": "Destruction Zone", "short": "ZONE", "category": "temporary", "weight": 5, "cap": 1,
		"min": 5, "max": 9, "timer": 2, "desc": "A marked 3x3 area that explodes after 2 rounds."},
	Kind.TRAP: {"name": "Trap Cell", "short": "TRAP", "category": "hidden", "weight": 6, "cap": 4,
		"min": 3, "max": 6, "timer": 0, "desc": "Hidden. The symbol placed on it is destroyed."},
}


static func blocks(kind: int) -> bool:
	return kind == Kind.LOCKED or kind == Kind.TEMP_BLOCK or kind == Kind.BLACK_HOLE


static func kinds() -> Array:
	return [Kind.LOCKED, Kind.TEMP_BLOCK, Kind.POISON, Kind.BLACK_HOLE, Kind.ZONE, Kind.TRAP]


static func name_of(kind: int) -> String:
	return str(DEFS.get(kind, {}).get("name", "?"))


static func is_temporary(kind: int) -> bool:
	return str(DEFS.get(kind, {}).get("category", "")) == "temporary"


## Put a visible obstacle on the board. Zones cover the 3x3 around `cell`.
static func add(state: MatchState, kind: int, cell: int, timer: int, ev: Array) -> void:
	var b := state.board
	if kind == Kind.ZONE:
		var cells: Array = [cell] + b.neighbors8(cell)
		cells.sort()
		for c in cells:
			b.zone[c] = timer if b.zone[c] == 0 else mini(b.zone[c], timer)
		ev.append({"type": "zone_warning", "center": cell, "cells": cells, "rounds": timer})
		return
	b.cell_kind[cell] = kind
	b.cell_timer[cell] = timer
	if b.frozen_by[cell] != 0 and blocks(kind):
		b.frozen_by[cell] = 0
	if blocks(kind) and state.hidden.has(cell):
		# a blocking obstacle swallows whatever was hidden there (silently: nothing is revealed)
		state.hidden.erase(cell)
	ev.append({"type": "obstacle_added", "cell": cell, "kind": kind, "rounds": timer})


## How many obstacles of `kind` are on the board (zones count once per detonation group).
static func active_count(state: MatchState, kind: int) -> int:
	var b := state.board
	var n := 0
	if kind == Kind.ZONE:
		for i in b.count():
			if b.zone[i] > 0:
				n += 1
		return int(ceil(n / 9.0))
	if kind == Kind.TRAP:
		for c in state.hidden:
			if int(state.hidden[c]) == ItemTypes.Item.TRAP:
				n += 1
		return n
	for i in b.count():
		if b.cell_kind[i] == kind:
			n += 1
	return n


## A symbol of `p` was just placed on `cell`.
static func on_placed(state: MatchState, cell: int, p: int, ev: Array) -> void:
	var b := state.board
	if b.cell_kind[cell] == Kind.POISON and b.owner[cell] == p:
		b.cell_timer[cell] = POISON_TURNS
		ev.append({"type": "poisoned", "cell": cell, "player": p, "turns": POISON_TURNS})


## `seat`'s turn begins: their poisoned symbols count down and crumble.
static func on_turn_start(state: MatchState, seat: int, ev: Array) -> void:
	var b := state.board
	for i in b.count():
		if b.cell_kind[i] != Kind.POISON or b.owner[i] != seat or b.cell_timer[i] <= 0:
			continue
		b.cell_timer[i] -= 1
		if b.cell_timer[i] == 0:
			ev.append({"type": "poison_bite", "cell": i, "player": seat})
			Combat.destroy(state, i, 0, "poison", ev)


## A new round begins: black holes feed, temporary obstacles tick down, zones count down and blow.
static func tick_round(state: MatchState, ev: Array) -> void:
	var b := state.board
	for i in b.count():
		if b.cell_kind[i] == Kind.BLACK_HOLE:
			var prey: Array = []
			for n in b.neighbors8(i):
				if b.owner[n] != 0:
					prey.append(n)
			if not prey.is_empty():
				var c: int = prey[state.rng.randi_range(0, prey.size() - 1)]
				ev.append({"type": "black_hole_pull", "hole": i, "cell": c})
				Combat.destroy(state, c, 0, "black_hole", ev)
	for i in b.count():
		if is_temporary(b.cell_kind[i]) and b.cell_timer[i] > 0:
			b.cell_timer[i] -= 1
			if b.cell_timer[i] == 0:
				var k := b.cell_kind[i]
				b.cell_kind[i] = Kind.NONE
				ev.append({"type": "obstacle_removed", "cell": i, "kind": k})
	var blast: Array = []
	for i in b.count():
		if b.zone[i] > 0:
			b.zone[i] -= 1
			if b.zone[i] == 0:
				blast.append(i)
	if not blast.is_empty():
		ev.append({"type": "zone_blast", "cells": blast})
		for c in blast:
			Combat.destroy(state, c, 0, "zone", ev)
