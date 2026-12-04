class_name PublicView
extends RefCounted
## Redacted snapshot of a match for the UI, the AI, logs and the network. It deliberately contains
## NO information about unrevealed items or traps: not their positions, not even how many remain,
## and nothing about when the next ones will spawn.


static func from_state(s: MatchState) -> Dictionary:
	var b := s.board
	var inv := {}
	var hp := {}
	var en := {}
	var cd := {}
	for p in s.seats():
		inv[p] = s.inventories[p].duplicate()
		hp[p] = s.hp[p]
		en[p] = s.energy[p]
		cd[p] = s.cooldowns.get(p, {}).duplicate()
	return {
		"size": b.size,
		"win_length": s.config.win_length,
		"mode": s.config.mode,
		"players": s.players(),
		"hp_enabled": s.config.hp_enabled,
		"energy_enabled": s.config.energy_enabled,
		"owner": Array(b.owner),
		"shield": Array(b.shield),
		"frozen_by": Array(b.frozen_by),
		"cell_kind": Array(b.cell_kind),
		"cell_timer": Array(b.cell_timer),
		"zone": Array(b.zone),
		"current": s.turn.current,
		"extra_moves": s.turn.extra_moves,
		"turn_count": s.turn.turn_count,
		"round": s.round_no,
		"out": s.turn.out.keys(),
		"inventories": inv,
		"hp": hp,
		"energy": en,
		"cooldowns": cd,
		"item_used": s.item_used,
		"status": s.status,
		"winner": s.winner,
		"win_cells": s.win_cells.duplicate(),
		"ranking": s.ranking.duplicate(),
		"draw_seats": s.draw_seats.duplicate(),
	}


static func board_of(view: Dictionary) -> Board:
	var b := Board.new(int(view["size"]))
	var n := b.count()
	for i in n:
		b.owner[i] = int(view["owner"][i])
		b.shield[i] = int(view["shield"][i])
		b.frozen_by[i] = int(view["frozen_by"][i])
	for key in ["cell_kind", "cell_timer", "zone"]:
		if view.has(key):
			var arr := PackedInt32Array()
			arr.resize(n)
			for i in n:
				arr[i] = int(view[key][i])
			b.set(key, arr)
	return b
