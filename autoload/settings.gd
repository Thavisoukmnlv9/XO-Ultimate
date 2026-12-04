extends Node
## Typed access to saved settings + input map setup (keyboard, touch/mouse, gamepad).

signal changed


func _ready() -> void:
	_register_inputs()


func get_value(key: String):
	return SaveManager.data.settings.get(key, SaveData.default_settings().get(key))


func set_value(key: String, value) -> void:
	SaveManager.data.settings[key] = value
	SaveManager.save()
	changed.emit()


var music_volume: float:
	get: return float(get_value("music_volume"))
	set(v): set_value("music_volume", clampf(v, 0.0, 1.0))

var sfx_volume: float:
	get: return float(get_value("sfx_volume"))
	set(v): set_value("sfx_volume", clampf(v, 0.0, 1.0))

var reduced_motion: bool:
	get: return bool(get_value("reduced_motion"))
	set(v): set_value("reduced_motion", v)

## This player's own switches for meme mode: they mute only here, whatever the room allows.
var meme_voice: bool:
	get: return bool(get_value("meme_voice"))
	set(v): set_value("meme_voice", v)

var meme_sfx: bool:
	get: return bool(get_value("meme_sfx"))
	set(v): set_value("meme_sfx", v)

var confirm_destructive: bool:
	get: return bool(get_value("confirm_destructive"))
	set(v): set_value("confirm_destructive", v)


func _register_inputs() -> void:
	_bind("pause", [_key(KEY_ESCAPE), _key(KEY_P), _joy(JOY_BUTTON_START)])
	var pad_buttons := [JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
	for i in 4:
		_bind("item_%d" % (i + 1), [_key(KEY_1 + i), _key(KEY_KP_1 + i), _joy(pad_buttons[i])])
	# WASD works alongside the arrow keys for moving the board cursor
	var pairs := {"ui_left": KEY_A, "ui_right": KEY_D, "ui_up": KEY_W, "ui_down": KEY_S}
	for action in pairs:
		InputMap.action_add_event(action, _key(pairs[action]))


func _bind(action: String, events: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for e in events:
		InputMap.action_add_event(action, e)


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	return e


func _joy(button: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button as JoyButton
	return e
