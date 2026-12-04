extends ScreenBase
## A local party match: 2-8 seats on one device (any mix of humans passing the device and CPUs),
## boards up to 20x20 with zoom and pan. Logic lives in GameController; this screen turns its events
## into animation, sound and HUD updates, and taps / keys into controller calls.
## Args: {"rules": RuleSet dict, "seats": [{"name", "cpu", "level", "avatar"}, ...]}

var rules: RuleSet
var cfg: GameConfig
var ctrl: GameController
var seats: Array = []
var ais: Dictionary = {}
var board: PartyBoard
var hud: PartyHud
var layer: Control
var busy: bool = false
var paused: bool = false
var ended: bool = false
var targeting: Dictionary = {}
var stats: Dictionary = {"items": 0, "destroyed": 0}
var out_reasons: Dictionary = {}

var _camera: Dictionary = {}
var _pending_relayout: bool = false
var _recorded: bool = false
var _pause_menu: PauseMenu = null
var _result: RankingPanel = null
var _args: Dictionary = {}
var _started: bool = false
var _acting: int = 0        # the seat whose action is being played back
var memes: MemeLayer        # Meme Party popups (inert when the room has them off)
var _meme_director: MemeDirector


func _init() -> void:
	music = "music_game"


func setup(args: Dictionary) -> void:
	_args = args
	rules = RuleSet.from_dict(args.get("rules", RuleSet.builtin("CHAOS PARTY").to_dict()))
	cfg = rules.config
	if rules.validate() != "":
		cfg = GameConfig.party(4)
	ctrl = GameController.new(cfg)
	var given: Array = args.get("seats", [])
	seats.clear()
	for p in range(1, cfg.players + 1):
		var s: Dictionary = given[p - 1] if p - 1 < given.size() else {}
		seats.append({
			"name": str(s.get("name", "CPU %d" % p if p > 1 else "PLAYER 1")).to_upper(),
			"cpu": bool(s.get("cpu", p > 1)),
			"level": int(s.get("level", 1)),
			"avatar": int(s.get("avatar", SeatStyle.AVATARS[p - 1])),
		})
		if seats[p - 1]["cpu"]:
			ais[p] = PartyAI.new(int(seats[p - 1]["level"]))
	_meme_director = MemeDirector.new(rules.meme)


func _ready() -> void:
	super()
	call_deferred("_start_flow")


func _relayout() -> void:
	if busy and not ended:
		_pending_relayout = true
		return
	if board != null and is_instance_valid(board):
		_camera = board.camera()
	super()


func on_back() -> void:
	if not targeting.is_empty():
		_cancel_targeting()
	elif not ended:
		_pause()


func _humans() -> int:
	var n := 0
	for s in seats:
		if not s["cpu"]:
			n += 1
	return n


# ------------------------------------------------------------------ layout
func build_content(v: Vector2i) -> void:
	var area := PartyHud.area_for(v, cfg.players)
	board = PartyBoard.new()
	board.position = Vector2(area.position)
	board.size = Vector2(area.size)
	board.touch_zoom = UIKit.touch
	content.add_child(board)
	var keep := _camera if not _camera.is_empty() and v == vp else {}
	board.setup(cfg.board_size, ctrl.public_view(), keep)
	board.cell_pressed.connect(_on_cell)
	hud = PartyHud.new()
	content.add_child(hud)
	hud.build(v, cfg, seats)
	hud.item_pressed.connect(_on_item)
	hud.pause_pressed.connect(_pause)
	hud.zoom_pressed.connect(_on_zoom)
	layer = Control.new()
	layer.size = Vector2(v)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(layer)
	memes = MemeLayer.new()
	memes.size = Vector2(v)
	var avatars: Array = []
	for s in seats:
		avatars.append(int(s["avatar"]))
	memes.configure(rules, avatars, Rect2(area), _meme_director)
	content.add_child(memes)
	if ctrl.state.status == MatchState.Status.WON:
		board.set_win(ctrl.state.win_cells)
	_refresh()
	if ended:
		_show_result(false)
	if paused:
		_open_pause()


func _on_zoom(step: int) -> void:
	if step == 0:
		board.fit()
	else:
		board.zoom_step(step)
	AudioManager.play("click")


func _refresh() -> void:
	if hud == null or not is_instance_valid(hud):
		return
	var view := ctrl.public_view()
	board.set_view(view)
	var local := _is_local_turn() and not ended
	var can_act: bool = not busy and not paused and local
	hud.refresh(view, _status_text(), local, can_act)
	if can_act and targeting.is_empty():
		board.set_hoverable(ctrl.legal_cells())
	elif not can_act:
		board.set_hoverable([])


func _status_text() -> String:
	var cur := ctrl.current_player()
	if ended:
		return "GAME OVER"
	if seats[cur - 1]["cpu"]:
		return "THINKING..."
	if ctrl.state.turn.extra_moves > 0:
		return "EXTRA MOVES: %d" % ctrl.state.turn.extra_moves
	return "YOUR TURN" if _humans() == 1 else "PASS THE DEVICE"


func _is_local_turn() -> bool:
	var cur := ctrl.current_player()
	return cur >= 1 and not seats[cur - 1]["cpu"]


func _nm(p: int) -> String:
	return UIKit.short_name(str(seats[p - 1]["name"]), 8) if p >= 1 and p <= seats.size() else "?"


# ------------------------------------------------------------------ flow
func _start_flow() -> void:
	if not _started:
		_started = true
		hud.toast("%s (%s) GOES FIRST!" % [_nm(1), SeatStyle.symbol_name(1)])
	await _next_actor()


func _next_actor() -> void:
	if not is_inside_tree():
		return
	if ctrl.state.is_over():
		await _finish_match()
		return
	if _pending_relayout:
		busy = false
		_pending_relayout = false
		_relayout()
	var cur := ctrl.current_player()
	if seats[cur - 1]["cpu"]:
		await _run_ai()
	else:
		busy = false
		board.follow(board.last_move)
		_refresh()


func _run_ai() -> void:
	busy = true
	_refresh()
	await _wait(0.35 if cfg.players > 4 else 0.55)
	while paused and is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var p := ctrl.current_player()
	_acting = p
	var ai: PartyAI = ais[p]
	var act := ai.choose_action(ctrl.public_view())
	if int(act["item"]) >= 0:
		var ri := ctrl.use_item(int(act["item"]), act["targets"])
		if ri["ok"]:
			stats["items"] += 1
			await _play(ri["events"])
			if ctrl.state.is_over() or ctrl.current_player() != p:
				await _next_actor()
				return
			await _wait(0.2)
	var rp := ctrl.place(int(act["cell"]))
	if not rp["ok"]:
		var legal := ctrl.legal_cells()
		if legal.is_empty():
			busy = false
			_refresh()
			return
		rp = ctrl.place(int(legal[0]))
	_acting = p
	await _play(rp["events"])
	await _next_actor()


func _wait(seconds: float) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(seconds * (0.5 if Settings.reduced_motion else 1.0)).timeout


# ------------------------------------------------------------------ human input
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not event.is_action_pressed("ui_cancel"):
		if paused:
			_resume()
		else:
			on_back()
		get_viewport().set_input_as_handled()
		return
	if busy or ended or paused:
		super._unhandled_input(event)
		return
	for k in 4:
		if event.is_action_pressed("item_%d" % (k + 1)):
			_on_item(k)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			board.zoom_step(1)
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			board.zoom_step(-1)
			get_viewport().set_input_as_handled()
			return
	var dirs := {"ui_left": Vector2i(-1, 0), "ui_right": Vector2i(1, 0), "ui_up": Vector2i(0, -1), "ui_down": Vector2i(0, 1)}
	for a in dirs:
		if event.is_action_pressed(a):
			board.move_cursor(dirs[a].x, dirs[a].y)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_accept") and board.show_cursor and board.cursor >= 0:
		_on_cell(board.cursor)
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


func _human_turn() -> bool:
	return not busy and not ended and not paused and _is_local_turn()


func _invalid(i: int, msg: String) -> void:
	AudioManager.play("invalid")
	if i >= 0:
		board.flash_invalid(i)
	hud.toast(msg.to_upper(), true)
	_meme("invalid_move", ctrl.current_player())


func _on_cell(i: int) -> void:
	if not _human_turn():
		return
	if not targeting.is_empty():
		await _pick_target(i)
		return
	_acting = ctrl.current_player()
	var r := ctrl.place(i)
	if not r["ok"]:
		_invalid(i, r["error"])
		return
	busy = true
	board.set_hoverable([])
	board.show_cursor = false
	await _play(r["events"])
	await _next_actor()


func _on_item(slot: int) -> void:
	if not _human_turn():
		return
	var cur := ctrl.current_player()
	var inv: Array = ctrl.state.inventories[cur]
	if slot >= inv.size():
		return
	if not targeting.is_empty():
		var same: bool = targeting["slot"] == slot
		_cancel_targeting()
		if same:
			return
	var item: int = inv[slot]
	var err := ctrl.validate_item_use(slot, [])
	if err != "" and not err.begins_with("Pick"):
		_invalid(-1, err)
		return
	var ts := ctrl.valid_targets(item, [])
	if ts.is_empty():
		_invalid(-1, "No valid target")
		return
	AudioManager.play("click")
	targeting = {"slot": slot, "item": item, "picked": []}
	hud.set_slot_selected(slot)
	board.set_targets(ts)
	board.set_hoverable(ts)
	var d := ItemRegistry.get_def(item)
	hud.toast(d.target_hint if d != null and d.target_hint != "" else "PICK A TARGET")


func _cancel_targeting() -> void:
	targeting = {}
	if hud:
		hud.set_slot_selected(-1)
	if board:
		board.set_targets([])
	_refresh()


func _pick_target(i: int) -> void:
	var item: int = targeting["item"]
	var picked: Array = targeting["picked"]
	if i not in ctrl.valid_targets(item, picked):
		_invalid(i, ctrl.target_error(item))
		return
	picked.append(i)
	AudioManager.play("click")
	if picked.size() < ItemTypes.target_count(item):
		board.set_targets(ctrl.valid_targets(item, picked))
		board.set_hoverable(ctrl.valid_targets(item, picked))
		return
	var slot := int(targeting["slot"])
	if Settings.confirm_destructive and item in [ItemTypes.Item.LASER, ItemTypes.Item.SWAP, ItemTypes.Item.BLACK_HOLE]:
		var dlg := ConfirmDialog.new(vp, "USE %s HERE?" % ItemTypes.name_of(item).to_upper())
		layer.add_child(dlg)
		var yes: bool = await dlg.ask()
		if not yes:
			_cancel_targeting()
			return
	_acting = ctrl.current_player()
	var r := ctrl.use_item(slot, picked.duplicate())
	_cancel_targeting()
	if not r["ok"]:
		_invalid(-1, r["error"])
		return
	busy = true
	board.set_hoverable([])
	stats["items"] += 1
	await _play(r["events"])
	await _next_actor()


# ------------------------------------------------------------------ pause
func _pause() -> void:
	if ended or paused:
		return
	paused = true
	_open_pause()


func _open_pause() -> void:
	_pause_menu = PauseMenu.new(vp)
	layer.add_child(_pause_menu)
	_pause_menu.resume.connect(_resume)
	_pause_menu.restart.connect(_rematch)
	_pause_menu.quit_menu.connect(func(): Router.go("main_menu"))
	AudioManager.play("click")


func _resume() -> void:
	paused = false
	if _pause_menu:
		_pause_menu.queue_free()
		_pause_menu = null
	_refresh()
	AudioManager.play("back")


func _rematch() -> void:
	var r := rules.to_dict()
	r["config"]["seed_value"] = 0
	Router.go("party_game_screen", {"rules": r, "seats": seats})


# ------------------------------------------------------------------ event playback
func _cpu_acting() -> bool:
	return _acting >= 1 and _acting <= seats.size() and bool(seats[_acting - 1]["cpu"])


func _play(events: Array) -> void:
	_acting = ctrl.current_player() if _acting == 0 else _acting
	for e in events:
		if not is_inside_tree():
			return
		await _present(e)
	_acting = 0
	_refresh()


## Meme Party: tell the popup layer what happened. A no-op when memes are off.
func _meme(event_name: String, seat: int) -> void:
	if memes != null and is_instance_valid(memes) and seat > 0:
		memes.event(event_name, seat)


func _popup_item(item: int, subtitle: String = "", title: String = "YOU FOUND") -> void:
	var popup := ItemPopup.new(vp)
	layer.add_child(popup)
	await popup.run(item, subtitle, title)


func _present(e: Dictionary) -> void:
	var t: String = e["type"]
	var c := int(e.get("cell", -1))
	if c >= 0:
		board.follow(c)
	match t:
		"placed":
			hud.react(int(e["player"]), "place")
			board.pop(c)
			board.set_view(ctrl.public_view())
			AudioManager.play("place", 0.9 + 0.04 * int(e["player"]))
			await _wait(0.16 if cfg.players > 4 else 0.22)
		"revealed":
			var item := int(e["item"])
			_meme("collect_item", int(e["player"]))
			if item == ItemTypes.Item.DEMON or _cpu_acting():
				AudioManager.play("reveal")
				board.fx_at(c, "res://assets/fx/puff.png", 6, 12, Vector2(32, 32))
				hud.toast("%s FOUND %s" % [_nm(int(e["player"])), ItemTypes.name_of(item).to_upper()])
				await _wait(0.35)
			else:
				await _popup_item(item)
		"mystery":
			if _cpu_acting():
				hud.toast("MYSTERY BOX: %s!" % ItemTypes.name_of(int(e["became"])).to_upper())
				await _wait(0.4)
			else:
				await _popup_item(int(e["became"]), "THE BOX BECAME %s!" % ItemTypes.name_of(int(e["became"])).to_upper(), "MYSTERY BOX")
		"bomb":
			_meme("attack", _acting)
			hud.react(maxi(_acting, 1), "attack")
			AudioManager.play("bomb")
			board.fx_at(c, "res://assets/fx/explosion.png", 8, 14, Vector2(96, 96))
			await _wait(0.35)
		"demon":
			_meme("attack", _acting)
			if _cpu_acting():
				AudioManager.play("demon")
				hud.toast("THE DEMON EATS %d OF %s'S SYMBOLS!" % [int(e["count"]), _nm(_acting)], true)
				await _wait(0.5)
			else:
				var popup := ItemPopup.new(vp)
				layer.add_child(popup)
				await popup.run_demon(int(e["count"]))
		"destroyed":
			if int(e.get("owner", 0)) > 0 and int(e.get("owner", 0)) != _acting:
				hud.react(int(e["owner"]), "damage")
				_meme("attacked", int(e["owner"]))
			elif int(e.get("owner", 0)) > 0:
				_meme("lose_symbol", int(e["owner"]))
			board.vanish(c, int(e.get("owner", 0)))
			board.set_view(ctrl.public_view())
			AudioManager.play("hit", randf_range(0.9, 1.1))
			stats["destroyed"] += 1
			await _wait(0.12)
		"shield_absorbed", "shield_applied":
			AudioManager.play("shield")
			_meme("shield", int(e.get("owner", e.get("player", _acting))))
			board.fx_at(c, "res://assets/fx/shield_fx.png", 4, 12, Vector2(48, 48))
			board.set_view(ctrl.public_view())
			if t == "shield_absorbed":
				hud.toast("SHIELD HOLDS!")
			await _wait(0.3)
		"laser":
			_meme("attack", _acting)
			hud.react(maxi(_acting, 1), "attack")
			AudioManager.play("laser")
			var beam := Beam.new()
			content.add_child(beam)
			beam.fire(hud.turn_icon_center(), board.global_position + board.center_of(c))
			await _wait(0.25)
		"swapped":
			AudioManager.play("swap")
			board.set_view(ctrl.public_view())
			await _wait(0.25)
		"frozen":
			AudioManager.play("freeze")
			board.fx_at(c, "res://assets/fx/frost_fx.png", 5, 12, Vector2(48, 48))
			board.set_view(ctrl.public_view())
			await _wait(0.3)
		"black_hole":
			_meme("attack", int(e["player"]))
			AudioManager.play("demon")
			board.fx_at(c, "res://assets/fx/puff.png", 6, 12, Vector2(32, 32))
			hud.toast("%s OPENED A BLACK HOLE!" % _nm(int(e["player"])))
			await _wait(0.35)
		"black_hole_pull":
			AudioManager.play("hit", 0.7)
			hud.toast("THE BLACK HOLE PULLS A SYMBOL IN!")
			await _wait(0.2)
		"trap":
			_meme("trap", int(e["player"]))
			AudioManager.play("bomb", 1.3)
			hud.react(int(e["player"]), "damage")
			board.stamp(c, Obstacles.Kind.TRAP)
			hud.toast("%s STEPPED ON A TRAP!" % _nm(int(e["player"])), true)
			await _wait(0.5)
		"obstacle_added":
			AudioManager.play("reveal", 0.8)
			board.set_view(ctrl.public_view())
			await _wait(0.12)
		"obstacle_removed":
			board.set_view(ctrl.public_view())
		"zone_warning":
			AudioManager.play("invalid", 0.8)
			board.follow(int(e["center"]))
			board.set_view(ctrl.public_view())
			hud.toast("DANGER ZONE! IT BLOWS IN %d ROUNDS" % int(e["rounds"]), true)
			await _wait(0.5)
		"zone_blast":
			AudioManager.play("bomb")
			var cells: Array = e["cells"]
			if not cells.is_empty():
				board.fx_at(int(cells[cells.size() / 2]), "res://assets/fx/explosion.png", 8, 14, Vector2(96, 96))
			board.set_view(ctrl.public_view())
			await _wait(0.4)
		"poisoned":
			AudioManager.play("demon", 1.4)
			hud.toast("POISON! THAT SYMBOL CRUMBLES IN %d TURNS" % int(e["turns"]), true)
			await _wait(0.3)
		"poison_bite":
			hud.toast("THE POISON TAKES A SYMBOL", true)
		"extra_turn":
			AudioManager.play("extra")
			hud.toast("%s: EXTRA TURN +%d!" % [_nm(ctrl.current_player()), int(e["count"])])
			await _wait(0.35)
		"item_gained":
			hud.toast("%s GOT %s!" % [_nm(int(e["player"])), ItemTypes.name_of(int(e["item"])).to_upper()])
			_refresh()
			await _wait(0.25)
		"item_lost":
			hud.toast("INVENTORY FULL - ITEM LOST", true)
			await _wait(0.3)
		"item_used":
			if int(e["item"]) not in [ItemTypes.Item.BOMB, ItemTypes.Item.LASER, ItemTypes.Item.DEMON, ItemTypes.Item.BLACK_HOLE]:
				_meme("use_item", int(e["player"]))
			_refresh()
		"hp_changed", "energy_changed", "cooldown", "unfrozen", "extra_used":
			_refresh()
		"eliminated":
			var who := int(e["player"])
			var why := str(e.get("reason", "OUT"))
			out_reasons[who] = "OUT" if why == "hp" else ("LEFT" if why == "disconnect" else why.to_upper().substr(0, 8))
			AudioManager.play("lose")
			_meme("lose", who)
			hud.react(who, "defeat")
			hud.toast("%s IS KNOCKED OUT!" % _nm(who), true)
			_refresh()
			await _wait(0.6)
		"round":
			_refresh()
		"turn_changed":
			var p := int(e["player"])
			if p >= 1 and not seats[p - 1]["cpu"]:
				AudioManager.play("turn")
				if _humans() > 1:
					hud.toast("%s'S TURN (%s)" % [_nm(p), SeatStyle.symbol_name(p)])
		"pass":
			hud.toast("%s HAS NO LEGAL MOVE - PASS" % _nm(int(e["player"])), true)
			await _wait(0.6)
		"win":
			if ctrl.state.winner > 0:
				hud.react(ctrl.state.winner, "victory")
				_meme("win", ctrl.state.winner)
			board.set_win(e["cells"])
			await _wait(0.9)
		"draw":
			await _wait(0.5)


# ------------------------------------------------------------------ end of match
func _finish_match() -> void:
	ended = true
	busy = true
	targeting = {}
	_refresh()
	board.set_hoverable([])
	var s := ctrl.state
	if not _recorded:
		_recorded = true
		var names: Array = []
		for st in seats:
			names.append(st["name"])
		SaveManager.add_match({
			"time": int(Time.get_unix_time_from_system()), "mode": cfg.mode, "size": cfg.board_size,
			"win": cfg.win_length, "winner": s.winner, "reason": s.end_reason, "turns": s.turn.turn_count,
			"players": names, "ranking": s.ranking.duplicate(), "p1": names[0],
			"p2": names[1] if names.size() > 1 else "", "cpu": _humans() < seats.size(),
		})
	await _wait(0.5)
	if is_inside_tree() and (_result == null or not is_instance_valid(_result)):
		_show_result(true)


func _show_result(with_sound: bool) -> void:
	var s := ctrl.state
	var headline := "A DRAW!"
	var sub := ""
	var celebrate := true
	if s.status == MatchState.Status.WON:
		var w := s.winner
		headline = "%s WINS!" % _nm(w)
		match s.end_reason:
			"line":
				sub = "A LINE OF %d!" % s.win_cells.size()
			"tiebreak":
				sub = "BOARD FULL - LONGEST LINE WINS"
			"hp":
				sub = "LAST ONE STANDING!"
			_:
				sub = "EVERYONE ELSE LEFT"
		if _humans() == 1 and seats[w - 1]["cpu"]:
			celebrate = false
	else:
		sub = "THE BOARD IS FULL" if s.end_reason == "board_full" else "NO MORE MOVES"
		if s.end_reason == "action_limit":
			sub = "TOO MANY MOVES"
	for p in s.ranking:
		if not out_reasons.has(p) and s.is_out(p):
			out_reasons[p] = "OUT"
	var stat_text := "TURNS %d - ROUNDS %d - ITEMS %d" % [s.turn.turn_count, s.round_no, int(stats["items"])]
	var ranking: Array = s.ranking.duplicate()
	if ranking.is_empty():
		ranking = s.seats()
	_result = RankingPanel.new(vp, headline, sub, seats, ranking, out_reasons, s.draw_seats, stat_text, celebrate)
	layer.add_child(_result)
	_result.rematch.connect(_rematch)
	_result.menu.connect(func(): Router.go("main_menu"))
	_result.view_board.connect(_view_board)
	if with_sound:
		AudioManager.play("win" if celebrate and s.status == MatchState.Status.WON else ("lose" if not celebrate else "draw"))


func _view_board() -> void:
	if _result:
		_result.queue_free()
		_result = null
	var b := PixelButton.new("RESULT", 80, UIKit.th(22))
	b.position = Vector2(center_x(80), 4)
	b.pressed.connect(func():
		b.queue_free()
		_show_result(false))
	layer.add_child(b)
