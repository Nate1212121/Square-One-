@tool
class_name TrickGhost
extends Node2D

@export var recording: GhostRecording:
	set(value):
		recording = value
		if Engine.is_editor_hint() and is_node_ready():
			if use_recorded_spot:
				move_to_recorded_spot()
			_show_preview()
@export var player_scene: PackedScene = preload("res://scenes/player.tscn")
@export var ghost_color := Color(0.6, 0.85, 1.0, 0.45):
	set(value):
		ghost_color = value
		if Engine.is_editor_hint() and is_node_ready():
			_show_preview()
@export var pause_between_loops := 0.8
@export var use_recorded_spot := true:
	set(value):
		use_recorded_spot = value
		if value and Engine.is_editor_hint() and is_node_ready():
			move_to_recorded_spot()
@export_tool_button("Move To Recorded Spot", "ToolMove") var move_button := move_to_recorded_spot

@export_group("When It Shows")
@export var appear_after := 5.0
@export var show_distance := 200.0
@export var fade_time := 0.6

var puppet := CanvasGroup.new()
var parts: Array[Polygon2D] = []
var frame := 0
var wait := 0.0
var near_time := 0.0
var revealed := false
var fade := 0.0
var player: Node2D


func _ready() -> void:
	var template := player_scene.instantiate()
	for part_name in GhostRecording.PARTS:
		var part: Polygon2D = template.get_node(part_name).duplicate()
		part.offset = Vector2.ZERO
		puppet.add_child(part)
		parts.append(part)
	template.free()

	puppet.move_child(parts[0], -1)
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


func move_to_recorded_spot() -> void:
	if recording == null:
		return
	var room := _room_around_me()
	if recording.room_scene != "":
		if room == null:
			room = _find_room(recording.room_scene)
		if room:
			global_position = room.global_position + recording.room_offset
			return
	if not Engine.is_editor_hint() or room == null:
		global_position = recording.start_position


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


func _room_around_me() -> Room:
	var node := get_parent()
	while node:
		if node is Room:
			return node
		node = node.get_parent()
	return null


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


func _apply_fade() -> void:
	puppet.self_modulate = Color(ghost_color, ghost_color.a * fade)
	puppet.visible = fade > 0.0


func _player_is_near() -> bool:
	if show_distance <= 0.0:
		return true
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as Node2D
		if player == null:
			return false
	var spot := to_local(player.global_position)
	var reach := show_distance * show_distance
	for point in recording.positions:
		if spot.distance_squared_to(point) <= reach:
			return true
	return false


func _show_frame(f: int) -> void:
	puppet.position = recording.positions[f]
	for i in parts.size():
		var k := f * parts.size() + i
		parts[i].position = recording.part_positions[k]
		parts[i].rotation = recording.part_rotations[k]
		parts[i].scale = recording.part_scales[k]
