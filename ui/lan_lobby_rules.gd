class_name LanLobbyRules
extends RefCounted
## A room's rules in words, for the lobby's RULES sheet.


## Everything that decides how the match plays, in words (the same for every player in the room).
static func text(c: GameConfig, same_character: bool) -> String:
	var out: Array = []
	out.append("%d SEATS - %dX%d BOARD - %d IN A ROW" % [c.players, c.board_size, c.board_size, c.win_length])
	out.append("TIE-BREAK: " + ("LONGEST LINE" if c.tiebreak == GameConfig.Tiebreak.RANKED else "SHARED DRAW"))
	if c.hp_enabled:
		out.append("HEALTH %d - YOU ARE OUT AT 0" % c.max_hp)
	if c.energy_enabled:
		out.append("ITEMS COST ENERGY")
	out.append("SAME CHARACTER: " + ("ALLOWED" if same_character else "NOT ALLOWED"))
	var items: Array = []
	if c.items_enabled:
		for id in c.item_pool:
			var d: Dictionary = c.item_pool[id]
			if d["on"] and int(d["w"]) > 0:
				items.append("%s %d" % [ItemTypes.name_of(int(id)).to_upper(), int(d["w"])])
	out.append("ITEMS (WEIGHT): " + (", ".join(items) if not items.is_empty() else "NONE"))
	out.append("ITEM DENSITY %d%%" % int(round(c.item_density * 100.0)))
	var obs: Array = []
	if c.obstacles_enabled:
		for k in c.obstacle_pool:
			var d: Dictionary = c.obstacle_pool[k]
			if d["on"] and int(d["w"]) > 0:
				obs.append("%s %d" % [Obstacles.name_of(int(k)).to_upper(), int(d["w"])])
	out.append("OBSTACLES (WEIGHT): " + (", ".join(obs) if not obs.is_empty() else "NONE"))
	if c.obstacles_enabled:
		out.append("OBSTACLE DENSITY %d%%" % int(round(c.obstacle_density * 100.0)))
	return "\n".join(out)
