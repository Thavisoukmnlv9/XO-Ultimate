extends ScreenBase
## The match itself. Logic lives in GameController; this screen only turns its event lists into
## animation, sound and HUD updates, and turns clicks / keys / taps into controller calls.

var cfg: GameConfig
var ctrl: GameController
var names: Dictionary = {1: "PLAYER 1", 2: "CPU"}
var is_cpu: Dictionary = {1: false, 2: true}
var cpu_level: int = 1
var ai: AIPlayer
var board: BoardView
var hud: GameHud
var layer: Control
var layout: Dictionary = {}
var busy: bool = false
var paused: bool = false
var ended: bool = false
var targeting: Dictionary = {}
var stats: Dictionary = {"items": 0, "destroyed": 0}
var started: bool = false

var _pending_relayout: bool = false
var _recorded: bool = false
var _result_kind: String = ""
var _pause_menu: PauseMenu = null
var _result: ResultPanel = null
var _args: Dictionary = {}


func _init() -> void:
	music = "music_game"


func setup(args: Dictionary) -> void:
	_args = args
	if args.get("resume", false) and SaveManager.has_resume():
		var r: Dictionary = SaveManager.data.resume
		ctrl = GameController.new(null, MatchState.from_dict(r["state"]))
		cfg = ctrl.config
		names = {1: str(r["p1"]["name"]), 2: str(r["p2"]["name"])}
		is_cpu = {1: bool(r["p1"]["cpu"]), 2: bool(r["p2"]["cpu"])}
		cpu_level = int(r["p2"].get("level", 1))
		var st: Dictionary = r.get("stats", {})
		stats = {"items": int(st.get("items", 0)), "destroyed": int(st.get("destroyed", 0))}
		started = true
	else:
		cfg = GameConfig.from_dict(args.get("config", GameConfig.classic().to_dict()))
		ctrl = GameController.new(cfg)
		var p1: Dictionary = args.get("p1", {"name": "PLAYER 1", "cpu": false})
		var p2: Dictionary = args.get("p2", {"name": "CPU", "cpu": true, "level": 1})
		names = {1: str(p1["name"]), 2: str(p2["name"])}
		is_cpu = {1: bool(p1.get("cpu", false)), 2: bool(p2.get("cpu", true))}
		cpu_level = int(p2.get("level", 1))
	ai = AIPlayer.new(cpu_level)


func _ready() -> void:
	super()
	call_deferred("_start_flow")


func _relayout() -> void:
	if busy and not ended:
		_pending_relayout = true
		return
	super()


func on_back() -> void:
	if not targeting.is_empty():
		_cancel_targeting()
	elif not ended:
		_pause()


# ------------------------------------------------------------------ layout
func build_content(v: Vector2i) -> void:
	layout = LayoutCalc.compute_for_viewport(v, 1, cfg.board_size)
	board = BoardView.new()
	content.add_child(board)
	board.build(cfg.board_size, layout["cell"])
	board.position = Vector2(layout["board_pos"])
	board.cell_pressed.connect(_on_cell)
	var b := ctrl.state.board
	for i in b.count():
		if b.owner[i] != 0:
			board.put_piece(i, b.owner[i], false)
			board.set_shield(i, b.shield[i] == 1)
		board.set_frozen(i, b.frozen_by[i] != 0)
	board.cursor = b.count() / 2
	hud = GameHud.new()
	content.add_child(hud)
	hud.build(v, cfg, names, is_cpu)
	hud.item_pressed.connect(_on_item)
	hud.pause_pressed.connect(_pause)
	layer = Control.new()
	layer.size = Vector2(v)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(layer)
	_refresh()
	if ended:
		_show_result(false)
	if paused:
		_open_pause()


func _refresh() -> void:
	if hud == null:
		return
	var human_turn: bool = not busy and not ended and not paused and _is_local_turn()
	hud.refresh(ctrl.public_view(), _status_text(), human_turn)
	if human_turn and targeting.is_empty():
		board.set_hoverable(ctrl.legal_cells())
	elif not human_turn:
		board.set_hoverable([])


func _status_text() -> String:
	var cur := ctrl.current_player()
	if ended:
		return "GAME OVER"
	if is_cpu[cur]:
		return "THINKING..."
	if ctrl.state.turn.extra_moves > 0:
		return "EXTRA MOVES: %d" % ctrl.state.turn.extra_moves
	return "YOUR TURN" if is_cpu[2] else "%s'S TURN" % UIKit.short_name(str(names[cur]).to_upper(), 6)


## True when the player whose turn it is sits at THIS device (hot-seat: any human).
func _is_local_turn() -> bool:
	return not is_cpu[ctrl.current_player()]


# ------------------------------------------------------------------ flow
func _start_flow() -> void:
	if started and ctrl.state.is_over():
		return
	if not started:
		hud.toast("%s MOVES FIRST - TAP A CELL!" % UIKit.short_name(str(names[1]).to_upper(), 8))
		started = true
	await _next_actor()


func _next_actor() -> void:
	if not is_inside_tree():
		return
	if ctrl.state.is_over():
		await _finish_match()
		return
	_autosave()
	if _pending_relayout:
		busy = false
		_pending_relayout = false
		super._relayout()
	if is_cpu[ctrl.current_player()]:
		await _run_ai()
	else:
		busy = false
		_refresh()


func _run_ai() -> void:
	busy = true
	_refresh()
	await _wait(0.6)
	while paused and is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var act := ai.choose_action(ctrl.public_view())
	if act["item"] >= 0:
		var ri := ctrl.use_item(act["item"], act["targets"])
		if ri["ok"]:
			stats["items"] += 1
			await _play(ri["events"])
			if ctrl.state.is_over():
				await _next_actor()
				return
			await _wait(0.3)
	var rp := ctrl.place(int(act["cell"]))
	if not rp["ok"]:
		var legal := ctrl.legal_cells()
		if legal.is_empty():
			busy = false
			return
		rp = ctrl.place(legal[0])
	await _play(rp["events"])
	await _next_actor()


func _wait(seconds: float) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(seconds * (0.5 if Settings.reduced_motion else 1.0)).timeout


func _autosave() -> void:
	if ctrl.state.is_over():
		return
	SaveManager.set_resume({
		"state": ctrl.state.to_dict(),
		"p1": {"name": names[1], "cpu": is_cpu[1]},
		"p2": {"name": names[2], "cpu": is_cpu[2], "level": cpu_level},
		"stats": stats,
	})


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


func _on_cell(i: int) -> void:
	if not _human_turn():
		return
	if not targeting.is_empty():
		await _pick_target(i)
		return
	await _submit_place(i)


## Local play: the controller decides immediately. (The LAN screen sends an intent to the host.)
func _submit_place(i: int) -> void:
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
	if ctrl.state.item_used:
		_invalid(-1, "One item per move")
		return
	if cfg.energy_enabled and int(ctrl.state.energy[cur]) < ItemTypes.cost_of(item):
		_invalid(-1, "Not enough energy")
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
	var prompts := {
		ItemTypes.Item.LASER: "LASER: PICK AN ENEMY SYMBOL",
		ItemTypes.Item.SHIELD: "SHIELD: PICK ONE OF YOUR SYMBOLS",
		ItemTypes.Item.SWAP: "SWAP: PICK TWO DIFFERENT SYMBOLS",
		ItemTypes.Item.FREEZE: "FREEZE: PICK AN EMPTY CELL",
	}
	hud.toast(str(prompts.get(item, "PICK A TARGET")), false)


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
	await _use_item(int(targeting["slot"]), picked.duplicate())


func _use_item(slot: int, targets: Array) -> void:
	var cur := ctrl.current_player()
	var item: int = ctrl.state.inventories[cur][slot]
	if Settings.confirm_destructive and item in [ItemTypes.Item.LASER, ItemTypes.Item.SWAP]:
		var q := "FIRE THE LASER AT THIS SYMBOL?" if item == ItemTypes.Item.LASER else "SWAP THESE TWO SYMBOLS?"
		var dlg := ConfirmDialog.new(vp, q)
		layer.add_child(dlg)
		var yes: bool = await dlg.ask()
		if not yes:
			_cancel_targeting()
			return
	await _submit_item(slot, targets)


func _submit_item(slot: int, targets: Array) -> void:
	var r := ctrl.use_item(slot, targets)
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
	_pause_menu = _make_pause_menu()
	layer.add_child(_pause_menu)
	_pause_menu.resume.connect(_resume)
	_pause_menu.restart.connect(_rematch)
	_pause_menu.quit_menu.connect(_quit_from_pause)
	AudioManager.play("click")


func _make_pause_menu() -> PauseMenu:
	return PauseMenu.new(vp)


func _quit_from_pause() -> void:
	_autosave()
	Router.go("main_menu")


func _resume() -> void:
	paused = false
	if _pause_menu:
		_pause_menu.queue_free()
		_pause_menu = null
	_refresh()
	AudioManager.play("back")


func _rematch() -> void:
	SaveManager.clear_resume()
	var c := cfg.to_dict()
	c["seed_value"] = 0
	Router.go("game_screen", {
		"config": c,
		"p1": {"name": names[1], "cpu": is_cpu[1]},
		"p2": {"name": names[2], "cpu": is_cpu[2], "level": cpu_level},
	})


# ------------------------------------------------------------------ event playback
func _play(events: Array) -> void:
	for e in events:
		if not is_inside_tree():
			return
		await _present(e)
	_refresh()


func _nm(p: int) -> String:
	return UIKit.short_name(str(names[p]).to_upper(), 8)


func _popup_item(item: int, subtitle: String = "", title: String = "YOU FOUND") -> void:
	var popup := ItemPopup.new(vp)
	layer.add_child(popup)
	await popup.run(item, subtitle, title)


func _present(e: Dictionary) -> void:
	var t: String = e["type"]
	match t:
		"placed":
			board.put_piece(e["cell"], e["player"], true)
			AudioManager.play("place")
			board.fx_at(board.center_of(e["cell"]) + Vector2(0, board.cell / 2.0 - 3), "res://assets/fx/dust.png", 4, 14, Vector2(32, 12))
			hud.add_log("%s: PLACED" % _nm(e["player"]))
			await _wait(0.24)
		"revealed":
			hud.add_log("%s FOUND %s" % [_nm(e["player"]), ItemTypes.name_of(e["item"]).to_upper()])
			if e["item"] == ItemTypes.Item.DEMON:
				AudioManager.play("reveal")
				board.fx_at(board.center_of(e["cell"]), "res://assets/fx/puff.png", 6, 12, Vector2(32, 32))
				await _wait(0.3)
			else:
				await _popup_item(e["item"])
		"mystery":
			await _popup_item(e["became"], "THE BOX BECAME %s!" % ItemTypes.name_of(e["became"]).to_upper(), "MYSTERY BOX")
		"bomb":
			AudioManager.play("bomb")
			board.shake(3)
			board.fx_at(board.center_of(e["cell"]), "res://assets/fx/explosion.png", 8, 14, Vector2(96, 96))
			await _wait(0.4)
		"demon":
			var popup := ItemPopup.new(vp)
			layer.add_child(popup)
			await popup.run_demon(int(e["count"]))
		"destroyed":
			board.hit_piece(e["cell"])
			AudioManager.play("hit", randf_range(0.9, 1.1))
			stats["destroyed"] += 1
			await _wait(0.16)
		"shield_absorbed":
			AudioManager.play("shield")
			board.fx_at(board.center_of(e["cell"]), "res://assets/fx/shield_fx.png", 4, 12, Vector2(48, 48))
			board.set_shield(e["cell"], false)
			hud.add_log("SHIELD HOLDS!")
			await _wait(0.35)
		"shield_applied":
			AudioManager.play("shield")
			board.set_shield(e["cell"], true)
			board.fx_at(board.center_of(e["cell"]), "res://assets/fx/shield_fx.png", 4, 12, Vector2(48, 48))
			await _wait(0.35)
		"laser":
			AudioManager.play("laser")
			var beam := Beam.new()
			content.add_child(beam)
			beam.fire(hud.turn_icon_center(), board.global_position + board.center_of(e["cell"]))
			await _wait(0.28)
		"swapped":
			AudioManager.play("swap")
			await board.swap_pieces(e["a"], e["b"])
			await _wait(0.12)
		"frozen":
			AudioManager.play("freeze")
			board.set_frozen(e["cell"], true)
			board.fx_at(board.center_of(e["cell"]), "res://assets/fx/frost_fx.png", 5, 12, Vector2(48, 48))
			await _wait(0.4)
		"unfrozen":
			board.set_frozen(e["cell"], false)
		"extra_turn":
			AudioManager.play("extra")
			hud.toast("EXTRA TURN +%d!" % int(e["count"]))
			await _wait(0.4)
		"item_used":
			hud.add_log("%s USED %s" % [_nm(e["player"]), ItemTypes.name_of(e["item"]).to_upper()])
		"item_gained":
			hud.add_log("%s GOT %s" % [_nm(e["player"]), ItemTypes.name_of(e["item"]).to_upper()])
			hud.toast("%s GOT %s!" % [_nm(e["player"]), ItemTypes.name_of(e["item"]).to_upper()])
			_refresh()
			await _wait(0.3)
		"item_lost":
			hud.toast("INVENTORY FULL - ITEM LOST", true)
			await _wait(0.4)
		"hp_changed", "energy_changed":
			_refresh()
		"turn_changed":
			if not is_cpu[e["player"]]:
				AudioManager.play("turn")
		"pass":
			hud.toast("%s HAS NO LEGAL MOVE - PASS" % _nm(e["player"]), true)
			await _wait(0.7)
		"win":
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
	SaveManager.clear_resume()
	var s := ctrl.state
	if not _recorded:
		_recorded = true
		SaveManager.add_match({
			"time": int(Time.get_unix_time_from_system()), "mode": cfg.mode, "size": cfg.board_size,
			"win": cfg.win_length, "winner": s.winner, "reason": s.end_reason, "turns": s.turn.turn_count,
			"p1": names[1], "p2": names[2], "cpu": is_cpu[2], "level": cpu_level,
		})
	await _wait(0.5)
	# (a resize during the wait rebuilds the screen, which already shows the panel)
	if is_inside_tree() and (_result == null or not is_instance_valid(_result)):
		_show_result(true)


func _show_result(with_sound: bool) -> void:
	var s := ctrl.state
	var kind := "draw"
	var headline := "A DRAW!"
	var sub := "THE BOARD IS FULL. NOBODY WINS."
	if s.status == MatchState.Status.WON:
		var w := s.winner
		if is_cpu[2] and w == 2:
			kind = "defeat"
			headline = "DEFEAT..."
		else:
			kind = "victory"
			headline = "VICTORY!"
		sub = "%s WINS" % _nm(w)
		sub += " WITH A LINE OF %d!" % s.win_cells.size() if s.end_reason == "line" else " - THE FOE IS OUT OF HEALTH!"
	elif s.end_reason == "action_limit":
		sub = "TOO MANY MOVES. CALLED A DRAW."
	var stat_text := "TURNS %d - ITEMS %d - SMASHED %d" % [s.turn.turn_count, int(stats["items"]), int(stats["destroyed"])]
	_result_kind = kind
	_result = ResultPanel.new(vp, kind, s.winner, headline, sub, stat_text)
	layer.add_child(_result)
	_result.rematch.connect(_rematch)
	_result.menu.connect(func(): Router.go("main_menu"))
	_result.view_board.connect(_view_board)
	if with_sound:
		AudioManager.play("win" if kind == "victory" else ("lose" if kind == "defeat" else "draw"))


func _view_board() -> void:
	if _result:
		_result.queue_free()
		_result = null
	var b := PixelButton.new("RESULT", 80, 22)
	b.position = Vector2(center_x(80), 4)
	b.pressed.connect(func():
		b.queue_free()
		_show_result(false))
	layer.add_child(b)
