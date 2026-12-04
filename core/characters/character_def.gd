class_name CharacterDef
extends RefCounted
## One playable character. Purely cosmetic: it never reaches the rules (a seat's symbol and colour
## decide who is who), so the same seed gives the same match whoever plays whom.
##
## `ability` is the hook for a future per-character ability. It is empty for every character and
## nothing reads it yet; the tests assert that, so a character can never change a match by accident.

var id: int = 0                   # also the avatar id in saves, the network protocol and assets/ui/avatars.png
var key: String = ""              # asset name: assets/chars/<key>.png
var title: String = ""            # "THE LUCKY CAT" (upper case: the pixel font has no lower case)
var blurb: String = ""
var ability: StringName = &""     # hook only; no character has an active ability
var voice_pitch: float = 1.0      # used by the voice generator (meme mode)
var voice_timbre: String = "round"
var color: Color = Color.WHITE    # a signature colour for UI accents


func _init(p_id: int = 0, p_key: String = "", p_title: String = "", p_blurb: String = "",
		p_pitch: float = 1.0, p_timbre: String = "round", p_color: Color = Color.WHITE) -> void:
	id = p_id
	key = p_key
	title = p_title
	blurb = p_blurb
	voice_pitch = p_pitch
	voice_timbre = p_timbre
	color = p_color


## The name shown in menus.
func display_name() -> String:
	return key.to_upper()
