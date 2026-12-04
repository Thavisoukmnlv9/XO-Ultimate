class_name AnimSprite
extends Sprite2D
## Frame-stepped sprite sheet player (no interpolation, ever).

signal finished

var fps: float = 8.0
var loop: bool = true
var playing: bool = false
var _t: float = 0.0


func _init() -> void:
	centered = false


func play_sheet(path: String, frames: int, fps_: float = 8.0, loop_: bool = true, start_phase: float = 0.0) -> AnimSprite:
	texture = UIKit.tex(path)
	hframes = frames
	frame = 0
	fps = fps_
	loop = loop_
	_t = start_phase * frames
	playing = true
	if Settings.reduced_motion and loop:
		playing = false
		frame = 0
	set_process(playing)
	return self


func stop_at(f: int) -> void:
	playing = false
	frame = clampi(f, 0, maxi(hframes - 1, 0))
	set_process(false)


func _process(delta: float) -> void:
	if not playing:
		return
	_t += delta * fps
	var f := int(_t)
	if loop:
		frame = f % hframes
	elif f >= hframes:
		playing = false
		frame = hframes - 1
		set_process(false)
		finished.emit()
	else:
		frame = f
