class_name SaveData
extends RefCounted
## Everything persisted between sessions: settings, match history and an optional match to resume.
## Pure data + file IO with an injectable path so it is testable.

const VERSION := 1
const MAX_HISTORY := 50

var settings: Dictionary = default_settings()
var history: Array = []       # newest first
var resume: Dictionary = {}   # {"state": MatchState dict, "p1": {...}, "p2": {...}} or empty


static func default_settings() -> Dictionary:
	return {
		"music_volume": 0.6, "sfx_volume": 0.8, "reduced_motion": false, "confirm_destructive": true,
		"touch_hints": true, "meme_voice": true, "meme_sfx": true,
		"last_config": GameConfig.classic().to_dict(),
		"p1_name": "PLAYER 1", "p2_name": "PLAYER 2",
		"p2_is_cpu": true, "cpu_level": 1, "first_run": true,
		"net_name": "PLAYER", "net_avatar": 0, "net_last": {}, "net_room": {},
	}


func add_history(entry: Dictionary) -> void:
	history.push_front(entry)
	while history.size() > MAX_HISTORY:
		history.pop_back()


func to_json() -> String:
	return JSON.stringify({"version": VERSION, "settings": settings, "history": history, "resume": resume})


static func from_json(text: String) -> SaveData:
	var sd := SaveData.new()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return sd   # corrupt or empty: start fresh rather than crash
	var d: Dictionary = parsed
	if typeof(d.get("settings")) == TYPE_DICTIONARY:
		for k in d["settings"]:
			sd.settings[k] = d["settings"][k]
	if typeof(d.get("history")) == TYPE_ARRAY:
		sd.history = d["history"]
	if typeof(d.get("resume")) == TYPE_DICTIONARY:
		sd.resume = d["resume"]
	return sd


func write(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(to_json())
	f.close()
	return true


static func read(path: String) -> SaveData:
	if not FileAccess.file_exists(path):
		return SaveData.new()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return SaveData.new()
	var text := f.get_as_text()
	f.close()
	return from_json(text)
