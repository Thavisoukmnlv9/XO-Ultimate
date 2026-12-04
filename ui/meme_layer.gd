class_name MemeLayer
extends Control
## Meme Party popups for a match. Sits on top of the board area and NEVER takes input (every node here
## ignores the mouse), so taps, drags and keys always reach the board and the buttons underneath.
##
## A match screen calls `event("attack", seat)` when something happens; the MemeDirector decides whether
## the seat's character says something. One bubble at a time: the character's face acting out an emote
## and the line (Thai through PixelText, English through the normal pixel labels), plus a babble voice
## and a little sound effect. The room allows voices / sounds (rules), and every player can still
## mute them for themselves in Settings.
##
## It only reads what already happened, so it can never change how a match plays.

signal meme_shown(meme: Dictionary)
signal meme_hidden

const FACE_W := 40
const FACE_H := 44
const MARGIN := 6
const PAD := 6
const FADE := 0.25

var director: MemeDirector
var rules_meme: Dictionary = {}
var rules_audio: Dictionary = {}
var characters: Array = []          # seat - 1 -> character id (avatar)
var area := Rect2()                 # where bubbles may appear (the board area)
var clock := Time.get_ticks_msec() / 1000.0   # seconds, advanced by _process (tests advance it by hand)
var auto_clock := true
var current: Dictionary = {}        # the meme on screen, or {}
var shown_count := 0
var _bubble: Control = null
var _hide_at := -1.0
var _tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## `rules` is the RuleSet of the match, `characters` the avatar id of each seat (index 0 = seat 1).
func configure(rules: RuleSet, p_characters: Array, p_area: Rect2, p_director: MemeDirector = null) -> void:
	rules_meme = rules.meme.duplicate()
	rules_audio = rules.audio.duplicate()
	characters = p_characters.duplicate()
	area = p_area
	director = p_director if p_director != null else MemeDirector.new(rules_meme)


func is_on() -> bool:
	return director != null and director.is_on()


## Something happened to / was done by `seat`. Safe to call when memes are off.
func event(name_: String, seat: int) -> void:
	if not is_on() or seat < 1 or seat > characters.size():
		return
	var meme := director.trigger(name_, seat, int(characters[seat - 1]), clock)
	if not meme.is_empty():
		_show(meme)


func _process(delta: float) -> void:
	if auto_clock:
		clock += delta
	advance(0.0)


## Run the timers (hide the bubble when its time is up, start the next queued meme).
func advance(dt: float) -> void:
	clock += dt
	if _bubble != null and clock >= _hide_at:
		_hide()
	if is_on():
		var next := director.tick(clock)
		if not next.is_empty():
			_show(next)


func clear() -> void:
	_hide()
	if director != null:
		director.reset()


# ------------------------------------------------------------------ allowed sound
func voice_allowed() -> bool:
	return bool(rules_meme.get("voice", true)) and bool(rules_audio.get("meme_voice", true)) and Settings.meme_voice


func sfx_allowed() -> bool:
	return bool(rules_meme.get("sfx", true)) and bool(rules_audio.get("meme_sfx", true)) and Settings.meme_sfx


func animated() -> bool:
	return bool(rules_meme.get("animations", true)) and not Settings.reduced_motion


# ------------------------------------------------------------------ showing
func _show(meme: Dictionary) -> void:
	_hide()
	current = meme
	shown_count += 1
	_hide_at = clock + float(meme["seconds"])
	_bubble = _build_bubble(meme)
	add_child(_bubble)
	_animate_in()
	_sound(meme)
	meme_shown.emit(meme)


func _hide() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	if _bubble != null and is_instance_valid(_bubble):
		_bubble.queue_free()
		meme_hidden.emit()
	_bubble = null
	current = {}
	_hide_at = -1.0


func bubble() -> Control:
	return _bubble


func _build_bubble(meme: Dictionary) -> Control:
	var max_w := int(area.size.x) - 2 * MARGIN
	var text := str(meme["text"])
	var thai := ThaiShaper.is_thai(text)
	var text_max := max_w - FACE_W - 3 * PAD - 8
	var body: Control
	var tw := 0
	var th := 0
	if thai:
		var px := PixelText.fit_scale(text, text_max, 3)
		var pt := PixelText.new()
		pt.scale_px = px
		pt.text = text
		body = pt
		tw = int(pt.size.x)
		th = int(pt.size.y)
	else:
		var up := text.to_upper()
		var want := UIKit.text_width(up, "light")
		var wrap := mini(want, text_max)
		var l := UIKit.label(up, "light", HORIZONTAL_ALIGNMENT_LEFT, wrap if want > text_max else 0)
		l.add_theme_color_override("font_color", Color("fff4dc"))
		l.add_theme_color_override("font_outline_color", Color("2b1a2e"))
		l.add_theme_constant_override("outline_size", 2)
		if want <= text_max:
			l.size = Vector2(want, 12)
		else:
			l.reset_size()
		body = l
		tw = int(l.size.x)
		th = maxi(int(l.size.y), 12)
		if want > text_max:
			th = int(l.get_minimum_size().y)
	var w := PAD + FACE_W + PAD + tw + PAD + 2
	var h := maxi(FACE_H + 8, th + 2 * PAD)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = Vector2(w, h)
	root.position = Vector2(area.position.x + roundf((area.size.x - w) / 2.0), area.position.y + MARGIN)
	root.pivot_offset = root.size / 2.0
	var panel := UIKit.panel("paper", root.size)
	root.add_child(panel)
	var seat := int(meme["seat"])
	var rim := ColorRect.new()                       # the seat's colour, so you can tell who is talking
	rim.color = SeatStyle.color(seat)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.position = Vector2(8, h - 5)
	rim.size = Vector2(maxf(w - 16, 4), 2)
	root.add_child(rim)
	var face := CharacterSprite.new(int(meme["character"]))
	face.position = Vector2(PAD, roundf((h - FACE_H) / 2.0) - 1)     # the sprite is top-left anchored
	root.add_child(face)
	face.emote(str(meme["emote"]), float(meme["seconds"]))
	body.position = Vector2(PAD + FACE_W + PAD, roundf((h - th) / 2.0) - 1)
	root.add_child(body)
	return root


func _animate_in() -> void:
	if _bubble == null or not animated():
		return
	_bubble.scale = Vector2(0.6, 0.6)
	_bubble.modulate.a = 0.0
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_bubble, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_bubble, "modulate:a", 1.0, 0.1)
	var secs := float(current.get("seconds", 2.0))
	_tween.chain().tween_property(_bubble, "modulate:a", 0.0, FADE).set_delay(maxf(secs - 0.16 - FADE, 0.1))
	if str(current.get("emote", "")) == "angry":
		var shake := create_tween()
		for i in 4:
			shake.tween_property(_bubble, "position:x", _bubble.position.x + (3 if i % 2 == 0 else -3), 0.04)
		shake.tween_property(_bubble, "position:x", _bubble.position.x, 0.04)


func _sound(meme: Dictionary) -> void:
	if sfx_allowed():
		AudioManager.play(str(meme["sfx"]), 1.0)
	if voice_allowed():
		var key := CharacterRegistry.key_of(int(meme["character"]))
		var stream: AudioStream = VoiceBabbler.override_stream(str(meme["lang"]), str(meme["id"]))
		if stream == null:
			stream = VoiceBabbler.build(key, str(meme["id"]), str(meme["text"]), str(meme["contour"]))
		AudioManager.play_voice(stream, int(meme["priority"]), str(meme["id"]))
