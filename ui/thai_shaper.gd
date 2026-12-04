class_name ThaiShaper
extends RefCounted
## Places Thai text for the pixel font (assets/fonts/thai.png + thai.json, drawn by tools/art_font_thai.py).
## Pure: it turns a string into positioned glyphs, so it can be tested without drawing anything.
##
## Thai is written with marks stacked around a consonant. The cell is 18 rows high:
##   rows 0-5   marks above      (an above vowel, a tone mark on top of it)
##   rows 6-13  a normal consonant (tall ones start at row 4, tailed ones end at row 15)
##   rows 14-17 vowels below
## Per cluster: consonant (+ above vowel) (+ tone mark) (+ below vowel). "ำ" is a nikhahit above the
## consonant followed by a spacing "า". Leading vowels (เ แ โ ใ ไ) are ordinary spacing glyphs because
## Thai is typed in the order it is drawn.

const FONT_JSON := "res://assets/fonts/thai.json"
const FONT_PNG := "res://assets/fonts/thai.png"
const SPACE := 4
const SARA_AM := 0x0E33
const NIKHAHIT := 0x0E4D
const SARA_AA := 0x0E32

static var _meta: Dictionary = {}


static func meta() -> Dictionary:
	if _meta.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FONT_JSON))
		_meta = parsed if typeof(parsed) == TYPE_DICTIONARY else {"glyphs": {}, "cell_w": 9, "cell_h": 18}
	return _meta


static func cell_h() -> int:
	return int(meta().get("cell_h", 18))


static func glyph(cp: int) -> Dictionary:
	return meta()["glyphs"].get(str(cp), {})


static func has_glyph(cp: int) -> bool:
	return cp == 32 or cp == SARA_AM or not glyph(cp).is_empty()


static func is_thai(text: String) -> bool:
	for i in text.length():
		var cp := text.unicode_at(i)
		if cp >= 0x0E01 and cp <= 0x0E5B:
			return true
	return false


## Code points the font cannot draw (excluding spaces), as characters.
static func missing(text: String) -> Array:
	var out: Array = []
	for i in text.length():
		var cp := text.unicode_at(i)
		if not has_glyph(cp) and not out.has(text[i]):
			out.append(text[i])
	return out


## {"glyphs": [{"cp": int, "x": int, "y": int}], "width": int, "height": int}. (x, y) is where the glyph's
## atlas cell goes relative to the text origin; glyphs are drawn with their cell's top-left there.
static func layout(text: String) -> Dictionary:
	var clusters := _clusters(text)
	var out: Array = []
	var x := 0
	var gl: Dictionary = meta()["glyphs"]
	for c in clusters:
		var base: int = c["base"]
		if base == 32:
			x += SPACE
			continue
		var info: Dictionary = gl.get(str(base), {})
		if info.is_empty():
			continue
		out.append({"cp": base, "x": x, "y": 0})
		var w := int(info["w"])
		var tag := str(info.get("tag", "n"))
		var kind := str(info.get("kind", ""))
		if kind == "cons":
			var above: int = c["above"]
			var tone: int = c["tone"]
			var below: int = c["below"]
			var tall := tag == "a"
			var avy := 2 if tall else 4                          # row of an above vowel
			if above != 0:
				_mark(out, gl, above, x, w, avy)
			if tone != 0:
				_mark(out, gl, tone, x, w, avy - 2 if above != 0 else avy)
			if below != 0:
				_mark(out, gl, below, x, w, 16 if tag == "d" else 14)
		x += int(info["adv"])
		if bool(c["aa"]):
			var aa: Dictionary = gl.get(str(SARA_AA), {})
			if not aa.is_empty():
				out.append({"cp": SARA_AA, "x": x, "y": 0})
				x += int(aa["adv"])
	return {"glyphs": out, "width": maxi(0, x - 1), "height": cell_h()}


static func _mark(out: Array, gl: Dictionary, cp: int, base_x: int, base_w: int, y: int) -> void:
	var m: Dictionary = gl.get(str(cp), {})
	if m.is_empty():
		return
	var mw := int(m["w"])
	# centred over the consonant, nudged right: the stem of most Thai consonants is on the right
	var mx := base_x + clampi((base_w - mw + 1) / 2 + 1, 0, maxi(0, base_w - mw))
	out.append({"cp": cp, "x": mx, "y": y, "mark": true})


## Group code points into clusters {base, above, tone, below, aa}.
static func _clusters(text: String) -> Array:
	var out: Array = []
	var gl: Dictionary = meta()["glyphs"]
	for i in text.length():
		var cp := text.unicode_at(i)
		if cp == SARA_AM:
			if not out.is_empty():
				out.back()["above"] = NIKHAHIT
				out.back()["aa"] = true
			continue
		var info: Dictionary = gl.get(str(cp), {})
		var kind := str(info.get("kind", ""))
		if kind == "above" or kind == "tone" or kind == "below":
			if out.is_empty():
				continue
			out.back()[kind] = cp
			continue
		if cp == 32 or not info.is_empty():
			out.append({"base": cp, "above": 0, "tone": 0, "below": 0, "aa": false})
	return out
