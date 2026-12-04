extends Node
## Headless test runner:
##   godot --headless --path . res://tests/runner.tscn
## It runs as a scene (not --script) so the game's autoloads (Router, Settings, ...) exist.
## Optional: pass `-- soak` for the long AI-vs-AI soak test.

const SUITES := [
	"res://tests/test_board_win.gd",
	"res://tests/test_items.gd",
	"res://tests/test_flow.gd",
	"res://tests/test_ai_save_ui.gd",
	"res://tests/test_art_audio.gd",
	"res://tests/test_ui.gd",
	"res://tests/test_soak.gd",
]


func _ready() -> void:
	var total_checks := 0
	var failures: Array = []
	var tests_run := 0
	var t0 := Time.get_ticks_msec()
	for path in SUITES:
		var script = load(path)
		if script == null or not script.can_instantiate():
			failures.append("%s: failed to load (parse error?)" % path)
			continue
		var suite = script.new()
		var names: Array = []
		for m in suite.get_method_list():
			if String(m["name"]).begins_with("test_"):
				names.append(String(m["name"]))
		names.sort()
		for n in names:
			suite._current = "%s::%s" % [path.get_file(), n]
			suite.call(n)
			tests_run += 1
		total_checks += suite.checks
		failures.append_array(suite.fails)
		print("  %-28s %3d tests  %5d checks  %s" % [path.get_file(), names.size(), suite.checks,
			"OK" if suite.fails.is_empty() else "FAILED (%d)" % suite.fails.size()])
	print("")
	for f in failures:
		print("FAIL ", f)
	print("%d tests, %d checks, %d failures (%.1fs)" % [tests_run, total_checks, failures.size(),
		(Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit(1 if not failures.is_empty() else 0)
