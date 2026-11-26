class_name GhostRecording
extends Resource

const PARTS := ["MainBody", "RightFist", "LeftFist"]

@export var start_position := Vector2.ZERO          # where the trick began in the level
@export var positions := PackedVector2Array()       # player position each frame, relative to start
@export var part_positions := PackedVector2Array()  # PARTS.size() entries per frame
@export var part_rotations := PackedFloat32Array()
@export var part_scales := PackedVector2Array()

func frame_count() -> int:
	return positions.size()
