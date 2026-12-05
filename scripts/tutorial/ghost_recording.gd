@tool
class_name GhostRecording
extends Resource

const PARTS := ["MainBody", "RightFist", "LeftFist"]

@export var start_position := Vector2.ZERO
@export var room_scene := ""
@export var room_offset := Vector2.ZERO
@export var positions := PackedVector2Array()
@export var part_positions := PackedVector2Array()
@export var part_rotations := PackedFloat32Array()
@export var part_scales := PackedVector2Array()

func frame_count() -> int:
	return positions.size()
