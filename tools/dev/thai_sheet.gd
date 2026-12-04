extends Control
## Developer sheet: draws every Thai line from memes.json plus the consonant table, then saves a PNG.
## godot --path . res://tools/dev/thai_sheet.tscn --resolution 960x1100 -- --out=/path/x.png

func _ready() -> void:
	var out := "/tmp/thai_sheet.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var bg := ColorRect.new()
	bg.color = Color("3a2c48")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var lines: Array = []
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/memes.json"))
	for ev in doc["events"]:
		for l in doc["events"][ev]["lines"]["th"]:
			lines.append(str(l["text"]))
	var all := ""
	for cp in range(0x0E01, 0x0E3B):
		all += char(cp)
	var y := 6
	var rows: Array = []
	for i in range(0, 44, 11):
		rows.append(all.substr(i, 11))
	rows.append(all.substr(44))
	var big := "--lines" not in OS.get_cmdline_user_args()
	if not big:
		rows = lines
	for t in rows:
		var p := PixelText.new()
		p.scale_px = 5 if big else 4
		p.text = t
		p.position = Vector2(8, y)
		add_child(p)
		y += int(p.size.y) + 2
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
