extends "res://tests/test_case.gd"
## Responsive UI: every screen and overlay is built at phone, tablet and desktop viewports and checked
## for staying on screen, meeting touch-target sizes, and not overlapping the board.

const VIEWPORTS := [
	Vector2i(640, 360), Vector2i(512, 384), Vector2i(683, 384), Vector2i(480, 300), Vector2i(800, 450),
	Vector2i(390, 844), Vector2i(320, 520), Vector2i(360, 640), Vector2i(384, 683),
]
const BATTLE := {"mode": 2, "board_size": 5, "win_length": 4, "hp_enabled": true, "energy_enabled": true, "max_hp": 5,
	"items_level": 1, "demon_level": 1, "seed_value": 5}
const BIG := {"mode": 2, "board_size": 7, "win_length": 5, "hp_enabled": true, "energy_enabled": true, "max_hp": 7,
	"items_level": 2, "demon_level": 2, "seed_value": 9}
const P1 := {"name": "AYA", "cpu": false}
const P2 := {"name": "CPU", "cpu": true, "level": 1}


func _screens() -> Array:
	return [
		["main_menu", {}], ["mode_select", {}], ["advanced_settings", {"mode": 1}], ["advanced_settings", {"mode": 2}],
		["player_setup", {"config": GameConfig.classic().to_dict()}], ["how_to_play", {}], ["match_history", {}],
		["settings_screen", {}],
		["game_screen", {"config": GameConfig.classic().to_dict(), "p1": P1, "p2": P2}],
		["game_screen", {"config": BATTLE, "p1": P1, "p2": P2}],
		["game_screen", {"config": BIG, "p1": P1, "p2": P2}],
	]


func _make(name: String, args: Dictionary, vp: Vector2i) -> Control:
	var script = load("res://scenes/%s.gd" % name)
	var s: Control = script.new()
	if s.has_method("setup"):
		s.call("setup", args)
	Router.vp = vp
	UIKit.touch = vp.y > vp.x
	s.size = Vector2(vp)
	Router.add_child(s)
	return s


func _drop(s: Node) -> void:
	Router.remove_child(s)
	s.free()


## Controls that must stay inside the screen: buttons, panels, the board itself.
func _collect(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Control and c.visible:
			if c is PixelButton or c is BoardView or (c is NinePatchRect and not node is BoardView):
				out.append(c)
		_collect(c, out)


func _outside(vp: Vector2i, controls: Array) -> Array:
	var bad: Array = []
	for c in controls:
		var r: Rect2 = c.get_global_rect()
		if r.position.x < -1 or r.position.y < -1 or r.end.x > vp.x + 1 or r.end.y > vp.y + 1:
			bad.append("%s %s" % [c.get_class(), str(r)])
	return bad


func test_every_screen_builds_and_stays_on_screen() -> void:
	for vp in VIEWPORTS:
		for entry in _screens():
			if entry[1].has("_champion"):
				var t := Tournament.from_public(Net.session.bracket)
				while not t.is_over():
					t.report(1)
				Net.session.bracket = t.to_public()
			var s := _make(entry[0], entry[1], vp)
			check(s.content != null and s.content.get_child_count() > 0, "%s builds at %s" % [entry[0], str(vp)])
			var controls: Array = []
			_collect(s.content, controls)
			var bad := _outside(vp, controls)
			check(bad.is_empty(), "%s at %s has controls off-screen: %s" % [entry[0], str(vp), str(bad.slice(0, 3))])
			_drop(s)


func test_touch_targets_are_44px_in_portrait() -> void:
	for vp in [Vector2i(390, 844), Vector2i(320, 520), Vector2i(360, 640)]:
		for entry in _screens():
			var s := _make(entry[0], entry[1], vp)
			var controls: Array = []
			_collect(s.content, controls)
			for c in controls:
				if c is PixelButton:
					check(c.size.y >= 44.0, "%s button '%s' at %s is only %d tall" % [entry[0], c.text, str(vp), c.size.y])
			if entry[0] == "game_screen":
				check(s.board.cell >= 32, "board cell readable")
			_drop(s)


func test_board_cells_are_touch_sized_on_phones() -> void:
	for n in range(3, 8):
		var cfg := GameConfig.advanced(maxi(n, 4), 3).to_dict()
		if n == 3:
			cfg = GameConfig.classic().to_dict()
		var s := _make("game_screen", {"config": cfg, "p1": P1, "p2": P2}, Vector2i(390, 844))
		check(s.board.cell >= 44, "%dx%d cells are %d px on a 390x844 phone" % [n, n, s.board.cell])
		_drop(s)


func test_hud_never_overlaps_the_board() -> void:
	for vp in VIEWPORTS:
		for cfg in [GameConfig.classic().to_dict(), BATTLE, BIG]:
			var s := _make("game_screen", {"config": cfg, "p1": P1, "p2": P2}, vp)
			var board_rect: Rect2 = s.board.get_global_rect()
			var hud_controls: Array = []
			_collect(s.hud, hud_controls)
			for c in hud_controls:
				if c is BoardView:
					continue
				var r: Rect2 = c.get_global_rect()
				var inter := r.intersection(board_rect)
				check(inter.size.x <= 1.0 or inter.size.y <= 1.0, "HUD piece %s %s overlaps the board %s at %s" % [c.get_class(), str(r), str(board_rect), str(vp)])
			_drop(s)


func test_layout_switches_with_orientation() -> void:
	var land := _make("game_screen", {"config": BATTLE, "p1": P1, "p2": P2}, Vector2i(640, 360))
	check(not land.hud.portrait, "wide viewport uses the side-column HUD")
	_drop(land)
	var tall := _make("game_screen", {"config": BATTLE, "p1": P1, "p2": P2}, Vector2i(390, 844))
	check(tall.hud.portrait, "tall viewport uses the top-bar / bottom-panel HUD")
	_drop(tall)


func test_overlays_fit_and_are_touchable() -> void:
	for vp in VIEWPORTS:
		UIKit.touch = vp.y > vp.x
		var makers := {
			"pause": func(): return PauseMenu.new(vp),
			"confirm": func(): return ConfirmDialog.new(vp, "FIRE THE LASER AT THIS SYMBOL?"),
			"victory": func(): return ResultPanel.new(vp, "victory", 1, "VICTORY!", "AYA WINS WITH A LINE OF 4!", "TURNS 12 - ITEMS 3 - SMASHED 5"),
			"draw": func(): return ResultPanel.new(vp, "draw", 0, "A DRAW!", "THE BOARD IS FULL.", "TURNS 9 - ITEMS 0 - SMASHED 0"),
		}
		for name in makers:
			var o: Control = makers[name].call()
			Router.add_child(o)
			var controls: Array = []
			_collect(o, controls)
			check(controls.size() > 0, "%s overlay has controls" % name)
			var bad := _outside(vp, controls)
			check(bad.is_empty(), "%s overlay at %s overflows: %s" % [name, str(vp), str(bad.slice(0, 3))])
			if vp.y > vp.x:
				for c in controls:
					if c is PixelButton:
						check(c.size.y >= 44.0 or c.size.y >= UIKit.th(18), "%s overlay button '%s' is touch sized at %s" % [name, c.text, str(vp)])
			Router.remove_child(o)
			o.free()
	UIKit.touch = false


func test_layout_adapts_when_the_viewport_changes() -> void:
	var s := _make("game_screen", {"config": BATTLE, "p1": P1, "p2": P2}, Vector2i(640, 360))
	var wide_pos: Vector2 = s.board.position
	Router.vp = Vector2i(390, 844)
	UIKit.touch = true
	s._relayout()
	check(s.hud.portrait, "HUD re-laid out for portrait")
	check(s.board.position != wide_pos, "board moved when the window became portrait")
	var controls: Array = []
	_collect(s.content, controls)
	check(_outside(Vector2i(390, 844), controls).is_empty(), "everything fits after the switch")
	_drop(s)
	UIKit.touch = false


# ------------------------------------------------------------------ LAN screens
## Fake a full room on the app's session (no sockets) so the LAN screens have something to show.
func _fake_room(host: bool, tournament: bool) -> void:
	var ns: NetSession = Net.session
	ns._shutdown()
	ns.role = NetSession.Role.HOST if host else NetSession.Role.CLIENT
	ns.slot = 0
	ns.host_ip = "192.168.1.20"
	ns.host_port = NetProtocol.GAME_PORTS[0]
	var r := RoomSettings.new()
	r.name = "SAKURA DOJO"
	r.config = GameConfig.battle(7, 5)
	r.capacity = 8
	r.tournament = tournament
	r.set_password("TEA")
	ns.room = r
	var names := ["AYA", "BO", "CYRUS", "DANIELA", "EMI", "FUMIKO", "GEN", "HARUTO"]
	ns.members = []
	for i in 8:
		var seat: int = NetProtocol.SEAT_ENTRANT if tournament else ([1, 2][i] if i < 2 else 0)
		ns.members.append({"mid": i + 1, "name": names[i], "avatar": i, "seat": seat, "ready": i % 2 == 1,
			"host": i == 0, "online": i != 5, "ping": [0, 12, 95, 240, 30, -1, 60, 150][i]})
	ns.my_mid = 1 if host else 2
	var people: Array = []
	for m in ns.members:
		people.append({"mid": m["mid"], "name": m["name"], "avatar": m["avatar"]})
	var t := Tournament.create(people, 4)
	t.report(1)
	t.report(2)
	ns.bracket = t.to_public()
	var mh := MatchHost.new(GameConfig.battle(7, 5))
	ns.match_info = {"names": {1: "AYA", 2: "BO"}, "mids": {1: 1, 2: 2}, "avatars": {1: 0, 2: 1}, "label": "SEMI-FINAL",
		"snapshot": mh.snapshot()}
	ns.phase = NetSession.PHASE_LOBBY


func _lan_screens() -> Array:
	return [
		["play_menu", {}, true, false], ["lan_menu", {}, true, false], ["lan_menu", {"message": "HOST LEFT - MATCH CANCELLED"}, true, false],
		["lan_create", {}, true, false], ["lan_create", {"tab": 1}, true, false], ["lan_create", {"edit": true, "tab": 1}, true, false],
		["lan_join", {}, true, false],
		["lan_lobby", {}, true, false], ["lan_lobby", {}, false, false], ["lan_lobby", {}, true, true],
		["lan_bracket", {}, true, true], ["lan_bracket", {}, false, true], ["lan_bracket", {"_champion": true}, true, true],
		["net_game_screen", {}, true, false], ["net_game_screen", {}, false, false],
	]


func test_lan_screens_fit_every_viewport() -> void:
	for vp in VIEWPORTS:
		for entry in _lan_screens():
			_fake_room(entry[2], entry[3])
			if entry[0] == "lan_create" and not entry[1].has("edit"):
				Net.session.role = NetSession.Role.NONE
			var s := _make(entry[0], entry[1], vp)
			var label := "%s %s host=%s" % [entry[0], str(entry[1]), str(entry[2])]
			check(s.content != null and s.content.get_child_count() > 0, "%s builds at %s" % [label, str(vp)])
			if s.has_method("_rebuild"):
				s._rebuild()
			var controls: Array = []
			_collect(s.content, controls)
			var bad := _outside(vp, controls)
			check(bad.is_empty(), "%s at %s has controls off-screen: %s" % [label, str(vp), str(bad.slice(0, 3))])
			if vp.y > vp.x:
				for c in controls:
					if c is PixelButton:
						check(c.size.y >= 44.0, "%s button '%s' at %s is only %d tall" % [label, c.text, str(vp), c.size.y])
			_drop(s)
	Net.session._shutdown()
	Net.browser.stop()
	UIKit.touch = false


func test_lan_overlays_fit() -> void:
	for vp in VIEWPORTS:
		UIKit.touch = vp.y > vp.x
		var makers := {
			"net_dialog": func(): return NetDialog.new(vp, "HARUTO LOST CONNECTION. WAITING FOR THEM TO COME BACK...", 60.0, ["LEAVE"]),
			"online_pause": func(): return PauseMenu.new(vp, true),
			"net_result_host": func(): return ResultPanel.new(vp, "victory", 1, "VICTORY!", "AYA WINS - THE OTHER PLAYER LEFT.", "TURNS 3", "PLAY AGAIN", "LOBBY"),
			"net_result_client": func(): return ResultPanel.new(vp, "defeat", 1, "DEFEAT...", "AYA WINS", "WAITING FOR THE HOST...", "", "LEAVE ROOM"),
		}
		for name in makers:
			var o: Control = makers[name].call()
			Router.add_child(o)
			var controls: Array = []
			_collect(o, controls)
			check(controls.size() > 0, "%s has controls" % name)
			check(_outside(vp, controls).is_empty(), "%s fits at %s" % [name, str(vp)])
			Router.remove_child(o)
			o.free()
	UIKit.touch = false
