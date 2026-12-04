class_name UIKit
extends RefCounted
## Shared builders for pixel-perfect UI: cached textures, bitmap fonts, labels, 9-slice panels.

const FONT_SIZES := {"light": 9, "dark": 7, "light2": 18, "dark2": 14, "gold2": 18}
const ITEM_SHEETS := {
	ItemTypes.Item.BOMB: "bomb", ItemTypes.Item.EXTRA1: "extra", ItemTypes.Item.EXTRA2: "extra",
	ItemTypes.Item.LASER: "laser", ItemTypes.Item.DEMON: "demon", ItemTypes.Item.SHIELD: "shield",
	ItemTypes.Item.SWAP: "swap", ItemTypes.Item.FREEZE: "freeze", ItemTypes.Item.MYSTERY: "mystery",
}
const GOLD := Color(1.0, 0.9, 0.55)
const DIM := Color(0.75, 0.7, 0.62)
const BAD := Color(1.0, 0.55, 0.5)

## True on tall (portrait / phone) layouts: controls grow to a 44-pixel touch target.
static var touch: bool = false
static var _tex_cache: Dictionary = {}
static var _font_cache: Dictionary = {}


static func tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


static func font(kind: String) -> Font:
	if not _font_cache.has(kind):
		_font_cache[kind] = load("res://assets/fonts/font_%s.fnt" % kind)
	return _font_cache[kind]


static func label(text: String, kind: String = "light", align: int = HORIZONTAL_ALIGNMENT_LEFT, wrap_width: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", FONT_SIZES[kind])
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_constant_override("line_spacing", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap_width > 0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap_width, 0)
		l.size = Vector2(wrap_width, 0)
	return l


static func tint(l: Label, c: Color) -> Label:
	l.add_theme_color_override("font_color", c)
	return l


static func text_width(text: String, kind: String = "light") -> int:
	return int(font(kind).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZES[kind]).x)


static func nine(path: String, margin: int, size: Vector2) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = tex(path)
	n.patch_margin_left = margin
	n.patch_margin_right = margin
	n.patch_margin_top = margin
	n.patch_margin_bottom = margin
	n.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	n.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	n.size = size
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return n


static func panel(kind: String, size: Vector2) -> NinePatchRect:
	return nine("res://assets/ui/panel_%s.png" % kind, 8, size)


static func sprite(path: String, pos: Vector2 = Vector2.ZERO) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex(path)
	s.centered = false
	s.position = pos
	return s


static func icon(name: String, pos: Vector2 = Vector2.ZERO) -> Sprite2D:
	return sprite("res://assets/ui/icon_%s.png" % name, pos)


## A Control wrapper so Sprite2D children take part in container layouts.
static func holder(size: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size
	c.size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func th(h: int) -> int:
	return maxi(h, 44) if touch else h


static func snap(v: Vector2) -> Vector2:
	return Vector2(roundf(v.x), roundf(v.y))


static func item_idle_path(item: int) -> String:
	return "res://assets/items/%s_idle.png" % ITEM_SHEETS.get(item, "bomb")


static func short_name(text: String, n: int = 8) -> String:
	return text.substr(0, n)
