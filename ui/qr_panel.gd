class_name QrPanel
extends Control
## "Join this room" sheet: a QR code of the join link, the room code and the address, for a phone
## camera or for typing. The code is drawn from net/qr_code.gd with whole-pixel modules.

signal closed


func _init(v: Vector2i, link: String, code: String, address: String) -> void:
	size = Vector2(v)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 85
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.10, 0.08, 0.6)
	dim.size = Vector2(v)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var q := QrCode.encode(link, "M")
	var bh := UIKit.th(22)
	var modules := (q.size + 4) if q != null else 0   # a 2-module quiet zone each side is drawn by the panel
	var avail := maxi(0, mini(v.x - 56, v.y - 120))
	var sc := maxi(1, avail / maxi(1, modules)) if q != null else 0
	var img_px := modules * sc
	var w := maxi(mini(v.x - 12, 300), img_px + 24)
	w = mini(w, v.x - 8)
	var h := 30 + img_px + 8 + 22 + bh + 16
	var p := UIKit.panel("paper", Vector2(w, h))
	p.position = UIKit.snap(Vector2((v.x - w) / 2.0, maxf(2.0, (v.y - h) / 2.0)))
	add_child(p)
	var t := UIKit.label("JOIN THIS ROOM", "dark2", HORIZONTAL_ALIGNMENT_CENTER)
	t.size = Vector2(w, 16)
	t.position = Vector2(0, 8)
	p.add_child(t)
	var y := 30
	if q != null:
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(q.to_image(sc, 2))
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.stretch_mode = TextureRect.STRETCH_KEEP
		tr.size = Vector2(img_px, img_px)
		tr.position = Vector2((w - img_px) / 2, y)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(tr)
		y += img_px + 8
	var c := UIKit.label("CODE %s" % code, "dark", HORIZONTAL_ALIGNMENT_CENTER)
	c.size = Vector2(w, 8)
	c.position = Vector2(0, y)
	p.add_child(c)
	var a := UIKit.label(address, "dark", HORIZONTAL_ALIGNMENT_CENTER)
	a.size = Vector2(w, 8)
	a.position = Vector2(0, y + 11)
	p.add_child(a)
	var b := PixelButton.new("CLOSE", w - 24, bh)
	b.position = Vector2(12, h - bh - 8)
	b.pressed.connect(func(): closed.emit())
	p.add_child(b)
	b.call_deferred("grab_focus")
