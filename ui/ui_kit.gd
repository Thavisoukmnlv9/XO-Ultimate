class_name UIKit
extends RefCounted
## Shared builders for pixel-perfect UI: cached textures, bitmap fonts, labels, 9-slice panels.

const FONT_SIZES := {"light": 9, "dark": 7, "light2": 18, "dark2": 14, "gold2": 18}
const GOLD := Color(1.0, 0.9, 0.55)
const DIM := Color(0.75, 0.7, 0.62)
const BAD := Color(1.0, 0.55, 0.5)

## True on tall (portrait / phone) layouts: controls grow to a 44-pixel touch target.
static var touch: bool = false
## True while a ScrollForm drag ends: the button under the finger must not fire on that release.
static var scroll_drag: bool = false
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
	return "res://assets/items/%s_idle.png" % ItemTypes.art_of(item)


static func short_name(text: String, n: int = 8) -> String:
	return text.substr(0, n)


## One of the roster portraits (32x32 frames in assets/ui/avatars.png).
static func avatar(id: int, pos: Vector2 = Vector2.ZERO) -> Sprite2D:
	var s := sprite("res://assets/ui/avatars.png", pos)
	s.hframes = CharacterRegistry.COUNT
	s.frame = clampi(id, 0, CharacterRegistry.COUNT - 1)
	return s


## Paper text field in the game's style. Text is forced to upper case (the bitmap font has no
## lower case); `cb` receives every change.
static func line_edit(initial: String, w: int, max_len: int, cb: Callable, h: int = 20) -> LineEdit:
	var e := LineEdit.new()
	e.text = initial
	e.max_length = max_len
	var eh := th(h)
	e.custom_minimum_size = Vector2(w, eh)
	e.size = Vector2(w, eh)
	e.add_theme_font_override("font", font("dark"))
	e.add_theme_font_size_override("font_size", FONT_SIZES["dark"])
	e.add_theme_color_override("font_color", Color.WHITE)
	e.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.45))
	e.add_theme_color_override("caret_color", Color("93592f"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("fff6e3")
	sb.set_border_width_all(2)
	sb.border_color = Color("93592f")
	sb.content_margin_left = 6
	sb.content_margin_right = 4
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	var sbf: StyleBoxFlat = sb.duplicate()
	sbf.border_color = Color("e8b23f")
	e.add_theme_stylebox_override("normal", sb)
	e.add_theme_stylebox_override("focus", sbf)
	e.add_theme_stylebox_override("read_only", sb)
	# LineEdit grows to the default theme's height when it enters the tree; put it back.
	e.ready.connect(func(): e.size = Vector2(w, eh))
	e.text_changed.connect(func(t: String):
		var up := t.to_upper()
		if up != t:
			var caret := e.caret_column
			e.text = up
			e.caret_column = caret
		cb.call(up))
	return e
