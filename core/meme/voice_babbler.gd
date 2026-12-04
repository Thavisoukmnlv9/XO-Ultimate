class_name VoiceBabbler
extends RefCounted
## Turns a line of text into character "chirp" speech: a chain of babble syllables from the
## character's voice bank (tools/gen_voice.py, assets/audio/voice/<key>.pcm: raw 16-bit samples), pitch-bent along a contour. No recordings and no
## speech engine: the same line always sounds the same for the same character.
##
## A recording can replace any line: put  user://voices/<en|th>/<line id>.ogg  (or .wav / .mp3)  in place.

const BANK_DIR := "res://assets/audio/voice/"
const USER_DIR := "user://voices/"
const SAMPLE_RATE := 22050
const SLOT := 3087
const SLOTS := 12
const MAX_SECONDS := 1.8
const CONTOURS := ["flat", "rise", "fall", "wave", "shout"]

static var _banks: Dictionary = {}      # character key -> PackedInt32Array of samples (the whole bank)
static var _cache: Dictionary = {}      # "key|id|contour" -> AudioStreamWAV


## How many syllables a line gets: about one per two letters, one per consonant in Thai, 2..10.
static func syllable_count(text: String) -> int:
	var letters := 0
	var thai := 0
	for i in text.length():
		var cp := text.unicode_at(i)
		if cp >= 0x0E01 and cp <= 0x0E2E:
			thai += 1
		elif (cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122):
			letters += 1
	var n := roundi(letters / 2.4 + thai * 0.9)
	return clampi(n, 2, 10)


## Pitch multiplier for syllable i of n along a contour.
static func contour_pitch(contour: String, i: int, n: int) -> float:
	var t := 0.0 if n <= 1 else float(i) / float(n - 1)
	match contour:
		"rise":
			return lerpf(0.9, 1.32, t)
		"fall":
			return lerpf(1.3, 0.78, t)
		"wave":
			return 1.0 + 0.22 * sin(t * TAU * 1.5)
		"shout":
			return 1.38 if i == 0 else lerpf(1.18, 0.95, t)
	return 1.0


static func has_bank(key: String) -> bool:
	return FileAccess.file_exists(BANK_DIR + key + ".pcm")


static func _bank(key: String) -> PackedInt32Array:
	if _banks.has(key):
		return _banks[key]
	var out := PackedInt32Array()
	var path := BANK_DIR + key + ".pcm"
	if FileAccess.file_exists(path):
		var data := FileAccess.get_file_as_bytes(path)
		out.resize(data.size() / 2)
		for i in out.size():
			var v := data[i * 2] | (data[i * 2 + 1] << 8)
			out[i] = v - 65536 if v >= 32768 else v
	_banks[key] = out
	return out


## The spoken line as a stream (cached). Empty / unknown voices give null.
static func build(key: String, line_id: String, text: String, contour: String = "flat", pitch_scale: float = 1.0) -> AudioStreamWAV:
	var ck := "%s|%s|%s|%.2f" % [key, line_id, contour, pitch_scale]
	if _cache.has(ck):
		return _cache[ck]
	var samples := render(key, line_id, text, contour, pitch_scale)
	if samples.is_empty():
		return null
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := clampi(samples[i], -32768, 32767)
		if v < 0:
			v += 65536
		bytes[i * 2] = v & 255
		bytes[i * 2 + 1] = v >> 8
	wav.data = bytes
	if _cache.size() > 200:
		_cache.clear()
	_cache[ck] = wav
	return wav


## The raw 16-bit samples of the spoken line (a PackedInt32Array so tests can look at them).
static func render(key: String, line_id: String, text: String, contour: String = "flat", pitch_scale: float = 1.0) -> PackedInt32Array:
	var bank := _bank(key)
	var out := PackedInt32Array()
	if bank.size() < SLOT * SLOTS:
		return out
	var n := syllable_count(text)
	var max_samples := int(MAX_SECONDS * SAMPLE_RATE)
	var fade := 60
	for i in n:
		var slot := ("%s:%d" % [line_id, i]).hash() % SLOTS
		var rate := contour_pitch(contour, i, n) * pitch_scale
		var gain := 1.0
		if contour == "shout":
			gain = 1.0 if i < n - 1 else 0.9
		if i == n - 1:
			rate *= 0.82           # the last syllable is drawn out a little
		var length := int(SLOT / rate)
		var start := out.size()
		out.resize(start + length)
		var base := slot * SLOT
		for k in length:
			var src := float(k) * rate
			var j := int(src)
			var frac := src - j
			var a := bank[base + mini(j, SLOT - 1)]
			var b := bank[base + mini(j + 1, SLOT - 1)]
			var v := (a + (b - a) * frac) * gain
			if k < fade:
				v *= float(k) / fade
			elif k > length - fade:
				v *= float(length - k) / fade
			out[start + k] = int(v)
		if out.size() >= max_samples:
			out.resize(max_samples)
			break
	return out


# ------------------------------------------------------------------ recordings dropped in by the player
## user://voices/<lang>/<line id>.(ogg|wav|mp3), or null.
static func override_stream(lang: String, line_id: String) -> AudioStream:
	for ext in ["ogg", "wav", "mp3"]:
		var path := "%s%s/%s.%s" % [USER_DIR, lang, line_id, ext]
		if not FileAccess.file_exists(path):
			continue
		match ext:
			"ogg":
				return AudioStreamOggVorbis.load_from_file(path)
			"mp3":
				return AudioStreamMP3.load_from_file(path)
			_:
				return AudioStreamWAV.load_from_file(path)
	return null


static func clear_cache() -> void:
	_cache.clear()
	_banks.clear()
