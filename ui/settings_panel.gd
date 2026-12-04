class_name SettingsPanel
extends Control
## Volume, motion and confirmation options. Used by the Settings screen and the in-game pause menu.

var _bars: Dictionary = {}


func _init(width: int = 300, with_fullscreen: bool = true) -> void:
	var y := 0
	y = _volume_row(y, "MUSIC", "music_volume", width)
	y = _volume_row(y, "SOUND", "sfx_volume", width)
	y = _toggle_row(y, "REDUCED MOTION", "reduced_motion", width)
	y = _toggle_row(y, "CONFIRM ATTACKS", "confirm_destructive", width)
	y = _toggle_row(y, "MEME VOICES", "meme_voice", width)       # these two only mute memes for THIS player
	y = _toggle_row(y, "MEME SOUNDS", "meme_sfx", width)
	if with_fullscreen and not OS.has_feature("web") and not OS.has_feature("mobile"):
		y = _fullscreen_row(y, width)
	custom_minimum_size = Vector2(width, y)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _label(text: String, y: int) -> void:
	var l := UIKit.label(text, "dark")
	l.position = Vector2(0, y + (UIKit.th(20) - 8) / 2)
	add_child(l)


func _volume_row(y: int, text: String, key: String, width: int) -> int:
	_label(text, y)
	var bh := UIKit.th(20)
	var minus := PixelButton.new("-", bh, bh)
	var plus := PixelButton.new("+", bh, bh)
	plus.position = Vector2(width - bh, y)
	minus.position = Vector2(width - bh - 4 - 80 - 4 - bh, y)
	add_child(minus)
	add_child(plus)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(80, bh)
	bar.size = Vector2(80, bh)
	bar.position = Vector2(width - bh - 4 - 80, y)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(func():
		var level := int(round(float(Settings.get_value(key)) * 10.0))
		bar.draw_rect(Rect2(0, (bh - 8) / 2, 80, 8), Color("2b1a14"))
		for i in 10:
			bar.draw_rect(Rect2(1 + i * 8, (bh - 8) / 2 + 1, 7, 6), Color("e8b23f") if i < level else Color("7a4a2c")))
	add_child(bar)
	_bars[key] = bar
	var step := func(delta: float):
		var cur := float(Settings.get_value(key))
		Settings.set_value(key, clampf(snappedf(cur + delta, 0.1), 0.0, 1.0))
		bar.queue_redraw()
		AudioManager.play("place")
	minus.pressed.connect(step.bind(-0.1))
	plus.pressed.connect(step.bind(0.1))
	return y + bh + 6


func _toggle_row(y: int, text: String, key: String, width: int) -> int:
	_label(text, y)
	var seg := SegRow.new(["OFF", "ON"], [false, true], bool(Settings.get_value(key)), 36, 20, 4)
	seg.position = Vector2(width - seg.size.x, y)
	seg.value_changed.connect(func(v): Settings.set_value(key, v))
	add_child(seg)
	return y + UIKit.th(20) + 6


func _fullscreen_row(y: int, width: int) -> int:
	_label("FULLSCREEN", y)
	var on := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	var seg := SegRow.new(["OFF", "ON"], [false, true], on, 36, 20, 4)
	seg.position = Vector2(width - seg.size.x, y)
	seg.value_changed.connect(func(v):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if v else DisplayServer.WINDOW_MODE_WINDOWED))
	add_child(seg)
	return y + UIKit.th(20) + 6
