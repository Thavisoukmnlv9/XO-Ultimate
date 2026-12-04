extends Node
## Entry point. Optional developer hook:  godot --path . -- --shot=<screen>,<out.png>[,<args-json>]


func _ready() -> void:
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	if shot != "":
		_shot_mode(shot)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--netbot="):
			# Developer / test hook: a scripted LAN player (see tools/net_test.sh). Not in exports.
			var scr = load("res://tests/net_bot.gd") if ResourceLoader.exists("res://tests/net_bot.gd") else null
			if scr != null:
				var bot = scr.new()
				bot.name = "NetBot"
				get_tree().root.call_deferred("add_child", bot)
				bot.configure(a.substr(9))
				return
	Router.go("main_menu", {}, true)


func _shot_mode(spec: String) -> void:
	var parts := spec.split(",", true, 2)
	var args := {}
	if parts.size() > 2:
		var parsed = JSON.parse_string(parts[2])
		if typeof(parsed) == TYPE_DICTIONARY:
			args = parsed
	Router.go(parts[0], args, true)
	for i in 50:
		await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout
	# optional scripted input for the game screen: [["cell", 4], ["wait", 1.0], ["shot", "/tmp/x.png"], ["item", 0], ["key", "ui_accept"]]
	for step in args.get("script", []):
		var screen = Router.current
		match str(step[0]):
			"cell":
				screen.call("_on_cell", int(step[1]))
			"item":
				screen.call("_on_item", int(step[1]))
			"pause":
				screen.call("_pause")
			"clear":
				screen.ctrl.state.hidden.clear()
			"plant":
				screen.ctrl.state.hidden[int(step[1])] = int(step[2])
			"give":
				screen.ctrl.state.inventories[int(step[1])].append(int(step[2]))
				screen.call("_refresh")
			"call":   # ["call", "method", arg, ...] on the current screen
				screen.callv(str(step[1]), step.slice(2))
			"wait":
				await get_tree().create_timer(float(step[1])).timeout
			"shot":
				Router.save_screenshot(str(step[1]))
			"action":
				for pressed in [true, false]:
					var aev := InputEventAction.new()
					aev.action = str(step[1])
					aev.pressed = pressed
					Input.parse_input_event(aev)
					await get_tree().process_frame
			"dismiss":
				var ev := InputEventAction.new()
				ev.action = "ui_accept"
				ev.pressed = true
				Input.parse_input_event(ev)
		if "--verbose-script" in OS.get_cmdline_user_args():
			var st = screen.ctrl.state
			print("STEP ", step, " cur=", st.turn.current, " busy=", screen.busy, " owners=", Array(st.board.owner), " hidden=", st.hidden.keys())
		await get_tree().process_frame
	Router.save_screenshot(parts[1])
	get_tree().quit()
