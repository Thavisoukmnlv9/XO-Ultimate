class_name PresetStore
extends RefCounted
## Saved custom rooms (user://presets.json). The six built-in presets are always listed first;
## saving under a built-in name stores your own version, and reset() brings the original back.

const PATH := "user://presets.json"

var path: String = PATH
var _saved: Array = []   # [RuleSet dicts]


func _init(p: String = PATH) -> void:
	path = p
	load_all()


func load_all() -> void:
	_saved = []
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return
	for d in j.data.get("presets", []):
		if typeof(d) == TYPE_DICTIONARY:
			var r := RuleSet.from_dict(d)
			if r.validate() == "" and find_saved(r.name) < 0:
				_saved.append(r.to_dict())


func _write() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"version": 1, "presets": _saved}, "  "))
	return true


## Every preset name: built-ins first (your saved version if you changed one), then your own.
func names() -> Array:
	var out: Array = RuleSet.BUILTIN.duplicate()
	for d in _saved:
		if str(d["name"]) not in out:
			out.append(str(d["name"]))
	return out


func find_saved(n: String) -> int:
	for i in _saved.size():
		if str(_saved[i]["name"]) == n:
			return i
	return -1


func is_builtin(n: String) -> bool:
	return n in RuleSet.BUILTIN


## The preset called `n`, or null.
func get_rules(n: String) -> RuleSet:
	var i := find_saved(n)
	if i >= 0:
		return RuleSet.from_dict(_saved[i])
	if is_builtin(n):
		return RuleSet.builtin(n)
	return null


## Save (or overwrite) under r.name. Returns "" or a reason.
func save(r: RuleSet) -> String:
	var err := r.validate()
	if err != "":
		return err
	var i := find_saved(r.name)
	if i >= 0:
		_saved[i] = r.to_dict()
	else:
		if _saved.size() >= 40:
			return "Too many presets. Delete one first."
		_saved.append(r.to_dict())
	return "" if _write() else "Could not save."


## A copy named "<NAME> 2", "<NAME> 3", ... Returns the new name or "".
func duplicate_preset(n: String) -> String:
	var r := get_rules(n)
	if r == null:
		return ""
	var k := 2
	var base := n.substr(0, RuleSet.MAX_NAME - 3).strip_edges()
	var nn := "%s %d" % [base, k]
	while nn in names():
		k += 1
		nn = "%s %d" % [base, k]
	r.name = nn
	return nn if save(r) == "" else ""


## Built-ins: forget your changes. Your own presets: nothing to reset to (returns false).
func reset(n: String) -> bool:
	var i := find_saved(n)
	if not is_builtin(n) or i < 0:
		return false
	_saved.remove_at(i)
	_write()
	return true


func delete(n: String) -> bool:
	var i := find_saved(n)
	if i < 0 or is_builtin(n):
		return false
	_saved.remove_at(i)
	_write()
	return true
