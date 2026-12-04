extends ScreenBase
## Board size, win length, item amount, demon level, and (Battle) health / energy.

var mode: int = GameConfig.Mode.ADVANCED
var cfg: GameConfig = GameConfig.advanced(5, 4)
var _note: Label
var _win_row: SegRow
var opponent: String = ""


func setup(args: Dictionary) -> void:
	mode = int(args.get("mode", GameConfig.Mode.ADVANCED))
	opponent = str(args.get("opponent", ""))
	cfg = GameConfig.from_dict(Settings.get_value("last_config"))
	if cfg.mode == GameConfig.Mode.CLASSIC:
		cfg = GameConfig.advanced(5, 4)
	cfg.mode = mode
	if mode == GameConfig.Mode.BATTLE:
		if not cfg.hp_enabled and not cfg.energy_enabled:
			cfg.hp_enabled = true
			cfg.energy_enabled = true
	else:
		cfg.hp_enabled = false
		cfg.energy_enabled = false
	cfg.win_length = mini(cfg.win_length, cfg.board_size)


func on_back() -> void:
	Router.go("mode_select", {"opponent": opponent})


func build_content(v: Vector2i) -> void:
	add_back("mode_select", {"opponent": opponent})
	add_title("BATTLE SETTINGS" if mode == GameConfig.Mode.BATTLE else "GAME SETTINGS", 8)
	var rows := 4 + (2 if mode == GameConfig.Mode.BATTLE else 0)
	var pw := mini(420, v.x - 16)
	var rh := UIKit.th(20) + 8
	var ph := 22 + rows * rh + 22
	var panel := UIKit.panel("paper", Vector2(pw, ph))
	panel.position = UIKit.snap(Vector2(center_x(pw), 54))
	content.add_child(panel)
	var y := 14
	var board_row := _row(panel, y, "BOARD", ["4X4", "5X5", "6X6", "7X7"], [4, 5, 6, 7], cfg.board_size, 36)
	board_row.value_changed.connect(func(val):
		cfg.board_size = val
		cfg.win_length = mini(cfg.win_length, val)
		_win_row.set_value(cfg.win_length)
		_sync())
	y += rh
	_win_row = _row(panel, y, "WIN LINE", ["3", "4", "5"], [3, 4, 5], cfg.win_length, 36)
	_win_row.value_changed.connect(func(val):
		cfg.win_length = val
		_sync())
	y += rh
	_row(panel, y, "ITEMS", ["FEW", "NORMAL", "LOTS"], [0, 1, 2], cfg.items_level, 52).value_changed.connect(
		func(val): cfg.items_level = val)
	y += rh
	_row(panel, y, "DEMON", ["MILD", "WICKED", "CHAOS"], [0, 1, 2], cfg.demon_level, 52).value_changed.connect(
		func(val): cfg.demon_level = val)
	y += rh
	if mode == GameConfig.Mode.BATTLE:
		_row(panel, y, "HEALTH", ["OFF", "3", "5", "7"], [0, 3, 5, 7], cfg.max_hp if cfg.hp_enabled else 0, 36).value_changed.connect(
			func(val):
				cfg.hp_enabled = val > 0
				if val > 0:
					cfg.max_hp = val)
		y += rh
		_row(panel, y, "ENERGY", ["OFF", "ON"], [0, 1], 1 if cfg.energy_enabled else 0, 36).value_changed.connect(
			func(val): cfg.energy_enabled = (val == 1))
		y += rh
	_note = UIKit.label("", "dark", HORIZONTAL_ALIGNMENT_CENTER)
	_note.size = Vector2(pw, 10)
	_note.position = Vector2(0, ph - 18)
	panel.add_child(_note)
	_sync()
	var next := add_button("NEXT: PLAYERS", Vector2(center_x(150), 54 + ph + 10), 150, _next)
	next.call_deferred("grab_focus")


func _row(panel: Control, y: int, label: String, labels: Array, values: Array, initial, btn_w: int) -> SegRow:
	var l := UIKit.label(label, "dark")
	l.position = Vector2(12, y + (UIKit.th(20) - 8) / 2)
	panel.add_child(l)
	var seg := SegRow.new(labels, values, initial, btn_w, 20, 4)
	seg.position = Vector2(panel.size.x - seg.size.x - 12, y)
	panel.add_child(seg)
	return seg


## Disable win lengths that cannot fit and refresh the summary line.
func _sync() -> void:
	for wl in [3, 4, 5]:
		_win_row.set_enabled(wl, wl <= cfg.board_size)
	if _note:
		var err := cfg.validate()
		_note.text = err if err != "" else "%dX%d BOARD - %d IN A ROW WINS" % [cfg.board_size, cfg.board_size, cfg.win_length]


func _next() -> void:
	if cfg.validate() != "":
		AudioManager.play("invalid")
		return
	Settings.set_value("last_config", cfg.to_dict())
	Router.go("player_setup", {"config": cfg.to_dict(), "opponent": opponent})
