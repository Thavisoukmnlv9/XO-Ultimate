extends Node
## Owns the save file. Loaded in _init so every other autoload can read it in _ready.

const PATH := "user://pixel_xo_save.json"

var data: SaveData = SaveData.new()
var disabled: bool = false   # test bots run without touching the player's save file


func _init() -> void:
	data = SaveData.read(PATH)


func save() -> void:
	if not disabled:
		data.write(PATH)


func add_match(entry: Dictionary) -> void:
	data.add_history(entry)
	save()


func clear_history() -> void:
	data.history.clear()
	save()


func set_resume(d: Dictionary) -> void:
	data.resume = d
	save()


func clear_resume() -> void:
	if not data.resume.is_empty():
		data.resume = {}
		save()


func has_resume() -> bool:
	return not data.resume.is_empty()
