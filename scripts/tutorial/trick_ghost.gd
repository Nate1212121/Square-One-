@tool
class_name TrickGhost
extends Node2D
# Plays a GhostRecording on a see-through copy of the player, over and over, to show a trick.
# Add one to a room scene (Add Child Node -> TrickGhost) and drag a .tres from res://ghosts onto
# Recording: the ghost jumps to where the trick was recorded, and the editor shows its first
# pose and its path so you can see it. (Recordings remember which room they were made in and
# where in it, so this works in the room's own scene even though the room sits somewhere else
# in the tower. Recordings from before that can only be placed while the game runs.)
# It stays hidden until the player has spent Appear After seconds within Show Distance of the
# trick (they look stuck), then fades in and plays the trick from the top. Once it has shown,
# it fades out when the player walks away and straight back in when they return.

@export var recording: GhostRecording:
	set(value):
		recording = value
		if Engine.is_editor_hint() and is_node_ready():
			if use_recorded_spot:
				move_to_recorded_spot()
			_show_preview()
@export var player_scene: PackedScene = preload("res://scenes/player.tscn")
@export var ghost_color := Color(0.6, 0.85, 1.0, 0.45):  # last number = how see-through (0 to 1)
	set(value):
		ghost_color = value
		if Engine.is_editor_hint() and is_node_ready():
			_show_preview()
@export var pause_between_loops := 0.8                   # seconds to wait before replaying
# On: the ghost goes where the trick was recorded (when you pick a recording, and when the game
# starts). Off: it plays wherever you drag it, the node being where the trick starts.
@export var use_recorded_spot := true:
	set(value):
		use_recorded_spot = value
		if value and Engine.is_editor_hint() and is_node_ready():
			move_to_recorded_spot()
@export_tool_button("Move To Recorded Spot", "ToolMove") var move_button := move_to_recorded_spot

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
	# internal: never saved into the scene or copied when the node is duplicated in the editor
	add_child(puppet, false, Node.INTERNAL_MODE_FRONT)

	if Engine.is_editor_hint():
		_show_preview()
		_snap_when_opened.call_deferred()
		return

	if use_recorded_spot:
		move_to_recorded_spot()
	revealed = appear_after <= 0.0
	_apply_fade()
	if _has_frames():
		_show_frame(0)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not _has_frames():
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


## Puts the ghost where its trick was recorded.
func move_to_recorded_spot() -> void:
	if recording == null:
		return
	var room := _room_around_me()
	if recording.room_scene != "":
		if room == null:
			room = _find_room(recording.room_scene)   # e.g. the ghost sits in tower.tscn itself
		if room:
			global_position = room.global_position + recording.room_offset
			return
	# An old recording that only knows its spot in the game world. While the game runs that's
	# right; in a room's own scene the room isn't where it is in the tower, so leave it be.
	if not Engine.is_editor_hint() or room == null:
		global_position = recording.start_position


# Editor: opening the scene shows the ghost where the game will put it. Only in the scene the
# ghost belongs to: moving it inside a room instanced in tower.tscn would save an override there.
func _snap_when_opened() -> void:
	if use_recorded_spot and is_inside_tree() and owner == get_tree().edited_scene_root:
		move_to_recorded_spot()


func _get_configuration_warnings() -> PackedStringArray:
	if recording == null:
		return ["Drag a recording from res://ghosts onto Recording."]
	var room := _room_around_me()
	if recording.room_scene == "":
		if room and use_recorded_spot:
			return ["This recording was made before recordings remembered their room, so the editor can't show where it goes (it still goes to the right spot when the game runs). Record it again, or turn off Use Recorded Spot and drag the ghost to where the trick starts."]
	elif room and room.scene_file_path != recording.room_scene and use_recorded_spot:
		return ["This trick was recorded in %s, but this ghost is in %s. It's placed at the same spot in this room." % [recording.room_scene.get_file(), room.scene_file_path.get_file()]]
	return []


# The Room this ghost is inside (in its scene or in the tower), or null.
func _room_around_me() -> Room:
	var node := get_parent()
	while node:
		if node is Room:
			return node
		node = node.get_parent()
	return null


# The room made from this scene, anywhere in the scene being edited / played.
func _find_room(scene_path: String) -> Room:
	var top := get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if top == null:
		return null
	for node in top.find_children("*", "Node2D", true, false):
		if node is Room and node.scene_file_path == scene_path:
			return node
	return null


func _has_frames() -> bool:
	return recording != null and recording.frame_count() > 0


# Editor: the ghost in its first pose, fully shown, and its path drawn as a line.
func _show_preview() -> void:
	fade = 1.0
	_apply_fade()
	if _has_frames():
		_show_frame(0)
	queue_redraw()
	update_configuration_warnings()


func _draw() -> void:
	if Engine.is_editor_hint() and _has_frames() and recording.frame_count() > 1:
		draw_polyline(recording.positions, Color(ghost_color, 0.9), 1.0)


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
