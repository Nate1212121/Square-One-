class_name TrickGhost
extends Node2D
# Plays a GhostRecording on a see-through copy of the player, over and over, to show a trick.
# Add one to a level (Add Child Node -> TrickGhost) and drag a .tres from res://ghosts onto Recording.

@export var recording: GhostRecording
@export var player_scene: PackedScene = preload("res://scenes/player.tscn")
@export var ghost_color := Color(0.6, 0.85, 1.0, 0.45)  # last number = how see-through (0 to 1)
@export var pause_between_loops := 0.8                   # seconds to wait before replaying
@export var use_recorded_spot := true                    # move to where the trick was recorded

var puppet := CanvasGroup.new()   # the part that moves; this node stays at the trick's start
var parts: Array[Polygon2D] = []  # copies of the player's body and fists, in GhostRecording.PARTS order
var frame := 0
var wait := 0.0


func _ready() -> void:
	if use_recorded_spot and recording:
		global_position = recording.start_position

	# Copy the player's body and fists, so the ghost always looks like the real player.
	# The template never enters the scene tree, so its scripts and collision never run.
	var template := player_scene.instantiate()
	for part_name in GhostRecording.PARTS:
		var part: Polygon2D = template.get_node(part_name).duplicate()
		# fist_poses.gd moves the fists' editor offset into their position when the player starts,
		# so the recorded positions already include it. Clear it here or the fists get it twice.
		part.offset = Vector2.ZERO
		puppet.add_child(part)
		parts.append(part)
	template.free()

	puppet.move_child(parts[0], -1)   # body drawn over the fists, like the real player
	# self_modulate on a CanvasGroup fades the combined picture,
	# so the fists don't show through the body
	puppet.self_modulate = ghost_color
	add_child(puppet)

	if _has_frames():
		_show_frame(0)


func _physics_process(delta: float) -> void:
	if not _has_frames():
		return
	if wait > 0.0:
		wait -= delta
		return
	_show_frame(frame)
	frame += 1
	if frame >= recording.frame_count():
		frame = 0
		wait = pause_between_loops


func _has_frames() -> bool:
	return recording != null and recording.frame_count() > 0


func _show_frame(f: int) -> void:
	puppet.position = recording.positions[f]
	for i in parts.size():
		var k := f * parts.size() + i   # each frame stores one entry per part, one after another
		parts[i].position = recording.part_positions[k]
		parts[i].rotation = recording.part_rotations[k]
		parts[i].scale = recording.part_scales[k]
