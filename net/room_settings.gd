class_name RoomSettings
extends RefCounted
## Everything the host chose when creating a LAN room. Pure data.
## `to_public()` is what joiners see: no password hash, and the match seed is never included.
##
## Three formats: a 1v1 MATCH, a TOURNAMENT (1v1 brackets) and a PARTY (free-for-all, 2-8 seats,
## `config.mode == PARTY`). The rules of a party room are the whole GameConfig (item and obstacle
## pools, spawn controls, tie-break...): every client receives them and they are locked at start.

var name: String = "TEA ROOM"
var pw_hash: String = ""            # NetProtocol.password_hash(); "" = open room
var config: GameConfig = GameConfig.classic()
var capacity: int = 2               # everyone in the room: players + spectators
var spectators: bool = true
var tournament: bool = false
var dup_avatars: bool = false       # party: may two seats use the same character?
## Meme Party and what the room lets play. Presentation only: it never changes a match, and each player
## can still mute memes for themselves in their own Settings.
var meme: Dictionary = RuleSet.default_meme()
var audio: Dictionary = RuleSet.default_audio()
var _locked_public: bool = false   # clients only know THAT a room is locked, never the hash


func locked() -> bool:
	return pw_hash != "" or _locked_public


func set_password(password: String) -> void:
	pw_hash = NetProtocol.password_hash(password)


func is_party() -> bool:
	return config.mode == GameConfig.Mode.PARTY


## How many people may play (not spectate).
func player_slots() -> int:
	if is_party():
		return config.players
	return capacity if tournament else 2


## "" when valid.
func validate() -> String:
	if NetProtocol.clean_name(name, NetProtocol.MAX_ROOM_NAME) == "":
		return "Give the room a name."
	if is_party():
		if tournament:
			return "A party is not a tournament."
		if capacity < NetProtocol.MIN_CAPACITY or capacity > NetProtocol.MAX_ROOM:
			return "Room size must be 2 to %d." % NetProtocol.MAX_ROOM
		return config.validate()
	if capacity < NetProtocol.MIN_CAPACITY or capacity > NetProtocol.MAX_CAPACITY:
		return "Room size must be 2 to 8."
	if tournament and capacity < NetProtocol.MIN_TOURNAMENT:
		return "A tournament needs room for at least 3."
	if not tournament and not spectators and capacity > 2:
		return "Without spectators a match room holds 2."
	return config.validate()


## Bring dependent values in line (called by the create screen after every change).
func normalize() -> void:
	if is_party():
		tournament = false
		spectators = true
		capacity = clampi(capacity, NetProtocol.MIN_CAPACITY, NetProtocol.MAX_ROOM)
		return
	capacity = clampi(capacity, NetProtocol.MIN_CAPACITY, NetProtocol.MAX_CAPACITY)
	if tournament:
		capacity = maxi(capacity, NetProtocol.MIN_TOURNAMENT)
	elif not spectators:
		capacity = 2


func to_public() -> Dictionary:
	var c := config.to_dict()
	c.erase("seed_value")
	return {
		"name": name, "locked": locked(), "config": c, "capacity": capacity,
		"spectators": spectators, "tournament": tournament, "dup_avatars": dup_avatars,
		"meme": meme.duplicate(), "audio": audio.duplicate(),
	}


## Rebuild from to_public() (clients) or to_private() (host saving its last choices).
static func from_dict(d: Dictionary) -> RoomSettings:
	var r := RoomSettings.new()
	r.name = NetProtocol.clean_name(d.get("name", "TEA ROOM"), NetProtocol.MAX_ROOM_NAME)
	if r.name == "":
		r.name = "TEA ROOM"
	var cfg = d.get("config", {})
	r.config = GameConfig.from_dict(cfg if typeof(cfg) == TYPE_DICTIONARY else {})
	r.config.seed_value = 0
	var top := NetProtocol.MAX_ROOM if r.config.mode == GameConfig.Mode.PARTY else NetProtocol.MAX_CAPACITY
	r.capacity = clampi(int(d.get("capacity", 2)), NetProtocol.MIN_CAPACITY, top)
	r.spectators = bool(d.get("spectators", true))
	r.tournament = bool(d.get("tournament", false)) and r.config.mode != GameConfig.Mode.PARTY
	r.dup_avatars = bool(d.get("dup_avatars", false))
	r.meme = clean_meme(d.get("meme", {}))
	r.audio = clean_audio(d.get("audio", {}))
	r.pw_hash = str(d.get("pw_hash", ""))
	r._locked_public = bool(d.get("locked", false))
	return r


func to_private() -> Dictionary:
	var d := to_public()
	d.erase("locked")
	d["pw_hash"] = pw_hash
	return d


## Meme settings from the network or a save: unknown keys dropped, every value clamped.
static func clean_meme(d) -> Dictionary:
	var out := RuleSet.default_meme()
	if typeof(d) != TYPE_DICTIONARY:
		return out
	out["enabled"] = bool(d.get("enabled", out["enabled"]))
	var lang := str(d.get("language", out["language"]))
	out["language"] = lang if lang in MemeDirector.LANGS else "mix"
	out["frequency"] = clampi(int(d.get("frequency", out["frequency"])), 0, 3)
	out["popup_seconds"] = clampf(float(d.get("popup_seconds", out["popup_seconds"])), 0.5, 6.0)
	for k in ["animations", "voice", "sfx"]:
		out[k] = bool(d.get(k, out[k]))
	return out


static func clean_audio(d) -> Dictionary:
	var out := RuleSet.default_audio()
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for k in out.keys():
		out[k] = bool(d.get(k, out[k]))
	return out
