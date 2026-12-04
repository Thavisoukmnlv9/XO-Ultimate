class_name GameController
extends RefCounted
## The single entry point for changing a match. Every public method validates first and returns
##   {"ok": bool, "error": String, "events": Array}
## `events` is an ordered list of Dictionaries ("type" + payload) that presentation plays back.
## The controller never waits for animation, so logic stays fully independent of presentation.
##
## RULES (see docs/RULES.md):
##  * One move = optionally ONE inventory item, then a placement.
##  * Hidden items sit only in empty cells and are consumed when revealed. Effects never reveal or
##    trigger other items, so activation chains are impossible.
##  * The win check runs after the whole action. If both players hold a line, the acting player wins.

var state: MatchState
var config: GameConfig


func _init(cfg: GameConfig = null, existing: MatchState = null) -> void:
	if existing != null:
		state = existing
		config = existing.config
	else:
		config = cfg if cfg != null else GameConfig.classic()
		state = MatchState.new_match(config)


# ------------------------------------------------------------------ queries
func current_player() -> int:
	return state.turn.current


func legal_cells(player: int = -1) -> Array:
	var p := state.turn.current if player < 0 else player
	var out: Array = []
	var b := state.board
	for i in b.count():
		if b.owner[i] == 0 and b.frozen_for[i] != p:
			out.append(i)
	return out


func public_view() -> Dictionary:
	return PublicView.from_state(state)


## Cells the player may pick for the next target of `item`, given targets already chosen.
func valid_targets(item: int, picked: Array = []) -> Array:
	var b := state.board
	var p := state.turn.current
	var out: Array = []
	for i in b.count():
		match item:
			ItemTypes.Item.LASER:
				if b.owner[i] == 3 - p:
					out.append(i)
			ItemTypes.Item.SHIELD:
				if b.owner[i] == p and b.shield[i] == 0:
					out.append(i)
			ItemTypes.Item.SWAP:
				if b.owner[i] != 0 and (picked.is_empty() or b.owner[i] != b.owner[picked[0]]):
					out.append(i)
			ItemTypes.Item.FREEZE:
				if b.owner[i] == 0 and b.frozen_for[i] == 0:
					out.append(i)
	return out


func validate_item_use(slot: int, targets: Array) -> String:
	if state.is_over():
		return "The match is over."
	var inv: Array = state.inventories[state.turn.current]
	if slot < 0 or slot >= inv.size():
		return "No such item."
	if state.item_used:
		return "You already used an item this move."
	var item: int = inv[slot]
	if config.energy_enabled and int(state.energy[state.turn.current]) < ItemTypes.cost_of(item):
		return "Not enough energy."
	if targets.size() != ItemTypes.target_count(item):
		return "Pick %d target(s)." % ItemTypes.target_count(item)
	var picked: Array = []
	for t in targets:
		if int(t) < 0 or int(t) >= state.board.count():
			return "That cell is off the board."
		if int(t) not in valid_targets(item, picked):
			return _target_error(item)
		picked.append(int(t))
	if item == ItemTypes.Item.SWAP and targets[0] == targets[1]:
		return "Pick two different cells."
	return ""


func _target_error(item: int) -> String:
	match item:
		ItemTypes.Item.LASER: return "Laser must hit an enemy symbol."
		ItemTypes.Item.SHIELD: return "Shield needs one of your unshielded symbols."
		ItemTypes.Item.SWAP: return "Swap needs an X and an O."
		ItemTypes.Item.FREEZE: return "Freeze needs an empty, unfrozen cell."
	return "Invalid target."


# ------------------------------------------------------------------ actions
func place(cell: int) -> Dictionary:
	if state.is_over():
		return _fail("The match is over.")
	if cell < 0 or cell >= state.board.count():
		return _fail("That cell is off the board.")
	if state.board.owner[cell] != 0:
		return _fail("That cell is taken.")
	var p := state.turn.current
	if state.board.frozen_for[cell] == p:
		return _fail("That cell is frozen for you.")
	var ev: Array = []
	state.board.place(cell, p)
	ev.append({"type": "placed", "cell": cell, "player": p})
	if state.hidden.has(cell):
		var item: int = state.hidden[cell]
		state.hidden.erase(cell)
		ev.append({"type": "revealed", "cell": cell, "item": item, "player": p})
		_apply_revealed(item, cell, p, ev)
	_finish_placement(p, ev)
	return {"ok": true, "error": "", "events": ev}


func use_item(slot: int, targets: Array) -> Dictionary:
	var err := validate_item_use(slot, targets)
	if err != "":
		return _fail(err)
	var p := state.turn.current
	var inv: Array = state.inventories[p]
	var item: int = inv[slot]
	var ev: Array = []
	if config.energy_enabled:
		state.energy[p] = int(state.energy[p]) - ItemTypes.cost_of(item)
		ev.append({"type": "energy_changed", "player": p, "energy": state.energy[p]})
	inv.remove_at(slot)
	state.item_used = true
	ev.append({"type": "item_used", "player": p, "item": item, "targets": targets.duplicate()})
	match item:
		ItemTypes.Item.LASER:
			ev.append({"type": "laser", "cell": targets[0], "player": p})
			Combat.destroy(state, targets[0], p, "laser", ev)
		ItemTypes.Item.SHIELD:
			state.board.shield[targets[0]] = 1
			ev.append({"type": "shield_applied", "cell": targets[0], "player": p})
		ItemTypes.Item.SWAP:
			state.board.swap(targets[0], targets[1])
			ev.append({"type": "swapped", "a": targets[0], "b": targets[1], "player": p})
		ItemTypes.Item.FREEZE:
			state.board.frozen_for[targets[0]] = 3 - p
			ev.append({"type": "frozen", "cell": targets[0], "blocked": 3 - p})
	_check_end(p, ev)
	return {"ok": true, "error": "", "events": ev}


# ------------------------------------------------------------------ item resolution
func _apply_revealed(item: int, cell: int, p: int, ev: Array) -> void:
	match item:
		ItemTypes.Item.BOMB:
			ev.append({"type": "bomb", "cell": cell, "player": p})
			for n in state.board.neighbors8(cell):
				Combat.destroy(state, n, p, "bomb", ev)
		ItemTypes.Item.DEMON:
			_demon(cell, p, ev)
		ItemTypes.Item.EXTRA1:
			_grant_extra(p, 1, ev)
		ItemTypes.Item.EXTRA2:
			_grant_extra(p, 2, ev)
		ItemTypes.Item.MYSTERY:
			var pool := ItemTypes.mystery_pool()
			var became: int = pool[state.rng.randi_range(0, pool.size() - 1)]
			ev.append({"type": "mystery", "cell": cell, "became": became, "player": p})
			_apply_revealed(became, cell, p, ev)   # never another box, so this recurses at most once
		_:
			_give(p, item, ev)


func _demon(cell: int, p: int, ev: Array) -> void:
	var own: Array = []
	for c in state.board.cells_of(p):
		if c != cell:
			own.append(c)
	var want := 1
	match config.demon_level:
		GameConfig.Demon.WICKED:
			want = 2
		GameConfig.Demon.CHAOS:
			want = state.rng.randi_range(1, 2)
	var n := mini(want, own.size())
	ev.append({"type": "demon", "cell": cell, "player": p, "count": n})
	own = ItemGenerator.shuffled(own, state.rng)
	for i in n:
		Combat.destroy(state, own[i], p, "demon", ev)


func _grant_extra(p: int, n: int, ev: Array) -> void:
	var added := state.turn.add_extra(n)
	ev.append({"type": "extra_turn", "player": p, "count": added, "bank": state.turn.extra_moves})


func _give(p: int, item: int, ev: Array) -> void:
	var inv: Array = state.inventories[p]
	if inv.size() >= ItemTypes.MAX_INVENTORY:
		ev.append({"type": "item_lost", "player": p, "item": item})
		return
	inv.append(item)
	ev.append({"type": "item_gained", "player": p, "item": item})


# ------------------------------------------------------------------ flow
func _finish_placement(p: int, ev: Array) -> void:
	state.item_used = false
	state.action_count += 1
	if _check_end(p, ev):
		return
	if state.board.is_full():
		_end_draw("board_full", ev)
		return
	if state.action_count >= state.board.count() * 4:
		_end_draw("action_limit", ev)
		return
	var adv := state.turn.advance()
	if adv["used_extra"]:
		ev.append({"type": "extra_used", "player": p, "bank": state.turn.extra_moves})
	if adv["switched"]:
		_on_switch(int(adv["previous"]), ev)
	# A player with no legal cell (everything frozen against them) passes.
	var guard := 0
	while state.status == MatchState.Status.PLAYING and legal_cells().is_empty() and guard < 4:
		guard += 1
		ev.append({"type": "pass", "player": state.turn.current})
		var prev := state.turn.force_switch()
		_on_switch(prev, ev)


func _on_switch(previous: int, ev: Array) -> void:
	# Freezes that blocked the player who just finished expire now.
	var b := state.board
	for i in b.count():
		if b.frozen_for[i] == previous:
			b.frozen_for[i] = 0
			ev.append({"type": "unfrozen", "cell": i})
	var cur := state.turn.current
	if config.energy_enabled:
		state.energy[cur] = mini(GameConfig.MAX_ENERGY, int(state.energy[cur]) + 1)
		ev.append({"type": "energy_changed", "player": cur, "energy": state.energy[cur]})
	state.item_used = false
	ev.append({"type": "turn_changed", "player": cur, "turn": state.turn.turn_count})


## Wins are evaluated once per action on the final board. Returns true if the match ended.
func _check_end(acting: int, ev: Array) -> bool:
	if state.is_over():
		return true
	if config.hp_enabled:
		var other := 3 - acting
		if int(state.hp[other]) <= 0:
			_end_win(acting, [], "hp", ev)
			return true
		if int(state.hp[acting]) <= 0:
			_end_win(other, [], "hp", ev)
			return true
	var res := WinDetector.check(state.board, config.win_length, acting)
	if int(res["winner"]) != 0:
		_end_win(int(res["winner"]), res["cells"], "line", ev)
		return true
	return false


func _end_win(winner: int, cells: Array, reason: String, ev: Array) -> void:
	state.status = MatchState.Status.WON
	state.winner = winner
	state.win_cells = cells
	state.end_reason = reason
	ev.append({"type": "win", "winner": winner, "cells": cells, "reason": reason})


func _end_draw(reason: String, ev: Array) -> void:
	state.status = MatchState.Status.DRAW
	state.end_reason = reason
	ev.append({"type": "draw", "reason": reason})


func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "events": []}
