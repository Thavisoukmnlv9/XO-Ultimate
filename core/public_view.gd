class_name PublicView
extends RefCounted
## Redacted snapshot of a match for the UI, the AI and logs. It deliberately contains NO
## information about unrevealed items: not their positions, not even how many remain.


static func from_state(s: MatchState) -> Dictionary:
	var b := s.board
	return {
		"size": b.size,
		"win_length": s.config.win_length,
		"mode": s.config.mode,
		"hp_enabled": s.config.hp_enabled,
		"energy_enabled": s.config.energy_enabled,
		"owner": Array(b.owner),
		"shield": Array(b.shield),
		"frozen_for": Array(b.frozen_for),
		"current": s.turn.current,
		"extra_moves": s.turn.extra_moves,
		"turn_count": s.turn.turn_count,
		"inventories": {1: s.inventories[1].duplicate(), 2: s.inventories[2].duplicate()},
		"hp": {1: s.hp[1], 2: s.hp[2]},
		"energy": {1: s.energy[1], 2: s.energy[2]},
		"item_used": s.item_used,
		"status": s.status,
		"winner": s.winner,
		"win_cells": s.win_cells.duplicate(),
	}


static func board_of(view: Dictionary) -> Board:
	var b := Board.new(int(view["size"]))
	for i in b.count():
		b.owner[i] = int(view["owner"][i])
		b.shield[i] = int(view["shield"][i])
		b.frozen_for[i] = int(view["frozen_for"][i])
	return b
