class_name RuleSet
extends RefCounted
## A complete custom room: the gameplay rules (a GameConfig) plus everything around them, in the
## nine groups the room editor shows:
##   General     mode, health, energy, demon, tie-break, items/obstacles on or off
##   Players     how many seats (2-8)
##   Board       size (3-20) and win length (3-5)
##   Items       the item pool (on/off, weight, interval, limit, rarity, cooldown per item)
##   Obstacles   the obstacle pool (on/off, weight, interval, limit, lifetime per obstacle)
##   Spawn       overall item / obstacle density and overall limits
##   Meme        meme mode for the room (language, frequency, popups, voices)
##   Audio       what the room allows to play (meme voices, meme sound effects)
##   Characters  whether two players may pick the same character
## Presentation settings (meme, audio, characters) never change how a match plays.

const GROUPS := ["GENERAL", "PLAYERS", "BOARD", "ITEMS", "OBSTACLES", "SPAWN", "MEME", "AUDIO", "CHARACTERS"]
const LANGS := ["en", "th", "mix"]
const MAX_NAME := 16
const CODE_PREFIX := "PXO1-"
const MAX_CODE := 8000

var name: String = "CUSTOM"
var config: GameConfig = GameConfig.party(4)
var meme: Dictionary = default_meme()
var audio: Dictionary = default_audio()
var characters: Dictionary = default_characters()


static func default_meme() -> Dictionary:
	return {"enabled": false, "language": "mix", "frequency": 2, "popup_seconds": 2.0, "animations": true,
		"voice": true, "sfx": true}


static func default_audio() -> Dictionary:
	return {"meme_voice": true, "meme_sfx": true}


static func default_characters() -> Dictionary:
	return {"allow_duplicates": false}


func validate() -> String:
	if config.mode != GameConfig.Mode.PARTY:
		return "Custom rooms use the Party mode."
	var err := config.validate()
	if err != "":
		return err
	if str(meme.get("language", "")) not in LANGS:
		return "Pick a meme language."
	if int(meme.get("frequency", 0)) < 0 or int(meme.get("frequency", 0)) > 3:
		return "Meme frequency must be 0-3."
	var secs := float(meme.get("popup_seconds", 0))
	if secs < 0.5 or secs > 6.0:
		return "Meme popups must last 0.5-6 seconds."
	return ""


func copy() -> RuleSet:
	return RuleSet.from_dict(to_dict())


func to_dict() -> Dictionary:
	var c := config.to_dict()
	c.erase("seed_value")
	return {"name": name, "config": c, "meme": meme.duplicate(), "audio": audio.duplicate(),
		"characters": characters.duplicate()}


## Never fails: missing or odd fields fall back to defaults (validate() afterwards).
static func from_dict(d: Dictionary) -> RuleSet:
	var r := RuleSet.new()
	r.name = clean_name(d.get("name", "CUSTOM"))
	if typeof(d.get("config")) == TYPE_DICTIONARY:
		r.config = GameConfig.from_dict(d["config"])
		r.config.seed_value = 0
	r.meme = _merge(default_meme(), d.get("meme", {}))
	r.audio = _merge(default_audio(), d.get("audio", {}))
	r.characters = _merge(default_characters(), d.get("characters", {}))
	return r


static func _merge(defaults: Dictionary, src) -> Dictionary:
	var out := defaults.duplicate()
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for k in defaults:
		if src.has(k):
			match typeof(defaults[k]):
				TYPE_BOOL: out[k] = bool(src[k])
				TYPE_INT: out[k] = int(src[k])
				TYPE_FLOAT: out[k] = float(src[k])
				_: out[k] = str(src[k])
	return out


static func clean_name(raw) -> String:
	var s := NetProtocol.clean_name(raw, MAX_NAME)
	return s if s != "" else "CUSTOM"


# ------------------------------------------------------------------ sharing
## A text code anyone can paste into "IMPORT": "PXO1-" + base32(gzip(json)).
## Base32 (A-Z, 2-7) because the game's pixel font is upper case only: a code survives being shown,
## typed or pasted into any of the game's text fields, and case does not matter.
func share_code() -> String:
	var raw := JSON.stringify(to_dict()).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
	return CODE_PREFIX + base32_encode(packed)


const B32 := "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"


static func base32_encode(data: PackedByteArray) -> String:
	var out := ""
	var buf := 0
	var bits := 0
	for byte in data:
		buf = ((buf << 8) | byte) & 0xFFFF
		bits += 8
		while bits >= 5:
			out += B32[(buf >> (bits - 5)) & 31]
			bits -= 5
	if bits > 0:
		out += B32[(buf << (5 - bits)) & 31]
	return out


## Empty on any character outside the alphabet.
static func base32_decode(text: String) -> PackedByteArray:
	var out := PackedByteArray()
	var buf := 0
	var bits := 0
	for ch in text.to_upper():
		var v := B32.find(ch)
		if v < 0:
			return PackedByteArray()
		buf = ((buf << 5) | v) & 0xFFFF
		bits += 5
		if bits >= 8:
			out.append((buf >> (bits - 8)) & 255)
			bits -= 8
	return out


## {"ok": bool, "rules": RuleSet, "error": String}
static func from_share_code(code: String) -> Dictionary:
	var c := code.strip_edges().replace(" ", "").replace("\n", "").to_upper()
	if not c.begins_with(CODE_PREFIX) or c.length() > MAX_CODE:
		return {"ok": false, "rules": null, "error": "That is not a preset code."}
	var packed := base32_decode(c.substr(CODE_PREFIX.length()))
	if packed.is_empty():
		return {"ok": false, "rules": null, "error": "The code is damaged."}
	var raw := packed.decompress_dynamic(64 * 1024, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return {"ok": false, "rules": null, "error": "The code is damaged."}
	var j := JSON.new()
	if j.parse(raw.get_string_from_utf8()) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {"ok": false, "rules": null, "error": "The code is damaged."}
	var r := RuleSet.from_dict(j.data)
	var err := r.validate()
	if err != "":
		return {"ok": false, "rules": null, "error": err}
	return {"ok": true, "rules": r, "error": ""}


# ------------------------------------------------------------------ built-in presets
const BUILTIN := ["CLASSIC BATTLE", "CHAOS PARTY", "NO MERCY", "ITEM MADNESS", "MEME PARTY", "STRATEGIC BATTLE"]


static func builtin(preset: String) -> RuleSet:
	var r := RuleSet.new()
	r.name = preset
	var c := GameConfig.party(4)
	match preset:
		"CLASSIC BATTLE":
			# the original Battle feel for a crowd: health, energy, the classic item set, no obstacles
			c = GameConfig.party(2, 7, 4)
			c.hp_enabled = true
			c.energy_enabled = true
			_only(c, [ItemTypes.Item.BOMB, ItemTypes.Item.EXTRA1, ItemTypes.Item.EXTRA2, ItemTypes.Item.LASER,
				ItemTypes.Item.DEMON, ItemTypes.Item.SHIELD, ItemTypes.Item.SWAP, ItemTypes.Item.FREEZE,
				ItemTypes.Item.MYSTERY])
		"CHAOS PARTY":
			c = GameConfig.party(6)
			c.item_density = 0.18
			c.obstacles_enabled = true
			c.obstacle_density = 0.08
			c.demon_level = GameConfig.Demon.CHAOS
		"NO MERCY":
			c = GameConfig.party(4)
			c.hp_enabled = true
			c.max_hp = 3
			c.energy_enabled = true
			c.demon_level = GameConfig.Demon.WICKED
			c.obstacles_enabled = true
			_only(c, [ItemTypes.Item.BOMB, ItemTypes.Item.LASER, ItemTypes.Item.BLACK_HOLE, ItemTypes.Item.DEMON,
				ItemTypes.Item.SWAP])
			_only_obstacles(c, [Obstacles.Kind.POISON, Obstacles.Kind.ZONE, Obstacles.Kind.BLACK_HOLE, Obstacles.Kind.TRAP])
		"ITEM MADNESS":
			c = GameConfig.party(4)
			c.item_density = 0.3
			c.item_cap = 40
			for id in c.item_pool:
				c.item_pool[id]["min"] = 0
				c.item_pool[id]["max"] = 1
				c.item_pool[id]["cap"] = 0
		"MEME PARTY":
			c = GameConfig.party(6)
			c.obstacles_enabled = true
			r.meme["enabled"] = true
			r.meme["frequency"] = 3
		"STRATEGIC BATTLE":
			c = GameConfig.party(3, 10, 5)
			c.item_density = 0.05
			_only(c, [ItemTypes.Item.SHIELD, ItemTypes.Item.FREEZE, ItemTypes.Item.SWAP, ItemTypes.Item.LASER])
			c.energy_enabled = true
			c.tiebreak = GameConfig.Tiebreak.RANKED
	r.config = c
	return r


static func _only(c: GameConfig, ids: Array) -> void:
	for id in c.item_pool:
		c.item_pool[id]["on"] = int(id) in ids


static func _only_obstacles(c: GameConfig, kinds: Array) -> void:
	for k in c.obstacle_pool:
		c.obstacle_pool[k]["on"] = int(k) in kinds
