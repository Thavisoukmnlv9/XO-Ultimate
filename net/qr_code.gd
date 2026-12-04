class_name QrCode
extends RefCounted
## A small QR Code encoder: byte mode, versions 1-5, error correction L or M. It exists to show a
## room's join text (address and room code) so a phone camera can read it off the host's screen.
## 106 characters fit at level L and 84 at level M, plenty for "PIXELXO 192.168.100.200:47156 ABCD-EFGH".
##
## Pure functions, no engine nodes: `QrCode.encode(text)` returns a QrCode (or null if the text is
## too long) whose `modules` hold the matrix, and `to_image()` draws it with a quiet zone.
## Verified against macOS Vision (tools/qr_verify.swift) by tests/test_net_core.gd.

const MAX_VERSION := 5

# format bits for the error-correction level, then per version: [total codewords, EC codewords per block, blocks]
const ECC_BITS := {"L": 1, "M": 0}
const PARAMS := {
	"L": {1: [26, 7, 1], 2: [44, 10, 1], 3: [70, 15, 1], 4: [100, 20, 1], 5: [134, 26, 1]},
	"M": {1: [26, 10, 1], 2: [44, 16, 1], 3: [70, 26, 1], 4: [100, 18, 2], 5: [134, 24, 2]},
}
const ALIGN_AT := {1: -1, 2: 18, 3: 22, 4: 26, 5: 30}   # centre of the one alignment pattern (-1 = none)

var version: int = 1
var size: int = 21
var level: String = "M"
var mask: int = 0
var modules: PackedByteArray = PackedByteArray()   # size*size, 1 = dark, row by row

var _func: PackedByteArray = PackedByteArray()      # 1 = function module (not data, never masked)

static var _exp: PackedInt32Array = PackedInt32Array()
static var _log: PackedInt32Array = PackedInt32Array()


## Longest text that fits at the given level (bytes).
static func capacity(lvl: String = "M") -> int:
	var p: Array = PARAMS[lvl][MAX_VERSION]
	return int(p[0]) - int(p[1]) * int(p[2]) - 2


## Encode UTF-8 text, or null when it does not fit versions 1-5.
static func encode(text: String, lvl: String = "M") -> QrCode:
	var data := text.to_utf8_buffer()
	for v in range(1, MAX_VERSION + 1):
		var p: Array = PARAMS[lvl][v]
		var data_cw: int = int(p[0]) - int(p[1]) * int(p[2])
		if data.size() <= data_cw - 2:
			var q := QrCode.new()
			q._build(data, v, lvl)
			return q
	return null


func is_dark(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size and y < size and modules[y * size + x] == 1


## Black on white image with a quiet zone of `quiet` modules, each module `scale` pixels.
func to_image(scale: int = 4, quiet: int = 4) -> Image:
	var px := (size + quiet * 2) * scale
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for y in size:
		for x in size:
			if modules[y * size + x] == 1:
				img.fill_rect(Rect2i((x + quiet) * scale, (y + quiet) * scale, scale, scale), Color.BLACK)
	return img


# ------------------------------------------------------------------ building
func _build(data: PackedByteArray, v: int, lvl: String) -> void:
	version = v
	level = lvl
	size = 17 + 4 * v
	var p: Array = PARAMS[lvl][v]
	var total_cw: int = p[0]
	var ec_len: int = p[1]
	var blocks: int = p[2]
	var data_cw := total_cw - ec_len * blocks
	# bit stream: mode 0100, 8-bit count, bytes, terminator, byte padding, 0xEC / 0x11 padding
	var bits: Array = []
	_put(bits, 0b0100, 4)
	_put(bits, data.size(), 8)
	for b in data:
		_put(bits, b, 8)
	var cap_bits := data_cw * 8
	_put(bits, 0, mini(4, cap_bits - bits.size()))
	while bits.size() % 8 != 0:
		bits.append(0)
	var cw := PackedByteArray()
	for i in range(0, bits.size(), 8):
		var byte := 0
		for k in 8:
			byte = (byte << 1) | int(bits[i + k])
		cw.append(byte)
	var pad := 0xEC
	while cw.size() < data_cw:
		cw.append(pad)
		pad = 0x11 if pad == 0xEC else 0xEC
	var all := _interleave(cw, blocks, ec_len)
	_draw(all)


static func _put(bits: Array, value: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		bits.append((value >> i) & 1)


## Split the data into blocks, add Reed-Solomon codewords to each, and interleave.
func _interleave(cw: PackedByteArray, blocks: int, ec_len: int) -> PackedByteArray:
	_init_gf()
	var per := cw.size() / blocks   # all blocks are the same length for versions 1-5
	var gen := _generator(ec_len)
	var data_blocks: Array = []
	var ec_blocks: Array = []
	for b in blocks:
		var d := cw.slice(b * per, (b + 1) * per)
		data_blocks.append(d)
		ec_blocks.append(_remainder(d, gen))
	var out := PackedByteArray()
	for i in per:
		for b in blocks:
			out.append(data_blocks[b][i])
	for i in ec_len:
		for b in blocks:
			out.append(ec_blocks[b][i])
	return out


static func _init_gf() -> void:
	if _exp.size() > 0:
		return
	_exp.resize(512)
	_log.resize(256)
	var x := 1
	for i in 255:
		_exp[i] = x
		_log[x] = i
		x <<= 1
		if x & 0x100:
			x ^= 0x11D
	for i in range(255, 512):
		_exp[i] = _exp[i - 255]


static func _mul(a: int, b: int) -> int:
	if a == 0 or b == 0:
		return 0
	return _exp[_log[a] + _log[b]]


## Coefficients (highest power first, leading 1 omitted) of the product of (x - a^i), i < degree.
static func _generator(degree: int) -> PackedByteArray:
	var g := PackedByteArray()
	g.resize(degree)
	g[degree - 1] = 1
	var root := 1
	for i in degree:
		for j in degree:
			g[j] = _mul(g[j], root)
			if j + 1 < degree:
				g[j] ^= g[j + 1]
		root = _mul(root, 2)
	return g


static func _remainder(data: PackedByteArray, gen: PackedByteArray) -> PackedByteArray:
	var rem := PackedByteArray()
	rem.resize(gen.size())
	for b in data:
		var factor: int = b ^ rem[0]
		rem = rem.slice(1)
		rem.append(0)
		for i in gen.size():
			rem[i] ^= _mul(gen[i], factor)
	return rem


# ------------------------------------------------------------------ drawing
func _draw(codewords: PackedByteArray) -> void:
	modules.resize(size * size)
	_func.resize(size * size)
	modules.fill(0)
	_func.fill(0)
	_function_patterns()
	_place(codewords)
	var best := -1
	var best_penalty := 1 << 30
	for m in 8:
		_apply_mask(m)
		_format_bits(m)
		var pen := _penalty()
		if pen < best_penalty:
			best_penalty = pen
			best = m
		_apply_mask(m)   # undo (xor twice)
	mask = best
	_apply_mask(best)
	_format_bits(best)


func _set_func(x: int, y: int, dark: bool) -> void:
	modules[y * size + x] = 1 if dark else 0
	_func[y * size + x] = 1


func _function_patterns() -> void:
	for i in size:
		_set_func(6, i, i % 2 == 0)
		_set_func(i, 6, i % 2 == 0)
	_finder(3, 3)
	_finder(size - 4, 3)
	_finder(3, size - 4)
	var a: int = ALIGN_AT[version]
	if a > 0:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				_set_func(a + dx, a + dy, maxi(absi(dx), absi(dy)) != 1)
	_format_bits(0)   # reserves the format areas


func _finder(cx: int, cy: int) -> void:
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var x := cx + dx
			var y := cy + dy
			if x >= 0 and x < size and y >= 0 and y < size:
				var dist := maxi(absi(dx), absi(dy))
				_set_func(x, y, dist != 2 and dist != 4)


func _format_bits(m: int) -> void:
	var data: int = (int(ECC_BITS[level]) << 3) | m
	var rem := data
	for i in 10:
		rem = (rem << 1) ^ ((rem >> 9) * 0x537)
	var bits := ((data << 10) | (rem & 0x3FF)) ^ 0x5412
	for i in range(0, 6):
		_set_func(8, i, ((bits >> i) & 1) != 0)
	_set_func(8, 7, ((bits >> 6) & 1) != 0)
	_set_func(8, 8, ((bits >> 7) & 1) != 0)
	_set_func(7, 8, ((bits >> 8) & 1) != 0)
	for i in range(9, 15):
		_set_func(14 - i, 8, ((bits >> i) & 1) != 0)
	for i in range(0, 8):
		_set_func(size - 1 - i, 8, ((bits >> i) & 1) != 0)
	for i in range(8, 15):
		_set_func(8, size - 15 + i, ((bits >> i) & 1) != 0)
	_set_func(8, size - 8, true)   # the always-dark module


func _place(codewords: PackedByteArray) -> void:
	var i := 0
	var total := codewords.size() * 8
	var right := size - 1
	while right >= 1:
		if right == 6:
			right = 5
		for vert in size:
			for j in 2:
				var x := right - j
				var upward := ((right + 1) & 2) == 0
				var y := size - 1 - vert if upward else vert
				if _func[y * size + x] == 0 and i < total:
					modules[y * size + x] = (codewords[i >> 3] >> (7 - (i & 7))) & 1
					i += 1
		right -= 2


static func _mask_hit(m: int, x: int, y: int) -> bool:
	match m:
		0: return (x + y) % 2 == 0
		1: return y % 2 == 0
		2: return x % 3 == 0
		3: return (x + y) % 3 == 0
		4: return (x / 3 + y / 2) % 2 == 0
		5: return x * y % 2 + x * y % 3 == 0
		6: return (x * y % 2 + x * y % 3) % 2 == 0
	return ((x + y) % 2 + x * y % 3) % 2 == 0


func _apply_mask(m: int) -> void:
	for y in size:
		for x in size:
			if _func[y * size + x] == 0 and _mask_hit(m, x, y):
				modules[y * size + x] ^= 1


## The standard four penalty rules (runs, 2x2 blocks, finder-like patterns, dark balance).
func _penalty() -> int:
	var score := 0
	for horizontal in [true, false]:
		for a in size:
			var run := 1
			var prev := -1
			var window := 0
			for b in size:
				var v := modules[(a * size + b) if horizontal else (b * size + a)]
				if v == prev:
					run += 1
					if run == 5:
						score += 3
					elif run > 5:
						score += 1
				else:
					prev = v
					run = 1
				window = ((window << 1) | v) & 0x7FF
				if b >= 10 and (window == 0b00001011101 or window == 0b10111010000):
					score += 40
	for y in size - 1:
		for x in size - 1:
			var c := modules[y * size + x]
			if c == modules[y * size + x + 1] and c == modules[(y + 1) * size + x] and c == modules[(y + 1) * size + x + 1]:
				score += 3
	var dark := 0
	for v in modules:
		dark += v
	var total := size * size
	score += (((absi(dark * 20 - total * 10) + total - 1) / total) - 1) * 10
	return score
