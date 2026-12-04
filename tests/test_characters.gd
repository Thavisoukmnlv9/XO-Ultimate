extends "res://tests/test_case.gd"
## The party roster: registry, generated atlases, animation player, the character picker, and the
## promise that characters are cosmetic (the same seed gives the same match whoever plays whom).

const VIEWPORTS := [
	Vector2i(640, 360), Vector2i(512, 384), Vector2i(683, 384), Vector2i(480, 300), Vector2i(800, 450),
	Vector2i(390, 844), Vector2i(320, 520), Vector2i(360, 640), Vector2i(384, 683),
]

var _meta: Dictionary = {}
var _frames_done: Array = []


func _load_meta() -> Dictionary:
	if _meta.is_empty():
		_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/meta.json"))
	return _meta


func _atlas(id: int) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(CharacterRegistry.atlas_path(id)))
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
	return img


## Raw RGBA bytes of one atlas frame.
func _frame(img: Image, col: int, row: int) -> PackedByteArray:
	var f := CharacterRegistry.FRAME
	return img.get_region(Rect2i(col * f.x, row * f.y, f.x, f.y)).get_data()


## Bounding box of the opaque pixels of RGBA bytes, or an empty Rect2i.
func _bbox(data: PackedByteArray) -> Rect2i:
	var f := CharacterRegistry.FRAME
	var x0 := f.x
	var y0 := f.y
	var x1 := -1
	var y1 := -1
	for y in f.y:
		for x in f.x:
			if data[(y * f.x + x) * 4 + 3] > 0:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	if x1 < 0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


# ------------------------------------------------------------------ registry
func test_roster_is_consistent() -> void:
	var defs := CharacterRegistry.all()
	eq(defs.size(), CharacterRegistry.COUNT, "one definition per character")
	eq(NetProtocol.AVATARS, CharacterRegistry.COUNT, "the network protocol accepts every character")
	var keys := {}
	for i in defs.size():
		var d: CharacterDef = defs[i]
		eq(d.id, i, "ids are the roster order (they are saved and sent over the network)")
		check(d.key != "" and not keys.has(d.key), "%s: key is unique" % d.key)
		keys[d.key] = true
		check(d.title == d.title.to_upper() and d.title != "", "%s: has an upper-case title" % d.key)
		check(d.blurb != "" and d.blurb == d.blurb.to_upper(), "%s: has an upper-case blurb" % d.key)
		check(d.voice_pitch > 0.4 and d.voice_pitch < 2.0, "%s: voice pitch is sane" % d.key)
		check(FileAccess.file_exists(CharacterRegistry.atlas_path(i)), "%s: atlas exists" % d.key)
		eq(CharacterRegistry.get_def(i), d, "get_def returns the same object")
	eq(CharacterRegistry.get_def(-5).id, 0, "ids below the range clamp")
	eq(CharacterRegistry.get_def(99).id, CharacterRegistry.COUNT - 1, "ids above the range clamp")
	for k in ["daruma", "mochi", "tanuki", "kitsune", "neko", "kappa", "oni", "slime", "ghost"]:
		check(keys.has(k), "%s is in the roster" % k)


func test_no_character_has_an_ability_yet() -> void:
	for d in CharacterRegistry.all():
		eq(d.ability, &"", "%s has no active ability (the hook exists, nothing uses it)" % d.key)


func test_the_rules_never_look_at_characters() -> void:
	var offenders: Array = []
	var files: Array = []
	for dir in ["res://core", "res://core/ai", "res://core/items"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				files.append(dir + "/" + f)
	files.append("res://net/match_host.gd")
	files.append("res://net/match_mirror.gd")
	check(files.size() > 15, "scanned the rule files (%d)" % files.size())
	for path in files:
		if path.ends_with("save_data.gd"):
			continue   # settings defaults (the player's profile avatar), not the rules
		var text := FileAccess.get_file_as_string(path)
		for word in ["CharacterRegistry", "CharacterDef", "avatar"]:
			if text.contains(word):
				offenders.append("%s mentions %s" % [path, word])
	check(offenders.is_empty(), "characters stay out of the rules: %s" % str(offenders))


# ------------------------------------------------------------------ assets
func test_atlases_match_the_registry() -> void:
	var meta := _load_meta()
	check(meta.has("chars"), "meta.json describes the character atlases")
	var m: Dictionary = meta["chars"]
	eq(int(m["w"]), CharacterRegistry.FRAME.x, "frame width")
	eq(int(m["h"]), CharacterRegistry.FRAME.y, "frame height")
	eq(int(m["cols"]), CharacterRegistry.COLUMNS, "columns")
	eq(m["roster"].size(), CharacterRegistry.COUNT, "roster length in meta")
	for i in CharacterRegistry.COUNT:
		eq(str(m["roster"][i]), CharacterRegistry.key_of(i), "meta roster order matches the registry")
	eq(m["anims"].size(), CharacterRegistry.ANIMS.size(), "same number of animations")
	for name in CharacterRegistry.ANIMS:
		check(m["anims"].has(name), "%s is in the meta" % name)
		if m["anims"].has(name):
			eq(int(m["anims"][name]["row"]), int(CharacterRegistry.ANIMS[name][0]), "%s row" % name)
			eq(int(m["anims"][name]["frames"]), int(CharacterRegistry.ANIMS[name][1]), "%s frame count" % name)
	eq(m["emotes"], CharacterRegistry.EMOTES, "emote names")
	var av = meta["sheets"]["ui/avatars"]
	eq(int(av["frames"]), CharacterRegistry.COUNT, "one portrait per character")
	for id in CharacterRegistry.COUNT:
		var img := _atlas(id)
		check(img != null, "%s atlas loads" % CharacterRegistry.key_of(id))
		if img == null:
			continue
		eq(img.get_width(), CharacterRegistry.COLUMNS * CharacterRegistry.FRAME.x, "%s atlas width" % CharacterRegistry.key_of(id))
		eq(img.get_height(), CharacterRegistry.ANIMS.size() * CharacterRegistry.FRAME.y, "%s atlas height" % CharacterRegistry.key_of(id))


func test_atlas_frames_are_clean_and_unclipped() -> void:
	var f := CharacterRegistry.FRAME
	for id in CharacterRegistry.COUNT:
		var key := CharacterRegistry.key_of(id)
		var img := _atlas(id)
		if img == null:
			check(false, "%s atlas missing" % key)
			continue
		var data := img.get_data()
		var soft := 0
		for p in range(3, data.size(), 4):
			if data[p] != 0 and data[p] != 255:
				soft += 1
		eq(soft, 0, "%s: no anti-aliased pixels" % key)
		for name in CharacterRegistry.ANIMS:
			var row := int(CharacterRegistry.ANIMS[name][0])
			var n := int(CharacterRegistry.ANIMS[name][1])
			for col in CharacterRegistry.COLUMNS:
				var box := _bbox(_frame(img, col, row))
				if col < n:
					check(box.size != Vector2i.ZERO, "%s %s frame %d is drawn" % [key, name, col])
					check(box.position.x >= 1 and box.position.y >= 1 and box.end.x <= f.x - 1 and box.end.y <= f.y - 1,
							"%s %s frame %d keeps a 1px margin (box %s)" % [key, name, col, str(box)])
				else:
					check(box.size == Vector2i.ZERO, "%s %s: spare column %d is empty" % [key, name, col])


func test_characters_look_different_and_animations_move() -> void:
	var portraits := Image.load_from_file(ProjectSettings.globalize_path("res://assets/ui/avatars.png"))
	portraits.convert(Image.FORMAT_RGBA8)
	var seen := {}
	for id in CharacterRegistry.COUNT:
		var p := portraits.get_region(Rect2i(id * 32, 0, 32, 32)).get_data()
		check(not seen.has(p), "%s portrait is unique" % CharacterRegistry.key_of(id))
		seen[p] = true
		var key := CharacterRegistry.key_of(id)
		var img := _atlas(id)
		if img == null:
			continue
		var idle0 := _frame(img, 0, 0)
		for name in CharacterRegistry.ANIMS:
			var row := int(CharacterRegistry.ANIMS[name][0])
			var n := int(CharacterRegistry.ANIMS[name][1])
			var distinct := {}
			for col in n:
				distinct[_frame(img, col, row)] = true
			if name == "idle":
				check(distinct.size() >= 3, "%s idle has at least 3 different frames (%d)" % [key, distinct.size()])
			else:
				check(distinct.size() >= mini(n, 6) - 1 or distinct.size() == n, "%s %s frames mostly differ (%d of %d)" % [key, name, distinct.size(), n])
				check(not distinct.has(idle0) or name == "emote", "%s %s is not just the idle pose" % [key, name])
	var base := {}
	for id in CharacterRegistry.COUNT:
		var img := _atlas(id)
		if img != null:
			var b := _frame(img, 0, 0)
			check(not base.has(b), "%s idle differs from every other character" % CharacterRegistry.key_of(id))
			base[b] = true


# ------------------------------------------------------------------ the sprite player
func _on_finished(anim: String) -> void:
	_frames_done.append(anim)


func test_sprite_plays_every_animation_then_returns_to_idle() -> void:
	for id in [0, 4, 8]:
		var s := CharacterSprite.new(id)
		s.finished.connect(_on_finished)
		eq(s.character, id, "character is set")
		check(s.texture != null, "atlas texture is loaded")
		eq(s.hframes, CharacterRegistry.COLUMNS, "atlas columns")
		eq(s.vframes, CharacterRegistry.ANIMS.size(), "atlas rows")
		for name in ["hop", "place", "attack", "damage", "victory", "defeat"]:
			_frames_done.clear()
			s.play(name)
			eq(s.anim, name, "%s starts" % name)
			var row := int(CharacterRegistry.ANIMS[name][0])
			var t := 0
			while _frames_done.is_empty() and t < 600:
				s._process(1.0 / 60.0)
				check(int(s.frame / CharacterRegistry.COLUMNS) == row or not _frames_done.is_empty(), "%s stays on its row" % name)
				t += 1
			eq(_frames_done, [name], "%s finishes exactly once" % name)
			eq(s.anim, "idle", "%s hands back to idle" % name)
		s.play("victory", true)
		for t in 400:
			s._process(1.0 / 30.0)
		eq(s.anim, "victory", "a looping animation keeps going")
		s.play("no-such-animation")
		eq(s.anim, "idle", "an unknown animation falls back to idle")
		s.set_character(2)
		eq(s.character, 2, "set_character switches")
		eq(s.anim, "idle", "and starts idle")
		s.free()


func test_emotes_use_their_own_frames() -> void:
	var s := CharacterSprite.new(1)
	s.finished.connect(_on_finished)
	var row := int(CharacterRegistry.ANIMS["emote"][0])
	for i in CharacterRegistry.EMOTES.size():
		_frames_done.clear()
		var wanted: Array = CharacterRegistry.emote_frames(CharacterRegistry.EMOTES[i])
		eq(wanted, [i * 2, i * 2 + 1], "%s uses frames %d and %d" % [CharacterRegistry.EMOTES[i], i * 2, i * 2 + 1])
		s.emote(CharacterRegistry.EMOTES[i], 0.5)
		var seen := {}
		var t := 0
		while _frames_done.is_empty() and t < 300:
			s._process(1.0 / 60.0)
			if _frames_done.is_empty():
				seen[s.frame - row * CharacterRegistry.COLUMNS] = true
			t += 1
		for fr in seen:
			check(wanted.has(fr), "%s only shows its own frames (saw %d)" % [CharacterRegistry.EMOTES[i], fr])
		eq(_frames_done, ["emote"], "%s ends" % CharacterRegistry.EMOTES[i])
	s.free()


func test_frame_index_maths() -> void:
	eq(CharacterRegistry.frame_index("idle", 0), 0, "idle starts the atlas")
	eq(CharacterRegistry.frame_index("hop", 0), 8, "hop is row 1")
	eq(CharacterRegistry.frame_index("emote", 7), 7 * 8 + 7, "last emote frame")
	eq(CharacterRegistry.frame_index("idle", 99), 3, "frames clamp to the animation")
	eq(CharacterRegistry.frames_of("nothing"), 0, "unknown animation has no frames")
	eq(CharacterRegistry.has_anim("attack"), true, "attack exists")


# ------------------------------------------------------------------ the picker
func _drop(s: Node) -> void:
	Router.remove_child(s)
	s.free()


var _picked: Array = []
var _closed: int = 0


func test_picker_fits_every_viewport_and_respects_taken_characters() -> void:
	for vp in VIEWPORTS:
		Router.vp = vp
		UIKit.touch = vp.y > vp.x
		_picked.clear()
		var p := CharacterPicker.new(vp, 2, {3: 1, 5: 4})
		p.picked.connect(func(id: int): _picked.append(id))
		p.closed.connect(func(): _closed += 1)
		Router.add_child(p)
		var panel: Control = p._panel
		var r := Rect2(panel.global_position, panel.size)
		check(Rect2(Vector2.ZERO, Vector2(vp)).encloses(r), "picker fits %s (%s)" % [str(vp), str(r)])
		eq(p._cells.size(), CharacterRegistry.COUNT, "a cell for every character at %s" % str(vp))
		for id in p._cells:
			var b: Control = p._cells[id]
			var br := Rect2(panel.global_position + b.position, b.size)
			check(r.encloses(br), "cell %d is inside the panel at %s" % [id, str(vp)])
			if vp.y > vp.x:
				check(b.size.y >= 44.0, "cell %d is a comfortable touch target at %s" % [id, str(vp)])
		for c in panel.get_children():
			if c is PixelButton and vp.y > vp.x:
				check(c.size.y >= 44.0, "button '%s' is 44 px at %s" % [c.text, str(vp)])
		eq(p.selected(), 2, "starts on your current character")
		check(p._pick.text == "KEEP", "picking your own is KEEP")
		p._select(3)
		check(p.is_taken(3) and p._pick.disabled, "a character in use cannot be picked")
		p._on_pick()
		eq(_picked.size(), 0, "a taken character is never reported")
		p._select(4)
		check(not p._pick.disabled and p._pick.text == "PICK", "a free character can be picked")
		_picked.clear()
		_closed = 0
		p._on_pick()
		eq(_picked, [4], "the pick is reported once")
		eq(_closed, 1, "and the picker closes")
		_drop(p)
	UIKit.touch = false


func test_picker_without_taken_characters_allows_all() -> void:
	var p := CharacterPicker.new(Vector2i(640, 360), 0, {})
	Router.vp = Vector2i(640, 360)
	Router.add_child(p)
	for id in CharacterRegistry.COUNT:
		p._select(id, false)
		check(not p._pick.disabled, "%s can be picked when copies are allowed" % CharacterRegistry.key_of(id))
	_drop(p)


# ------------------------------------------------------------------ characters are cosmetic
func _run_party(rules: RuleSet, ai_seed: int) -> String:
	var c := GameController.new(rules.config)
	var ais := {}
	for p in range(1, rules.config.players + 1):
		ais[p] = PartyAI.new(PartyAI.Level.NORMAL, ai_seed + p)
	var guard := rules.config.cell_count() * 6 + 20
	var steps := 0
	while not c.state.is_over() and steps < guard:
		steps += 1
		var me := c.current_player()
		var act: Dictionary = ais[me].choose_action(c.public_view())
		if int(act["item"]) >= 0:
			c.use_item(int(act["item"]), act["targets"])
			if c.state.is_over() or c.current_player() != me:
				continue
		c.place(int(act["cell"]))
	return JSON.stringify(c.state.to_dict(), "", true)


func test_same_seed_same_match_whatever_the_characters() -> void:
	for preset in ["CHAOS PARTY", "CLASSIC BATTLE"]:
		var results: Array = []
		for variant in 3:
			var r := RuleSet.builtin(preset)
			r.config.players = 4
			r.config.board_size = 10
			r.config.win_length = 4
			r.config.seed_value = 20241204
			match variant:
				1:
					r.characters["allow_duplicates"] = true
				2:
					r.characters["allow_duplicates"] = true
					r.characters["picks"] = [8, 8, 8, 8]
			var cfg_text := JSON.stringify(r.config.to_dict(), "", true)
			results.append([cfg_text, _run_party(r, 77)])
		eq(results[0][0], results[1][0], "%s: the character settings do not change the config" % preset)
		eq(results[0][0], results[2][0], "%s: nor do the character choices" % preset)
		check(results[0][1] != "", "%s: the match ran" % preset)
		eq(results[0][1], results[1][1], "%s: identical final state, copies allowed" % preset)
		eq(results[0][1], results[2][1], "%s: identical final state, everybody is a ghost" % preset)


## Every character has a tile in the LAN menu's avatar grid, inside its panel, on every viewport.
func test_lan_menu_avatar_grid_fits() -> void:
	for vp in VIEWPORTS:
		var s: Control = load("res://scenes/lan_menu.gd").new()
		Router.vp = vp
		UIKit.touch = vp.y > vp.x
		s.size = Vector2(vp)
		Router.add_child(s)
		var found := 0
		var stack: Array = [s]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is NinePatchRect:
				var tiles := n.get_children().filter(func(c): return c is PixelButton)
				if tiles.size() == CharacterRegistry.COUNT:
					found = tiles.size()
					for t in tiles:
						check(Rect2(Vector2.ZERO, n.size).encloses(Rect2(t.position, t.size)), "%s: avatar tile %s inside its panel %s" % [str(vp), str(Rect2(t.position, t.size)), str(n.size)])
			stack.append_array(n.get_children())
		eq(found, CharacterRegistry.COUNT, "%s: one tile per character" % str(vp))
		Router.remove_child(s)
		s.free()
