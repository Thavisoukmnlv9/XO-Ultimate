class_name PixelText
extends Control
## Draws one line of text with the generated Thai pixel font (assets/fonts/thai.png), with an outline.
## Used for meme popups: Thai needs stacked marks that the BMFont labels cannot place. Latin letters
## are not in this atlas, so English lines use the normal UIKit labels instead (see `MemeLayer`).
## Never takes input.

const OUTLINE := Color("2b1a2e")

var text := "":
	set(v):
		text = v
		_relayout()
var color := Color("fff4dc"):
	set(v):
		color = v
		queue_redraw()
var outlined := true:
	set(v):
		outlined = v
		queue_redraw()
## Whole-number pixel scale of one font pixel.
var scale_px := 2:
	set(v):
		scale_px = maxi(1, v)
		_relayout()

static var _tex: Texture2D
var _laid: Dictionary = {"glyphs": [], "width": 0, "height": 18}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func texture() -> Texture2D:
	if _tex == null:
		_tex = load(ThaiShaper.FONT_PNG)
	return _tex


## Size in screen pixels for `s` at `px` scale (with the 1 px outline margin).
static func measure(s: String, px: int) -> Vector2:
	var l := ThaiShaper.layout(s)
	return Vector2((int(l["width"]) + 2) * px, (int(l["height"]) + 2) * px)


## Largest scale (1..max_px) at which `s` fits `max_w` pixels, 1 if none does.
static func fit_scale(s: String, max_w: int, max_px: int) -> int:
	for px in range(max_px, 0, -1):
		if int(measure(s, px).x) <= max_w:
			return px
	return 1


func _relayout() -> void:
	_laid = ThaiShaper.layout(text)
	custom_minimum_size = measure(text, scale_px)
	size = custom_minimum_size
	queue_redraw()


func _draw() -> void:
	var tex := texture()
	if tex == null:
		return
	var meta := ThaiShaper.meta()
	var gl: Dictionary = meta["glyphs"]
	var cw := int(meta.get("cell_w", 9))
	var ch := int(meta.get("cell_h", 18))
	var k := scale_px
	if outlined:
		for g in _laid["glyphs"]:
			var info: Dictionary = gl[str(int(g["cp"]))]
			var src := _src(info, cw, ch)
			for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var dst := Rect2(Vector2((1 + int(g["x"]) + o.x) * k, (1 + int(g["y"]) + o.y) * k), src.size * k)
				draw_texture_rect_region(tex, dst, src, OUTLINE)
	for g in _laid["glyphs"]:
		var info: Dictionary = gl[str(int(g["cp"]))]
		var src := _src(info, cw, ch)
		draw_texture_rect_region(tex, Rect2(Vector2((1 + int(g["x"])) * k, (1 + int(g["y"])) * k), src.size * k), src, color)


func _src(info: Dictionary, cw: int, ch: int) -> Rect2:
	# marks are 2 rows high at the top of their cell, everything else is a full cell
	var h := int(info.get("h", ch))
	return Rect2(int(info["x"]), int(info["y"]), cw if h == ch else int(info["w"]), h)
