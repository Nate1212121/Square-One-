class_name LockdownShutter
extends Node2D
# A steel shutter rolled up above a window in the trophy hall (scenes/story/lobby.tscn).
# When Dad takes the trophy the building locks down: it slams down over the window.
# The node's position is the window's top-left corner.

const SHUTTER := preload("res://assets/sprites/pieces/shutter.png")
const SLAM_SOUND := preload("res://assets/sound effects/trapdoor.wav")
const EDGE := 2   # the art's edges (2 px) stay as they are; the middle repeats to fit

@export var size := Vector2(32, 32)

var _look: NinePatchRect


func _ready() -> void:
	add_to_group("lockdown")
	_look = NinePatchRect.new()
	_look.texture = SHUTTER
	_look.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look.patch_margin_left = EDGE
	_look.patch_margin_right = EDGE
	_look.patch_margin_top = EDGE
	_look.patch_margin_bottom = EDGE
	_look.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	_look.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	_look.size = Vector2(size.x, 0)
	add_child(_look)


# Down it comes, after `delay` seconds.
func slam(delay: float) -> void:
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_property(_look, "size:y", size.y, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func(): CutsceneTools.play_sound(self, SLAM_SOUND, randf_range(0.8, 1.0), -2.0))
