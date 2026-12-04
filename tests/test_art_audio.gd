extends "res://tests/test_case.gd"
## Every script parses, every asset exists and has sane dimensions, audio and fonts are valid.

const SCRIPT_DIRS := ["res://core", "res://ui", "res://scenes", "res://autoload"]


func _walk(dir: String, ext: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_walk(dir + "/" + d, ext, out)


func _image(path: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(path))


func test_every_script_parses() -> void:
	var files: Array = []
	for d in SCRIPT_DIRS:
		_walk(d, ".gd", files)
	check(files.size() > 30, "found the game's scripts (%d)" % files.size())
	for f in files:
		var s = load(f)
		check(s != null and s is GDScript and s.can_instantiate(), "%s must parse" % f)


func test_sprite_sheets_are_whole_frames() -> void:
	var meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/meta.json"))
	check(meta != null, "meta.json readable")
	var count := 0
	for key in meta["sheets"]:
		var m: Dictionary = meta["sheets"][key]
		var img := _image("res://assets/%s.png" % key)
		check(img != null, "%s loads" % key)
		if img == null:
			continue
		count += 1
		eq(img.get_width(), int(m["frames"]) * int(m["w"]), "%s width is a whole number of frames" % key)
		eq(img.get_height(), int(m["h"]), "%s height" % key)
	check(count >= 39, "all sheets present (%d)" % count)


func test_characters_and_items_use_32px_frames() -> void:
	for who in ["daruma", "mochi"]:
		for anim in ["idle", "place", "hit", "cheer", "sad"]:
			var img := _image("res://assets/chars/%s_%s.png" % [who, anim])
			eq(img.get_height(), 32, "%s %s frame height" % [who, anim])
			eq(img.get_width() % 32, 0, "%s %s frame width" % [who, anim])
	for item in ["bomb", "extra", "laser", "demon", "shield", "swap", "freeze", "mystery"]:
		for kind in ["idle", "act"]:
			var img := _image("res://assets/items/%s_%s.png" % [item, kind])
			eq(img.get_height(), 32, "%s %s height" % [item, kind])
			eq(img.get_width() % 32, 0, "%s %s width" % [item, kind])


func test_board_tiles_exist_for_every_cell_size() -> void:
	for s in LayoutCalc.TILE_SIZES:
		var img := _image("res://assets/board/tiles_%d.png" % s)
		check(img != null, "tiles_%d exists" % s)
		eq(img.get_width(), s * 9, "tile sheet %d has nine frames" % s)
		eq(img.get_height(), s, "tile sheet %d height" % s)


func test_sprites_are_pixel_clean_no_blur() -> void:
	# Pixel art must use only opaque or fully transparent pixels (glow / shadow overlays excepted).
	for path in ["res://assets/chars/daruma_idle.png", "res://assets/chars/mochi_place.png", "res://assets/items/bomb_idle.png",
			"res://assets/items/freeze_act.png", "res://assets/fx/explosion.png"]:
		var img := _image(path)
		var soft := 0
		for y in img.get_height():
			for x in img.get_width():
				var a := img.get_pixel(x, y).a
				if a > 0.01 and a < 0.99:
					soft += 1
		eq(soft, 0, "%s has no semi-transparent (smoothed) pixels" % path)


func test_palette_stays_warm_and_limited() -> void:
	var colors := {}
	for path in ["res://assets/chars/daruma_idle.png", "res://assets/chars/mochi_idle.png", "res://assets/items/bomb_idle.png",
			"res://assets/board/tiles_36.png"]:
		var img := _image(path)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					colors[c.to_html(false)] = true
	check(colors.size() < 90, "a tight palette (%d colours across the core sprites)" % colors.size())


func test_fonts_load_and_measure_text() -> void:
	for kind in ["light", "dark", "light2", "dark2", "gold2"]:
		var f: Font = load("res://assets/fonts/font_%s.fnt" % kind)
		check(f != null, "font %s loads" % kind)
		var w := f.get_string_size("HELLO XO!", HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.FONT_SIZES[kind]).x
		check(w > 20, "font %s measures text (%f)" % [kind, w])


func test_audio_files_are_valid_wavs() -> void:
	for name in ["place", "invalid", "reveal", "bomb", "extra", "laser", "demon", "shield", "swap", "freeze", "mystery",
			"hit", "win", "lose", "draw", "click", "hover", "turn", "back", "music_menu", "music_game"]:
		var path := "res://assets/audio/%s.wav" % name
		var s = load(path)
		check(s is AudioStreamWAV, "%s imports as a WAV stream" % name)
		if s is AudioStreamWAV:
			check(s.get_length() > 0.03, "%s has audible length" % name)
	var m: AudioStreamWAV = load("res://assets/audio/music_game.wav")
	check(m.get_length() > 20.0, "music loops are long enough to not be repetitive (%f s)" % m.get_length())


func test_all_ui_screens_can_be_built() -> void:
	for screen in ["main_menu", "mode_select", "advanced_settings", "player_setup", "how_to_play", "match_history",
			"settings_screen", "game_screen"]:
		var s = load("res://scenes/%s.gd" % screen)
		check(s != null and s.can_instantiate(), "%s screen script loads" % screen)
