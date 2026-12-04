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
	Router.save_screenshot(parts[1])
	get_tree().quit()
