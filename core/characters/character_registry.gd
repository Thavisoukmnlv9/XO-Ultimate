class_name CharacterRegistry
extends RefCounted
## The party roster. The ids are the avatar ids stored in profiles and sent over the network, so
## new characters are only ever appended.

const COUNT := 9
const ANIMS := {   # name -> [atlas row, frames]; the same table is written to assets/meta.json by tools/art_chars.py
	"idle": [0, 4], "hop": [1, 5], "place": [2, 6], "attack": [3, 5],
	"damage": [4, 4], "victory": [5, 4], "defeat": [6, 3], "emote": [7, 8],
}
const EMOTES := ["love", "angry", "laugh", "cry"]   # two frames each inside the "emote" row
const FRAME := Vector2i(40, 44)
const COLUMNS := 8

static var _all: Array = []


static func all() -> Array:
	if _all.is_empty():
		_all = [
			CharacterDef.new(0, "daruma", "THE STUBBORN ONE", "FALLS DOWN SEVEN TIMES AND GETS UP EIGHT.", 0.8, "deep", Color("dc5f43")),
			CharacterDef.new(1, "mochi", "THE SOFT ONE", "SQUISHY, SWEET AND NEVER IN A HURRY.", 1.2, "round", Color("b3cc78")),
			CharacterDef.new(2, "tanuki", "THE TRICKSTER", "LOVES A PRANK AND A FULL BELLY.", 0.95, "round", Color("93592f")),
			CharacterDef.new(3, "kitsune", "THE CLEVER FOX", "SMILES AS IF SHE KNOWS YOUR NEXT MOVE.", 1.25, "bright", Color("eba0b2")),
			CharacterDef.new(4, "neko", "THE LUCKY CAT", "WAVES GOOD FORTUNE OVER THE WHOLE TABLE.", 1.15, "bright", Color("f8b25a")),
			CharacterDef.new(5, "kappa", "THE RIVER IMP", "POLITE, PROUD AND VERY FOND OF CUCUMBERS.", 1.0, "nasal", Color("56803c")),
			CharacterDef.new(6, "oni", "THE BIG SOFTIE", "LOOKS FIERCE. IS MOSTLY A TEDDY BEAR.", 0.7, "deep", Color("4f77bd")),
			CharacterDef.new(7, "slime", "THE WOBBLER", "BOUNCES BACK FROM ABSOLUTELY ANYTHING.", 1.4, "bubbly", Color("9a84c6")),
			CharacterDef.new(8, "ghost", "THE SHY SPIRIT", "HAUNTS THE BOARD, BUT POLITELY.", 1.3, "airy", Color("c9daf0")),
		]
	return _all


static func get_def(id: int) -> CharacterDef:
	return all()[clampi(id, 0, COUNT - 1)]


static func key_of(id: int) -> String:
	return get_def(id).key


static func name_of(id: int) -> String:
	return get_def(id).display_name()


static func atlas_path(id: int) -> String:
	return "res://assets/chars/%s.png" % key_of(id)


static func has_anim(anim: String) -> bool:
	return ANIMS.has(anim)


static func frames_of(anim: String) -> int:
	return int(ANIMS[anim][1]) if ANIMS.has(anim) else 0


## Atlas frame index of an animation frame (row * columns + column).
static func frame_index(anim: String, i: int) -> int:
	var row := int(ANIMS[anim][0])
	return row * COLUMNS + clampi(i, 0, frames_of(anim) - 1)


## Frames of one emote ("love", "angry", "laugh", "cry") within the "emote" row: [first, second].
static func emote_frames(name_: String) -> Array:
	var k := maxi(0, EMOTES.find(name_))
	return [k * 2, k * 2 + 1]
