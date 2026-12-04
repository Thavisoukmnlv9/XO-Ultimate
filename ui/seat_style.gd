class_name SeatStyle
extends RefCounted
## How each of the 8 party seats looks: a symbol shape plus a colour (never colour alone).
## Seat 1 is red X and seat 2 blue O, like the two-player game's Daruma and Mochi.

const SYMBOLS := ["X", "O", "TRIANGLE", "SQUARE", "STAR", "DIAMOND", "HEART", "MOON"]
const COLORS := [Color("dc5f43"), Color("6aa4dc"), Color("8fb258"), Color("f7cf63"),
	Color("8570b0"), Color("f8b25a"), Color("eba0b2"), Color("4fb0a8")]
## Default avatar (assets/ui/avatars.png frame) per seat.
const AVATARS := [0, 1, 2, 3, 4, 5, 6, 7]


static func color(seat: int) -> Color:
	return COLORS[clampi(seat - 1, 0, 7)]


static func symbol_name(seat: int) -> String:
	return SYMBOLS[clampi(seat - 1, 0, 7)]


## 12x12 symbol in the seat colour (assets/ui/symbols.png).
static func symbol(seat: int, pos: Vector2 = Vector2.ZERO) -> Sprite2D:
	var s := UIKit.sprite("res://assets/ui/symbols.png", pos)
	s.hframes = 8
	s.frame = clampi(seat - 1, 0, 7)
	return s
