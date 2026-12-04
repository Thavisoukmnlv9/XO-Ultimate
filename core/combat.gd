class_name Combat
extends RefCounted
## Destruction pipeline. Every symbol that disappears goes through here so shields, HP and events
## are handled in exactly one place.


## Destroy whatever stands on `cell`. `source` is the player who caused it.
## Returns true when a symbol was actually removed (false: empty cell or the shield absorbed it).
static func destroy(state: MatchState, cell: int, source: int, cause: String, ev: Array) -> bool:
	var board := state.board
	var owner := board.owner[cell]
	if owner == 0:
		return false
	if board.shield[cell] == 1:
		board.shield[cell] = 0
		ev.append({"type": "shield_absorbed", "cell": cell, "owner": owner, "cause": cause})
		return false
	board.clear(cell)
	ev.append({"type": "destroyed", "cell": cell, "owner": owner, "cause": cause, "source": source})
	# Health: only attacks by the OPPONENT hurt. Your own bomb or demon never costs you HP.
	if state.config.hp_enabled and source != owner:
		state.hp[owner] = maxi(0, int(state.hp[owner]) - 1)
		ev.append({"type": "hp_changed", "player": owner, "hp": state.hp[owner]})
	return true
