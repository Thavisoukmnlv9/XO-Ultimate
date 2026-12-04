extends "res://tests/test_case.gd"
## Meme Party: the director (language, frequency, cooldowns, priority, queue), the generated voices,
## the audio bus / voice priority rules, the Thai font and shaper, the popup layer (never takes input,
## fits every viewport), per-player mutes, and the promise that memes never change a match.

const VIEWPORTS := [
	Vector2i(640, 360), Vector2i(512, 384), Vector2i(683, 384), Vector2i(480, 300), Vector2i(800, 450),
	Vector2i(390, 844), Vector2i(320, 520), Vector2i(360, 640), Vector2i(384, 683),
]


# ------------------------------------------------------------------ helpers
func _line(id: String, text: String = "HI", emote: String = "laugh") -> Dictionary:
	return {"id": id, "text": text, "emote": emote, "sfx": "hit", "contour": "rise"}


## A small hand-made event table: every event with chance 1 so tests are exact.
func _events(cooldown: float = 5.0) -> Dictionary:
	var prio := {"collect_item": 2, "use_item": 3, "attack": 6, "attacked": 7, "lose_symbol": 4, "shield": 5,
		"trap": 8, "invalid_move": 1, "win": 10, "lose": 9}
	var ev := {}
	for k in prio:
		ev[k] = {"priority": prio[k], "chance": 1.0, "cooldown": cooldown, "lines": {
			"en": [_line(k + "_en1", "ENGLISH ONE"), _line(k + "_en2", "ENGLISH TWO"), _line(k + "_en3", "ENGLISH THREE")],
			"th": [_line(k + "_th1", "สวัสดี"), _line(k + "_th2", "เก่งมาก"), _line(k + "_th3", "ไปเลย")]}}
	return MemeDirector.validate_events({"events": ev})


func _director(lang: String = "mix", freq: int = 3, seed_value: int = 5, secs: float = 2.0, cooldown: float = 5.0) -> MemeDirector:
	return MemeDirector.new({"enabled": true, "language": lang, "frequency": freq, "popup_seconds": secs,
		"animations": true, "voice": true, "sfx": true}, seed_value, _events(cooldown))


func _rules(on: bool = true, lang: String = "en", freq: int = 3) -> RuleSet:
	var r := RuleSet.builtin("CHAOS PARTY")
	r.meme["enabled"] = on
	r.meme["language"] = lang
	r.meme["frequency"] = freq
	return r


# ------------------------------------------------------------------ director: language, frequency
func test_language_selection() -> void:
	for lang in ["en", "th"]:
		var d := _director(lang)
		var t := 0.0
		for i in 60:
			var m := d.trigger("collect_item", 1, 0, t)
			if not m.is_empty():
				eq(m["lang"], lang, "only %s lines are used" % lang)
			t += 20.0
			d.reset()
	# a language with no line for an event falls back to the other one
	var only_en := {"events": {"win": {"priority": 10, "chance": 1.0, "cooldown": 1.0, "lines": {"en": [_line("w1")], "th": []}}}}
	var d2 := MemeDirector.new({"enabled": true, "language": "th", "frequency": 3}, 1, MemeDirector.validate_events(only_en))
	eq(d2.trigger("win", 1, 0, 0.0).get("lang", ""), "en", "falls back to English when Thai has no line")


func test_random_mix_uses_both() -> void:
	var d := _director("mix", 3, 11)
	var seen := {}
	var t := 0.0
	for i in 80:
		var m := d.trigger("collect_item", 1, 0, t)
		if not m.is_empty():
			seen[m["lang"]] = int(seen.get(m["lang"], 0)) + 1
		t += 20.0
		d.reset()
	check(seen.has("en") and seen.has("th"), "mix shows both languages")
	check(int(seen["en"]) > 15 and int(seen["th"]) > 15, "and neither one is rare: %s" % str(seen))


func test_off_and_frequency_zero_are_silent() -> void:
	var off := MemeDirector.new({"enabled": false, "language": "en", "frequency": 3}, 1, _events())
	eq(off.trigger("win", 1, 0, 0.0), {}, "disabled: nothing, not even a win")
	var zero := MemeDirector.new({"enabled": true, "language": "en", "frequency": 0}, 1, _events())
	eq(zero.trigger("win", 1, 0, 0.0), {}, "frequency 0: nothing")
	check(not zero.is_on(), "frequency 0 counts as off")


func test_frequency_scales_how_often() -> void:
	var counts := []
	for f in [1, 2, 3]:
		var d := MemeDirector.new({"enabled": true, "language": "en", "frequency": f}, 3, MemeDirector.validate_events({"events": {
			"attack": {"priority": 6, "chance": 1.0, "cooldown": 0.0, "lines": {"en": [_line("a1"), _line("a2")], "th": []}}}}))
		var n := 0
		for i in 400:
			d.reset()
			if not d.trigger("attack", 1, 0, float(i) * 10.0).is_empty():
				n += 1
		counts.append(n)
	check(counts[0] < counts[1] and counts[1] < counts[2], "higher frequency fires more: %s" % str(counts))
	eq(counts[2], 400, "high frequency with chance 1 always fires")


func test_win_and_lose_always_fire() -> void:
	var d := MemeDirector.new({"enabled": true, "language": "en", "frequency": 1}, 2, MemeDirector.validate_events({"events": {
		"win": {"priority": 10, "chance": 0.01, "cooldown": 99.0, "lines": {"en": [_line("w")], "th": []}},
		"lose": {"priority": 9, "chance": 0.01, "cooldown": 99.0, "lines": {"en": [_line("l")], "th": []}}}}))
	for i in 20:
		d.reset()
		check(not d.trigger("win", 1, 0, float(i)).is_empty(), "win always happens")
		d.reset()
		check(not d.trigger("lose", 2, 0, float(i)).is_empty(), "lose always happens")


# ------------------------------------------------------------------ director: cooldowns, priority, queue
func test_event_cooldown() -> void:
	var d := _director("en", 3, 1, 1.0, 5.0)
	check(not d.trigger("collect_item", 1, 0, 0.0).is_empty(), "first time shows")
	eq(d.trigger("collect_item", 1, 0, 2.5), {}, "the same event inside its cooldown is skipped")
	eq(d.queued(), 0, "a cooled-down event is dropped, not queued")
	check(not d.trigger("collect_item", 1, 0, 6.0).is_empty(), "after the cooldown it shows again")


func test_global_gap_skips_and_busy_queues() -> void:
	var d := _director("en", 3, 1, 1.0)       # high frequency: gap 1.4 s, popups 1 s
	check(not d.trigger("use_item", 1, 0, 0.0).is_empty(), "first meme shows")
	eq(d.trigger("shield", 2, 0, 1.2), {}, "the popup is over but the gap is not: skipped")
	eq(d.queued(), 0, "and not queued (it would only be stale later)")
	check(not d.trigger("shield", 2, 0, 1.5).is_empty(), "after the gap it shows")
	# while a popup is showing, less important events wait their turn
	d.trigger("collect_item", 3, 0, 1.6)
	eq(d.queued(), 1, "queued behind the showing meme")
	check(not d.tick(2.6).is_empty(), "released as soon as the popup is over")


func test_priority_interrupts_and_lower_waits() -> void:
	var d := _director("en", 3, 1, 2.0)
	var low := d.trigger("collect_item", 1, 0, 0.0)
	check(not low.is_empty(), "low priority shows first")
	eq(low["interrupt"], false, "nothing to interrupt")
	var high := d.trigger("trap", 2, 0, 0.5)
	check(not high.is_empty(), "a more important meme takes over")
	eq(high["interrupt"], true, "and says so")
	eq(high["event"], "trap", "the trap")
	eq(d.trigger("use_item", 3, 0, 1.0), {}, "a lesser one does not interrupt")
	eq(d.queued(), 1, "it waits in the queue")
	check(d.playing(1.0), "the trap is still showing")


func test_simultaneous_events_one_winner_rest_queued_by_priority() -> void:
	var d := _director("en", 3, 1, 1.0)
	var a := d.trigger("collect_item", 1, 0, 0.0)          # prio 2, shows
	var b := d.trigger("attack", 2, 0, 0.0)                # prio 6, interrupts at the same instant
	var c := d.trigger("use_item", 3, 0, 0.0)              # prio 3, queued
	var e := d.trigger("shield", 4, 0, 0.0)                # prio 5, queued
	var f := d.trigger("lose_symbol", 5, 0, 0.0)           # prio 4, queue is full: the weakest goes
	check(not a.is_empty() and not b.is_empty(), "the first two show in order")
	eq(c, {}, "queued")
	eq(e, {}, "queued")
	eq(f, {}, "queued or dropped")
	check(d.queued() <= MemeDirector.QUEUE_MAX, "the queue is capped")
	# when the attack is over the most important waiting meme comes out first
	var next := d.tick(1.1)
	eq(next.get("event", ""), "shield", "the highest priority waiting event goes first")
	eq(d.tick(1.5), {}, "the next one waits for the shield to finish")
	eq(d.tick(2.2).get("event", ""), "", "and is gone by then: too stale")


func test_stale_queue_entries_expire() -> void:
	var d := _director("en", 3, 1, 3.0)
	d.trigger("trap", 1, 0, 0.0)
	d.trigger("use_item", 2, 0, 0.1)
	eq(d.queued(), 1, "queued")
	eq(d.tick(3.1 + MemeDirector.QUEUE_LIFE), {}, "it waited too long and is gone")
	eq(d.queued(), 0, "queue emptied")


func test_lines_do_not_repeat_too_soon() -> void:
	var d := _director("en", 3, 9, 0.5, 0.0)
	var ids: Array = []
	var t := 0.0
	for i in 6:
		var m := d.trigger("collect_item", 1, 0, t)
		if not m.is_empty():
			ids.append(m["id"])
		t += 30.0
	check(ids.size() >= 3, "got lines")
	for i in range(0, ids.size() - 1):
		check(ids[i] != ids[i + 1], "no line twice in a row: %s" % str(ids))
		if i + 2 < ids.size():
			check(ids[i] != ids[i + 2], "none within two uses (only 3 lines exist): %s" % str(ids))


func test_validate_events_cleans_bad_data() -> void:
	var bad := {"events": {
		"win": {"priority": 99, "chance": 7.0, "cooldown": -3.0, "lines": {"en": [{"id": "x", "text": "OK", "emote": "love", "sfx": "win", "contour": "rise"}, {"id": "", "text": "no id"}, "junk"], "fr": [_line("f")]}},
		"nonsense": {"priority": 1, "chance": 1.0, "cooldown": 1.0, "lines": {"en": [_line("z")]}},
		"attack": "not a dict"}}
	var out := MemeDirector.validate_events(bad)
	check(out.has("win"), "the valid event stays")
	check(not out.has("nonsense"), "unknown events are dropped")
	check(not out.has("attack"), "garbage is dropped")
	var w: Dictionary = out["win"]
	check(float(w["chance"]) <= 1.0 and float(w["cooldown"]) >= 0.0, "numbers are clamped")
	eq(w["lines"]["en"].size(), 1, "only the well-formed line survives")
	check(not w["lines"].has("fr"), "unknown languages are dropped")
	eq(MemeDirector.validate_events({}), {}, "an empty file is empty")
	eq(MemeDirector.validate_events({"events": 5}), {}, "a wrong shape is empty")


func test_shipped_lines_are_complete_and_drawable() -> void:
	var ev := MemeDirector.load_events()
	for e in MemeDirector.EVENTS:
		check(ev.has(e), "memes.json has %s" % e)
	var ids := {}
	for e in ev:
		for lang in ["en", "th"]:
			check(ev[e]["lines"][lang].size() >= 3, "%s has 3+ %s lines" % [e, lang])
			for l in ev[e]["lines"][lang]:
				check(not ids.has(l["id"]), "unique line id %s" % l["id"])
				ids[l["id"]] = true
				check(CharacterRegistry.EMOTES.has(l["emote"]), "%s: known emote" % l["id"])
				check(l["contour"] in ["flat", "rise", "fall", "wave", "shout"], "%s: known contour" % l["id"])
				check(ResourceLoader.exists("res://assets/audio/%s.wav" % l["sfx"]), "%s: sfx %s exists" % [l["id"], l["sfx"]])
				if lang == "th":
					eq(ThaiShaper.missing(l["text"]), [], "%s: every Thai letter has a glyph" % l["id"])
					check(ThaiShaper.is_thai(l["text"]), "%s: is Thai" % l["id"])
				else:
					check(not ThaiShaper.is_thai(l["text"]), "%s: English line has no Thai" % l["id"])
					for i in l["text"].length():
						var ch: String = l["text"][i].to_upper()
						check(ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 !?.,'-:", "%s: '%s' exists in the pixel font" % [l["id"], ch])


func test_user_lines_can_replace_an_event() -> void:
	# merge rule: a user file replaces the lines of the events and languages it names
	var base := MemeDirector.validate_events({"events": {"win": {"priority": 10, "chance": 1.0, "cooldown": 1.0,
		"lines": {"en": [_line("a")], "th": [_line("b", "สวัสดี")]}}}})
	var extra := MemeDirector.validate_events({"events": {"win": {"priority": 10, "chance": 1.0, "cooldown": 1.0,
		"lines": {"en": [_line("mine", "MINE")], "th": []}}}})
	for ev in extra:
		for lang in extra[ev]["lines"]:
			if not extra[ev]["lines"][lang].is_empty():
				base[ev]["lines"][lang] = extra[ev]["lines"][lang]
	eq(base["win"]["lines"]["en"][0]["id"], "mine", "English replaced")
	eq(base["win"]["lines"]["th"][0]["id"], "b", "Thai kept (the user file named no Thai lines)")


# ------------------------------------------------------------------ voices
func test_voice_render_is_deterministic_and_audible() -> void:
	check(VoiceBabbler.has_bank("daruma"), "bank shipped")
	var a := VoiceBabbler.render("daruma", "attack_en1", "CAN'T TOUCH ME!", "shout")
	var b := VoiceBabbler.render("daruma", "attack_en1", "CAN'T TOUCH ME!", "shout")
	check(a.size() > 4000, "has some length (%d samples)" % a.size())
	check(a == b, "same line, same voice, same sound")
	var peak := 0
	for v in a:
		peak = maxi(peak, absi(v))
	check(peak > 3000 and peak <= 32767, "audible and not clipping (peak %d)" % peak)
	var other := VoiceBabbler.render("mochi", "attack_en1", "CAN'T TOUCH ME!", "shout")
	check(other != a, "another character sounds different")
	var rising := VoiceBabbler.render("daruma", "x1", "WHAT IS THAT", "rise")
	var falling := VoiceBabbler.render("daruma", "x1", "WHAT IS THAT", "fall")
	check(rising != falling, "the contour changes the sound")
	check(VoiceBabbler.contour_pitch("rise", 4, 5) > VoiceBabbler.contour_pitch("rise", 0, 5), "rise goes up")
	check(VoiceBabbler.contour_pitch("fall", 4, 5) < VoiceBabbler.contour_pitch("fall", 0, 5), "fall goes down")
	check(VoiceBabbler.syllable_count("HI") >= 2, "short lines still get two syllables")
	check(VoiceBabbler.syllable_count("THIS IS A VERY LONG LINE OF TEXT THAT GOES ON") <= 10, "long lines are capped")
	check(VoiceBabbler.syllable_count("สวัสดีทุกคนครับผม") >= 4, "Thai counts consonants")


func test_every_character_has_a_voice() -> void:
	for i in CharacterRegistry.COUNT:
		var key := CharacterRegistry.key_of(i)
		check(VoiceBabbler.has_bank(key), "%s has a voice bank" % key)
		var s := VoiceBabbler.build(key, "t1", "HELLO", "flat")
		check(s != null and s.data.size() > 4000, "%s builds a stream" % key)
		eq(s.mix_rate, VoiceBabbler.SAMPLE_RATE, "sample rate")
	eq(VoiceBabbler.render("nobody", "t", "HI", "flat").size(), 0, "an unknown voice is silent, not a crash")
	eq(VoiceBabbler.override_stream("en", "no_such_line_id_ever"), null, "no recording dropped in: use the babble")


# ------------------------------------------------------------------ Thai font
func test_thai_shaper_stacks_marks() -> void:
	var m := ThaiShaper.meta()
	check(m["glyphs"].size() > 70, "font has glyphs (%d)" % m["glyphs"].size())
	# เก่ง : leading vowel + consonant with a tone mark above + consonant
	var l := ThaiShaper.layout("เก่ง")
	var g: Array = l["glyphs"]
	eq(g.size(), 4, "four drawn glyphs")
	eq(int(g[0]["cp"]), 0x0E40, "the leading vowel is drawn first, left of its consonant")
	check(int(g[0]["x"]) < int(g[1]["x"]), "and stays left")
	var tone: Dictionary = g[2]
	eq(int(tone["cp"]), 0x0E48, "the tone mark")
	eq(int(tone["x"]) >= int(g[1]["x"]) and int(tone["x"]) < int(g[1]["x"]) + 8, true, "sits over the consonant, not beside it")
	check(int(tone["y"]) < 6, "above the consonant body (row %d)" % int(tone["y"]))
	# above vowel + tone mark stack: the tone mark rides higher than the vowel
	var st: Array = ThaiShaper.layout("ที่")["glyphs"]
	var vowel_y := -1
	var tone_y := -1
	for gl in st:
		if int(gl["cp"]) == 0x0E35:
			vowel_y = int(gl["y"])
		if int(gl["cp"]) == 0x0E48:
			tone_y = int(gl["y"])
	check(vowel_y >= 0 and tone_y >= 0 and tone_y < vowel_y, "tone mark above the vowel (%d < %d)" % [tone_y, vowel_y])
	# below vowel goes under the body
	var bl: Array = ThaiShaper.layout("คุ")["glyphs"]
	check(int(bl[1]["y"]) >= 14, "ุ is below the letter (row %d)" % int(bl[1]["y"]))
	# sara am = nikhahit over the consonant + a spacing aa
	var am: Array = ThaiShaper.layout("น้ำ")["glyphs"]
	var cps := []
	for gl in am:
		cps.append(int(gl["cp"]))
	check(0x0E4D in cps and 0x0E32 in cps and 0x0E49 in cps, "ำ becomes ํ + า and keeps its tone mark")
	# marks never add width
	eq(ThaiShaper.layout("ก")["width"] < ThaiShaper.layout("ก้")["width"] + 1, true, "marks take no width")
	eq(ThaiShaper.layout("ก")["width"], ThaiShaper.layout("ก้")["width"], "exactly none")
	# tall consonants lift the marks
	var flat_y: int = int(ThaiShaper.layout("ก้")["glyphs"][1]["y"])
	var tall_y: int = int(ThaiShaper.layout("ป้")["glyphs"][1]["y"])
	check(tall_y < flat_y, "marks sit higher on a tall letter (%d < %d)" % [tall_y, flat_y])
	# unknown glyphs are reported, not drawn
	eq(ThaiShaper.missing("ก😀").size(), 1, "an emoji is missing")
	eq(ThaiShaper.layout("")["width"], 0, "empty text")


func test_pixel_text_measures_and_never_takes_input() -> void:
	var t := PixelText.new()
	t.text = "สวัสดี"
	t.scale_px = 2
	eq(t.mouse_filter, Control.MOUSE_FILTER_IGNORE, "ignores the mouse")
	check(t.size.x > 20 and t.size.y > 20, "has a size")
	check(PixelText.fit_scale("สวัสดีทุกคนครับผมวันนี้อากาศดี", 120, 3) < 3, "long text shrinks to fit")
	eq(PixelText.fit_scale("ก", 400, 3), 3, "short text keeps the big size")
	t.free()


# ------------------------------------------------------------------ popups
func _layer(vp: Vector2i, rules: RuleSet, seed_value: int = 4) -> MemeLayer:
	var layer := MemeLayer.new()
	layer.auto_clock = false
	layer.clock = 0.0
	layer.size = Vector2(vp)
	var av := []
	for i in 8:
		av.append(i)
	layer.configure(rules, av, Rect2(4, 40, vp.x - 8, vp.y - 80), MemeDirector.new(rules.meme, seed_value, _events()))
	Router.add_child(layer)
	return layer


func _all_ignore(n: Node) -> bool:
	if n is Control and (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	for c in n.get_children():
		if not _all_ignore(c):
			return false
	return true


func test_popup_never_blocks_input_and_fits_every_viewport() -> void:
	for lang in ["en", "th"]:
		for vp in VIEWPORTS:
			var layer := _layer(vp, _rules(true, lang))
			layer.event("collect_item", 1)
			check(layer.bubble() != null, "%s %s: a popup appeared" % [lang, str(vp)])
			if layer.bubble() != null:
				check(_all_ignore(layer), "%s %s: every node ignores the mouse" % [lang, str(vp)])
				var r := Rect2(layer.bubble().position, layer.bubble().size)
				check(layer.area.encloses(r), "%s %s: bubble %s stays inside %s" % [lang, str(vp), str(r), str(layer.area)])
				for ch in layer.bubble().get_children():
					if ch is CharacterSprite:
						var fr := Rect2(ch.position, CharacterSprite.frame_size())
						check(Rect2(Vector2.ZERO, layer.bubble().size).encloses(fr), "%s %s: the face %s sits inside its panel" % [lang, str(vp), str(fr)])
					elif ch is PixelText or ch is Label:
						check(Rect2(Vector2.ZERO, layer.bubble().size).encloses(Rect2(ch.position, ch.size)), "%s %s: the text sits inside its panel" % [lang, str(vp)])
			eq(layer.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the layer itself ignores the mouse")
			Router.remove_child(layer)
			layer.free()


func test_popup_shows_then_hides() -> void:
	var layer := _layer(Vector2i(640, 360), _rules(true, "en"))
	layer.event("attack", 2)
	check(layer.bubble() != null, "shown")
	eq(layer.current.get("seat", 0), 2, "for seat 2")
	layer.advance(0.5)
	check(layer.bubble() != null, "still there at 0.5 s")
	layer.advance(5.0)
	check(layer.bubble() == null, "gone after the popup time")
	eq(layer.current, {}, "and nothing is current")
	Router.remove_child(layer)
	layer.free()


func test_popup_off_when_room_has_memes_off() -> void:
	var layer := _layer(Vector2i(640, 360), _rules(false))
	layer.event("win", 1)
	check(layer.bubble() == null, "nothing shows")
	eq(layer.shown_count, 0, "nothing counted")
	Router.remove_child(layer)
	layer.free()


func test_each_player_can_mute_their_own_memes() -> void:
	var saved_v := Settings.meme_voice
	var saved_s := Settings.meme_sfx
	var r := _rules(true, "en")
	var layer := _layer(Vector2i(640, 360), r)
	Settings.meme_voice = true
	Settings.meme_sfx = true
	check(layer.voice_allowed() and layer.sfx_allowed(), "everything on: both play")
	Settings.meme_voice = false
	check(not layer.voice_allowed() and layer.sfx_allowed(), "this player muted voices: sounds still play")
	Settings.meme_voice = true
	Settings.meme_sfx = false
	check(layer.voice_allowed() and not layer.sfx_allowed(), "this player muted sounds: voices still play")
	Settings.meme_sfx = true
	r.audio["meme_voice"] = false
	layer.rules_audio = r.audio
	check(not layer.voice_allowed(), "the room can forbid voices for everyone")
	r.audio["meme_voice"] = true
	r.meme["voice"] = false
	layer.rules_meme = r.meme
	check(not layer.voice_allowed(), "so can the room's own voice switch")
	Settings.meme_voice = saved_v
	Settings.meme_sfx = saved_s
	Router.remove_child(layer)
	layer.free()
	# and the mute is saved per player, not per room
	check(SaveData.default_settings().has("meme_voice") and SaveData.default_settings().has("meme_sfx"), "saved in the player's settings")
	check(not RoomSettings.new().to_public().get("meme", {}).has("meme_voice"), "the room never carries a player's mute")


func test_reduced_motion_skips_the_animation() -> void:
	var saved := Settings.reduced_motion
	Settings.reduced_motion = true
	var layer := _layer(Vector2i(640, 360), _rules(true, "en"))
	layer.event("win", 1)
	check(layer.bubble() != null, "still shown")
	eq(layer.bubble().scale, Vector2.ONE, "no pop-in scaling")
	eq(layer.bubble().modulate.a, 1.0, "fully visible right away")
	Settings.reduced_motion = saved
	Router.remove_child(layer)
	layer.free()


# ------------------------------------------------------------------ room settings (LAN)
func test_room_settings_carry_and_clamp_meme_settings() -> void:
	var rs := RoomSettings.new()
	rs.meme["enabled"] = true
	rs.meme["language"] = "th"
	rs.meme["frequency"] = 1
	rs.audio["meme_voice"] = false
	var back := RoomSettings.from_dict(rs.to_public())
	eq(back.meme["language"], "th", "language travels")
	eq(back.meme["enabled"], true, "enabled travels")
	eq(back.meme["frequency"], 1, "frequency travels")
	eq(back.audio["meme_voice"], false, "room audio travels")
	var wild := RoomSettings.clean_meme({"enabled": 1, "language": "klingon", "frequency": 99, "popup_seconds": -4, "evil": "x", "voice": false})
	eq(wild["language"], "mix", "unknown language falls back")
	eq(wild["frequency"], 3, "frequency clamped")
	eq(wild["popup_seconds"], 0.5, "seconds clamped")
	check(not wild.has("evil"), "unknown keys dropped")
	eq(wild["voice"], false, "valid values kept")
	eq(RoomSettings.clean_meme("junk").size(), RuleSet.default_meme().size(), "garbage gives defaults")
	eq(RoomSettings.clean_audio(5), RuleSet.default_audio(), "garbage audio gives defaults")
	check(RoomSettings.from_dict({}).meme["enabled"] == false, "old rooms without the field have memes off")


# ------------------------------------------------------------------ memes never touch the rules
func test_memes_do_not_change_a_match() -> void:
	var results := []
	for on in [false, true]:
		var cfg := GameConfig.party(4)
		cfg.seed_value = 321
		var c := GameController.new(cfg)
		var d := MemeDirector.new({"enabled": on, "language": "mix", "frequency": 3}, 7)
		var ais := {}
		for p in range(1, 5):
			ais[p] = PartyAI.new(1, 40 + p)
		var n := 0
		while not c.state.is_over() and n < 400:
			var p := c.current_player()
			# the director sees every turn; it must not matter whether it is on
			d.trigger("collect_item", p, p - 1, float(n))
			var act: Dictionary = ais[p].choose_action(c.public_view())
			if int(act["item"]) >= 0:
				c.use_item(int(act["item"]), act["targets"])
			var r: Dictionary = c.place(int(act["cell"]))
			if not r["ok"]:
				var legal := c.legal_cells()
				if legal.is_empty():
					break
				r = c.place(int(legal[0]))
			n += 1
		results.append(JSON.stringify(c.state.to_dict()).sha256_text())
	eq(results[0], results[1], "identical match with memes on and off")


func test_rules_never_look_at_characters_or_memes() -> void:
	for dir in ["res://core"]:
		for f in _gd_files(dir):
			if f.begins_with("res://core/meme/") or f.begins_with("res://core/characters/"):
				continue
			var src := FileAccess.get_file_as_string(f)
			check(not src.contains("MemeDirector") and not src.contains("VoiceBabbler") and not src.contains("MemeLayer"), "%s ignores memes" % f)


func _gd_files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir + "/" + d))
	return out


# ------------------------------------------------------------------ in a real match screen
func _screen(rules: RuleSet, vp: Vector2i) -> Control:
	var seats := []
	for i in rules.config.players:
		seats.append({"name": "P%d" % (i + 1), "cpu": i > 0, "level": 1, "avatar": i})
	var s: Control = load("res://scenes/party_game_screen.gd").new()
	s.call("setup", {"rules": rules.to_dict(), "seats": seats})
	Router.vp = vp
	UIKit.touch = vp.y > vp.x
	s.size = Vector2(vp)
	Router.add_child(s)
	return s


func test_match_screen_shows_popups_for_real_events() -> void:
	var r := _rules(true, "en", 3)
	r.config.players = 4
	r.config.board_size = 10
	var s := _screen(r, Vector2i(640, 360))
	var memes: MemeLayer = s.get("memes")
	check(memes != null and memes.is_on(), "the match has a meme layer, and it is on")
	s.call("_present", {"type": "eliminated", "player": 3, "reason": "hp"})
	check(memes.bubble() != null, "a knock-out gets a reaction")
	eq(memes.current.get("event", ""), "lose", "it is the lose reaction")
	eq(memes.current.get("seat", 0), 3, "from the seat that lost")
	eq(memes.current.get("character", -1), 2, "spoken by that seat's character")
	check(_all_ignore(memes), "and it never takes input")
	Router.remove_child(s)
	s.free()
	# the same match with memes off shows nothing
	var off := _rules(false)
	off.config.players = 4
	var s2 := _screen(off, Vector2i(640, 360))
	s2.call("_present", {"type": "eliminated", "player": 3, "reason": "hp"})
	check((s2.get("memes") as MemeLayer).bubble() == null, "memes off: no popup")
	Router.remove_child(s2)
	s2.free()


# ------------------------------------------------------------------ audio (needs a few frames)
func run_async(root: Node) -> void:
	_current = "test_meme.gd::audio"
	eq(AudioServer.get_bus_index("Music") >= 0, true, "Music bus exists")
	eq(AudioServer.get_bus_index("SFX") >= 0, true, "SFX bus exists")
	eq(AudioServer.get_bus_index("Voice") >= 0, true, "Voice bus exists")
	AudioManager.stop_voice()
	var low := VoiceBabbler.build("daruma", "a1", "HELLO THERE", "flat")
	var mid := VoiceBabbler.build("mochi", "a2", "HELLO THERE", "rise")
	var high := VoiceBabbler.build("neko", "a3", "HELLO THERE", "shout")
	var saved := Settings.sfx_volume
	Settings.sfx_volume = 0.8
	check(AudioManager.play_voice(low, 3, "low"), "a voice starts when nobody speaks")
	check(AudioManager.voice_playing(), "it is playing")
	eq(AudioManager.voice_tag(), "low", "tagged")
	check(not AudioManager.play_voice(mid, 3, "same"), "an equal priority does not interrupt")
	check(not AudioManager.play_voice(mid, 1, "weaker"), "a weaker one does not either")
	eq(AudioManager.voice_tag(), "low", "still the first speaker")
	check(AudioManager.play_voice(high, 9, "boss"), "a more important voice takes over")
	eq(AudioManager.voice_tag(), "boss", "now the boss speaks")
	eq(AudioManager.voice_priority(), 9, "with its priority")
	await root.get_tree().create_timer(0.35).timeout
	check(AudioManager.music_duck_db() < -3.0, "music ducks while somebody speaks (%.1f dB)" % AudioManager.music_duck_db())
	AudioManager.stop_voice()
	await root.get_tree().create_timer(0.6).timeout
	check(not AudioManager.voice_playing(), "silent after stop")
	check(AudioManager.music_duck_db() > -1.0, "music comes back (%.1f dB)" % AudioManager.music_duck_db())
	Settings.sfx_volume = 0.0
	check(not AudioManager.play_voice(low, 5, "muted"), "volume 0 plays nothing")
	Settings.sfx_volume = saved
	check(not AudioManager.play_voice(null, 5, "none"), "a missing stream is ignored")
	# the same effect cannot pile up past its cap
	for i in 12:
		AudioManager.play("hit")
	var playing := 0
	for i in AudioManager._pool.size():
		if AudioManager._pool[i].playing and AudioManager._pool_names[i] == "hit":
			playing += 1
	check(playing <= AudioManager.SFX_CAP, "at most %d copies of one sound (%d)" % [AudioManager.SFX_CAP, playing])
