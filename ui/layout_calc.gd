class_name LayoutCalc
extends RefCounted
## Responsive layout maths, pure functions so they can be unit-tested headless.
## The window is scaled by a whole number only (crisp pixels). The scale is the biggest integer that
## still leaves a usable game-pixel viewport; the viewport then simply grows to fill the window.

const TILE_SIZES := [32, 36, 40, 44, 48, 52]
const FRAME := 14
const GAP := 2
const MIN_LANDSCAPE := Vector2i(480, 300)
const MIN_PORTRAIT := Vector2i(320, 520)
const SIDE_W := 104            # landscape HUD column on each side of the board
const TOP_H := 52              # portrait: turn bar
const BOTTOM_H := 112          # portrait: player status + inventory
const MARGIN := 8


static func is_portrait(window: Vector2i) -> bool:
	return window.y > window.x


static func scale_for(window: Vector2i) -> int:
	var minv := MIN_PORTRAIT if is_portrait(window) else MIN_LANDSCAPE
	return maxi(1, int(floor(minf(float(window.x) / minv.x, float(window.y) / minv.y))))


static func viewport_for(window: Vector2i) -> Vector2i:
	var s := scale_for(window)
	return Vector2i(window.x / s, window.y / s)   # floor: the engine then picks exactly this whole scale


static func board_px(n: int, cell: int) -> int:
	return 2 * FRAME + n * cell + (n - 1) * GAP


## Everything the game screen needs for a window of `window` physical pixels and an n x n board.
static func compute(window: Vector2i, n: int) -> Dictionary:
	return compute_for_viewport(viewport_for(window), scale_for(window), n)


static func compute_for_viewport(vp: Vector2i, scale: int, n: int) -> Dictionary:
	var portrait := vp.y > vp.x
	var area: Rect2i
	if portrait:
		area = Rect2i(MARGIN, TOP_H + MARGIN, vp.x - 2 * MARGIN, vp.y - TOP_H - BOTTOM_H - 2 * MARGIN)
	else:
		area = Rect2i(SIDE_W, MARGIN, vp.x - 2 * SIDE_W, vp.y - 2 * MARGIN)
	var avail := mini(area.size.x, area.size.y)
	var cell := TILE_SIZES[0]
	for t in TILE_SIZES:
		if board_px(n, t) <= avail:
			cell = t
	var bp := board_px(n, cell)
	var pos := Vector2i(area.position.x + (area.size.x - bp) / 2, area.position.y + (area.size.y - bp) / 2)
	return {
		"portrait": portrait, "scale": scale, "viewport": vp, "cell": cell, "board_px": bp,
		"board_pos": pos, "area": area,
		"fits": bp <= area.size.x and bp <= area.size.y,
	}
