class_name TrickGhost
extends Node2D
# Plays a GhostRecording on a see-through copy of the player, over and over, to show a trick.
# Add one to a level (Add Child Node -> TrickGhost) and drag a .tres from res://ghosts onto Recording.
# It stays hidden until the player has spent Appear After seconds within Show Distance of the
# trick (they look stuck), then fades in and plays the trick from the top. Once it has shown,
# it fades out when the player walks away and straight back in when they return.

@export var recording: GhostRecording
@export var player_scene: PackedScene = preload("res://scenes/player.tscn")
@export var ghost_color := Color(0.6, 0.85, 1.0, 0.45)  # last number = how see-through (0 to 1)
@export var pause_between_loops := 0.8                   # seconds to wait before replaying
@export var use_recorded_spot := true                    # move to where the trick was recorded

@export_group("When It Shows")
@export var appear_after := 5.0     # seconds the player has to spend near the trick before the ghost fades in (0 = right away)
@export var show_distance := 200.0  # how close (pixels) the player has to be to the ghost's path to see it (0 = from anywhere)
@export var fade_time := 0.6        # seconds to fade fully in or out

var puppet := CanvasGroup.new()   # the part that moves; this node stays at the trick's start
var parts: Array[Polygon2D] = []  # copies of the player's body and fists, in GhostRecording.PARTS order
var frame := 0
var wait := 0.0
var near_time := 0.0   # seconds the player has spent within show_distance so far
var revealed := false  # appear_after has passed: from now on it only depends on distance
var fade := 0.0        # 0 = hidden, 1 = fully shown
var player: Node2D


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
	add_child(puppet)
	revealed = appear_after <= 0.0
	_apply_fade()

	if _has_frames():
		_show_frame(0)


func _physics_process(delta: float) -> void:
	if not _has_frames():
		return

	var near := _player_is_near()
	if near and not revealed:
		near_time += delta
		revealed = near_time >= appear_after
	var target := 1.0 if revealed and near else 0.0
	fade = move_toward(fade, target, delta / maxf(fade_time, 0.01))
	_apply_fade()
	if fade <= 0.0:
		# hidden: start the trick from the beginning the next time it shows
		frame = 0
		wait = 0.0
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


# self_modulate on a CanvasGroup fades the combined picture, so the fists don't show through the body
func _apply_fade() -> void:
	puppet.self_modulate = Color(ghost_color, ghost_color.a * fade)
	puppet.visible = fade > 0.0


# Is the player within show_distance of anywhere along the trick's path?
func _player_is_near() -> bool:
	if show_distance <= 0.0:
		return true
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as Node2D
		if player == null:
			return false
	var spot := to_local(player.global_position)   # same space as recording.positions
	var reach := show_distance * show_distance
	for point in recording.positions:
		if spot.distance_squared_to(point) <= reach:
			return true
	return false


func _show_frame(f: int) -> void:
	puppet.position = recording.positions[f]
	for i in parts.size():
		var k := f * parts.size() + i   # each frame stores one entry per part, one after another
		parts[i].position = recording.part_positions[k]
		parts[i].rotation = recording.part_rotations[k]
		parts[i].scale = recording.part_scales[k]
