class_name CharacterSprite
extends Sprite2D
## A character from the party roster, drawn from its atlas (assets/chars/<key>.png: 8 columns x
## 8 animation rows of 40x44 frames). Plays one animation at a time; one-shot animations fall back
## to the idle loop. Frame timing uses the clock, so a busy frame never slows an animation down.

signal finished(anim: String)

const FPS := {"idle": 5.0, "hop": 12.0, "place": 14.0, "attack": 12.0, "damage": 10.0,
	"victory": 8.0, "defeat": 4.0, "emote": 4.0}

var character: int = 0
var anim: String = "idle"
var looping: bool = true
var _t: float = 0.0
var _frames: Array = [0]        # atlas frame indices of the running animation
var _idle_blink: float = 0.0


func _init(id: int = 0) -> void:
	centered = false
	hframes = CharacterRegistry.COLUMNS
	vframes = CharacterRegistry.ANIMS.size()
	set_character(id)


## Footprint of one frame in pixels.
static func frame_size() -> Vector2:
	return Vector2(CharacterRegistry.FRAME)


func set_character(id: int) -> void:
	character = clampi(id, 0, CharacterRegistry.COUNT - 1)
	texture = UIKit.tex(CharacterRegistry.atlas_path(character))
	play("idle", true)


## Start an animation. `loop` repeats it; otherwise it plays once, emits `finished` and goes back to idle.
func play(name_: String, loop: bool = false) -> void:
	if not CharacterRegistry.has_anim(name_):
		name_ = "idle"
	anim = name_
	looping = loop
	_t = 0.0
	_frames = []
	if name_ == "idle":
		# breathe for a few beats, then blink
		for i in [0, 1, 2, 1, 0, 1, 2, 3]:
			_frames.append(CharacterRegistry.frame_index("idle", i))
	else:
		for i in CharacterRegistry.frames_of(name_):
			_frames.append(CharacterRegistry.frame_index(name_, i))
	frame = _frames[0]


## One of the four emotes: "love", "angry", "laugh", "cry". Shown for `seconds`, then idle again.
func emote(name_: String, seconds: float = 1.2) -> void:
	var f: Array = CharacterRegistry.emote_frames(name_)
	anim = "emote"
	looping = false
	_t = 0.0
	_frames = []
	var beats := maxi(2, int(round(seconds * float(FPS["emote"]))))
	for i in beats:
		_frames.append(CharacterRegistry.frame_index("emote", int(f[i % 2])))
	frame = _frames[0]


func is_playing(name_: String) -> bool:
	return anim == name_


func _process(delta: float) -> void:
	if not visible or _frames.size() <= 1:
		return
	_t += delta * float(FPS.get(anim, 8.0))
	var n := _frames.size()
	var i := int(_t)
	if looping:
		frame = _frames[i % n]
		return
	if i >= n:
		var done := anim
		play("idle", true)
		finished.emit(done)
		return
	frame = _frames[i]
