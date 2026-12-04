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
##  * The win check runs after the whole action. If several players hold a line, the acting player
##    wins, then the next seats in turn order.
##  * Party (2-8 players): a seat at 0 HP is knocked out (their symbols stay on the board as
##    blockers) and the last seat standing wins. Rounds (each pass through the seat order) drive
##    obstacles and new spawns.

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


func players() -> int:
	return state.turn.players


func legal_cells(player: int = -1) -> Array:
	var p := state.turn.current if player < 0 else player
	var out: Array = []
	var b := state.board
	for i in b.count():
		if b.can_place(i, p):
			out.append(i)
	return out


func public_view() -> Dictionary:
	return PublicView.from_state(state)


## Cells the player may pick for the next target of `item`, given targets already chosen.
func valid_targets(item: int, picked: Array = []) -> Array:
	var d := ItemRegistry.get_def(item)
	var out: Array = []
	if d == null or d.target_count == 0:
		return out
	var p := state.turn.current
	for i in state.board.count():
		if d.can_target(self, p, picked, i):
			out.append(i)
	return out


## Why a cell is not a valid target for `item` (shown to the player).
func target_error(item: int) -> String:
	var d := ItemRegistry.get_def(item)
	return d.target_error() if d != null else "Pick a valid target."


## Own turns before `p` may use `item` again (0 = ready).
func cooldown_of(p: int, item: int) -> int:
	return int(state.cooldowns.get(p, {}).get(item, 0))


func validate_item_use(slot: int, targets: Array) -> String:
	if state.is_over():
		return "The match is over."
	var p := state.turn.current
	var inv: Array = state.inventories[p]
	if slot < 0 or slot >= inv.size():
		return "No such item."
	if state.item_used:
		return "You already used an item this move."
	var item: int = inv[slot]
	var d := ItemRegistry.get_def(item)
	if d == null or d.category != ItemDef.Category.COLLECTIBLE:
		return "That item cannot be used."
	if cooldown_of(p, item) > 0:
		return "%s is cooling down (%d turn%s)." % [d.name, cooldown_of(p, item), "" if cooldown_of(p, item) == 1 else "s"]
	if config.energy_enabled and int(state.energy[p]) < d.cost:
		return "Not enough energy."
	if targets.size() != d.target_count:
		return "Pick %d target(s)." % d.target_count
	var picked: Array = []
	for t in targets:
		if typeof(t) != TYPE_INT or int(t) < 0 or int(t) >= state.board.count():
			return "That cell is off the board."
		if not d.can_target(self, p, picked, int(t)):
			return d.target_error()
		picked.append(int(t))
	if d.target_count == 2 and targets[0] == targets[1]:
		return "Pick two different cells."
	return ""


# ------------------------------------------------------------------ actions
func place(cell: int) -> Dictionary:
	if state.is_over():
		return _fail("The match is over.")
	if cell < 0 or cell >= state.board.count():
		return _fail("That cell is off the board.")
	var b := state.board
	if b.owner[cell] != 0:
		return _fail("That cell is taken.")
	if Obstacles.blocks(b.cell_kind[cell]):
		return _fail("That cell is blocked.")
	var p := state.turn.current
	if b.frozen_by[cell] != 0 and b.frozen_by[cell] != p:
		return _fail("That cell is frozen for you.")
	var ev: Array = []
	b.place(cell, p)
	ev.append({"type": "placed", "cell": cell, "player": p})
	if state.hidden.has(cell):
		var item: int = state.hidden[cell]
		state.hidden.erase(cell)
		ev.append({"type": "revealed", "cell": cell, "item": item, "player": p})
		ItemRegistry.get_def(item).reveal(self, cell, p, ev)
	if b.owner[cell] == p:
		Obstacles.on_placed(state, cell, p, ev)
	_finish_placement(p, ev, [cell])
	return {"ok": true, "error": "", "events": ev}


func use_item(slot: int, targets: Array) -> Dictionary:
	var err := validate_item_use(slot, targets)
	if err != "":
		return _fail(err)
	var p := state.turn.current
	var inv: Array = state.inventories[p]
	var item: int = inv[slot]
	var d := ItemRegistry.get_def(item)
	var ev: Array = []
	if config.energy_enabled:
		state.energy[p] = int(state.energy[p]) - d.cost
		ev.append({"type": "energy_changed", "player": p, "energy": state.energy[p]})
	inv.remove_at(slot)
	state.item_used = true
	ev.append({"type": "item_used", "player": p, "item": item, "targets": targets.duplicate()})
	var touched := d.use(self, p, targets, ev)
	if config.is_party() and int(config.item_pool.get(item, {}).get("cd", 0)) > 0:
		state.cooldowns[p][item] = int(config.item_pool[item]["cd"])
		ev.append({"type": "cooldown", "player": p, "item": item, "turns": state.cooldowns[p][item]})
	_check_end(p, ev, touched)
	return {"ok": true, "error": "", "events": ev}


## A seat leaves for good (disconnect, quit). Two players: the other wins. More: the seat is
## knocked out and the match goes on while two or more remain.
func concede(seat: int, reason: String) -> Dictionary:
	if state.is_over():
		return _fail("The match is over.")
	if seat < 1 or seat > players() or state.is_out(seat):
		return _fail("No such player.")
	var ev: Array = []
	if players() == 2:
		_end_win(3 - seat, [], reason, ev)
		return {"ok": true, "error": "", "events": ev}
	_knock_out(seat, reason, ev)
	if not _settle_last_standing(seat, reason, ev) and state.turn.current == seat:
		var prev := state.turn.force_switch()
		_on_switch(prev, ev)
		_resolve_passes(ev)
	return {"ok": true, "error": "", "events": ev}


# ------------------------------------------------------------------ helpers for item effects
func give(p: int, item: int, ev: Array) -> void:
	var inv: Array = state.inventories[p]
	if inv.size() >= ItemTypes.MAX_INVENTORY:
		ev.append({"type": "item_lost", "player": p, "item": item})
		return
	inv.append(item)
	ev.append({"type": "item_gained", "player": p, "item": item})


func grant_extra(p: int, n: int, ev: Array) -> void:
	var added := state.turn.add_extra(n)
	ev.append({"type": "extra_turn", "player": p, "count": added, "bank": state.turn.extra_moves})


## What a Mystery Box may become: the original Battle pool, or in Party every enabled item
## except the box itself.
func mystery_pool() -> Array:
	if not config.is_party():
		return ItemTypes.mystery_pool()
	var out: Array = []
	for id in config.enabled_items():
		if id != ItemTypes.Item.MYSTERY:
			out.append(id)
	return out


# ------------------------------------------------------------------ flow
func _finish_placement(p: int, ev: Array, touched: Array) -> void:
	state.item_used = false
	state.action_count += 1
	if _check_end(p, ev, touched):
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
	_resolve_passes(ev)


## A player with no legal cell (everything frozen or blocked against them) passes. Rounds keep
## turning while players pass, so temporary obstacles expire; if nobody can ever move, it's a draw.
func _resolve_passes(ev: Array) -> void:
	var guard := 0
	var limit := maxi(4, players() * 12)
	while state.status == MatchState.Status.PLAYING and legal_cells().is_empty() and guard < limit:
		guard += 1
		ev.append({"type": "pass", "player": state.turn.current})
		var prev := state.turn.force_switch()
		_on_switch(prev, ev)
	if state.status == MatchState.Status.PLAYING and legal_cells().is_empty():
		_end_draw("stalemate", ev)


func _on_switch(previous: int, ev: Array) -> void:
	var b := state.board
	var cur := state.turn.current
	# Freezes made by the player whose turn now begins expire. (Two players: the freeze blocked the
	# opponent's whole turn, exactly as before.)
	for i in b.count():
		if b.frozen_by[i] != 0 and (b.frozen_by[i] == cur or state.is_out(b.frozen_by[i])):
			b.frozen_by[i] = 0
			ev.append({"type": "unfrozen", "cell": i})
	if config.is_party():
		if cur == state.turn.active()[0] and cur != previous:
			state.round_no += 1
			ev.append({"type": "round", "round": state.round_no})
			Obstacles.tick_round(state, ev)
			SpawnDirector.tick(state, ev)
		Obstacles.on_turn_start(state, cur, ev)
		var cd: Dictionary = state.cooldowns.get(cur, {})
		for k in cd.keys():
			cd[k] = int(cd[k]) - 1
			if int(cd[k]) <= 0:
				cd.erase(k)
		if _check_end(0, ev, []):
			return
		if state.is_out(cur):
			# knocked out by something at the start of their own turn: move on
			var prev := state.turn.force_switch()
			_on_switch(prev, ev)
			return
	if config.energy_enabled:
		state.energy[cur] = mini(GameConfig.MAX_ENERGY, int(state.energy[cur]) + 1)
		ev.append({"type": "energy_changed", "player": cur, "energy": state.energy[cur]})
	state.item_used = false
	ev.append({"type": "turn_changed", "player": cur, "turn": state.turn.turn_count})


## Knock-outs, then lines. `acting` is 0 for things that happen between turns.
## Returns true if the match ended.
func _check_end(acting: int, ev: Array, touched: Array) -> bool:
	if state.is_over():
		return true
	if config.hp_enabled:
		if players() == 2:
			if acting != 0:
				var other := 3 - acting
				if int(state.hp[other]) <= 0:
					_end_win(acting, [], "hp", ev)
					return true
				if int(state.hp[acting]) <= 0:
					_end_win(other, [], "hp", ev)
					return true
			else:
				for p in [1, 2]:
					if int(state.hp[p]) <= 0:
						_end_win(3 - p, [], "hp", ev)
						return true
		else:
			for p in state.turn.active():
				if int(state.hp[p]) <= 0:
					_knock_out(p, "hp", ev)
			if _settle_last_standing(acting, "hp", ev):
				return true
	if acting == 0:
		return false   # between turns symbols only disappear, and that never makes a line
	var first := acting if not state.is_out(acting) else state.turn.current
	var order := state.turn.order_from(first)
	var res := WinDetector.check(state.board, config.win_length, first, order, touched)
	if int(res["winner"]) != 0:
		_end_win(int(res["winner"]), res["cells"], "line", ev)
		return true
	return false


func _knock_out(seat: int, reason: String, ev: Array) -> void:
	if state.is_out(seat):
		return
	state.turn.eliminate(seat)
	state.elim_order.append(seat)
	state.inventories[seat] = []
	ev.append({"type": "eliminated", "player": seat, "reason": reason})


## One (or no) seat left standing ends the match. Returns true if it did.
func _settle_last_standing(_acting: int, reason: String, ev: Array) -> bool:
	var left := state.turn.active()
	if left.size() == 1:
		_end_win(int(left[0]), [], reason, ev)
		return true
	if left.is_empty():
		_end_draw(reason, ev)
		return true
	return false


func _end_win(winner: int, cells: Array, reason: String, ev: Array) -> void:
	state.status = MatchState.Status.WON
	state.winner = winner
	state.win_cells = cells
	state.end_reason = reason
	state.ranking = _ranking(winner)
	ev.append({"type": "win", "winner": winner, "cells": cells, "reason": reason})


func _end_draw(reason: String, ev: Array) -> void:
	if config.tiebreak == GameConfig.Tiebreak.RANKED and reason in ["board_full", "action_limit", "stalemate"]:
		var standing := _standings(state.turn.active())
		if standing.size() >= 2 and _score(standing[0]) != _score(standing[1]):
			var top: int = standing[0]
			var run: Dictionary = WinDetector.longest_run(state.board, top)
			state.status = MatchState.Status.WON
			state.winner = top
			state.win_cells = run["cells"]
			state.end_reason = "tiebreak"
			state.ranking = _ranking(top)
			ev.append({"type": "win", "winner": top, "cells": run["cells"], "reason": "tiebreak", "draw_reason": reason})
			return
	state.status = MatchState.Status.DRAW
	state.end_reason = reason
	state.draw_seats = state.turn.active()
	if config.tiebreak == GameConfig.Tiebreak.RANKED:
		var standing := _standings(state.turn.active())
		state.draw_seats = []
		for p in standing:
			if _score(p) == _score(standing[0]):
				state.draw_seats.append(p)
	state.ranking = _ranking(0)
	ev.append({"type": "draw", "reason": reason, "seats": state.draw_seats.duplicate()})


## Tie-break score for an active seat: longest line first, then symbols on the board.
func _score(p: int) -> Vector2i:
	return Vector2i(int(WinDetector.longest_run(state.board, p)["length"]), state.board.cells_of(p).size())


func _standings(seats: Array) -> Array:
	var s := seats.duplicate()
	var scores := {}
	for p in s:
		scores[p] = _score(p)
	s.sort_custom(func(a, b):
		var sa: Vector2i = scores[a]
		var sb: Vector2i = scores[b]
		if sa.x != sb.x:
			return sa.x > sb.x
		if sa.y != sb.y:
			return sa.y > sb.y
		return a < b)
	return s


## Final standings: the winner, then everyone still in (by tie-break score), then the knocked-out
## seats, last knocked out first.
func _ranking(winner: int) -> Array:
	var r: Array = []
	if winner != 0:
		r.append(winner)
	for p in _standings(state.turn.active()):
		if p != winner:
			r.append(p)
	for k in range(state.elim_order.size() - 1, -1, -1):
		if int(state.elim_order[k]) not in r:
			r.append(int(state.elim_order[k]))
	return r


func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "events": []}
