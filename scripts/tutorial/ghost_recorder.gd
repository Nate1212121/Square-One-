class_name GhostRecorder
extends Node

@export var save_path := "res://ghosts/new_trick.tres"

var recording := false
var rec: GhostRecording
var positions := PackedVector2Array()
var part_positions := PackedVector2Array()
var part_rotations := PackedFloat32Array()
var part_scales := PackedVector2Array()

@onready var player: Node2D = get_parent()

func _ready() -> void:
	# res:// can't be written to in an exported game, so the recorder only exists when run from the editor
	if not OS.has_feature("editor"):
		queue_free()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		if recording: _save()
		else: _start()

func _start():
	recording = true
	rec = GhostRecording.new()
	rec.start_position = player.global_position
	# Remember the room too, so a TrickGhost dropped into that room's scene can put itself
	# in the right spot (the room scene doesn't know where the room sits in the tower).
	for room in get_tree().get_nodes_in_group("rooms"):
		if room.get_world_rect().has_point(player.global_position):
			rec.room_scene = room.scene_file_path
			rec.room_offset = player.global_position - room.global_position
			break
	positions.clear()
	part_positions.clear()
	part_rotations.clear()
	part_scales.clear()
	print_debug("START RECORDING in ", rec.room_scene if rec.room_scene else "no room")

func _physics_process(delta: float) -> void:
	if not recording: return
	
	# relative position of the PLAYER node to the start
	positions.append(player.global_position - rec.start_position)
	
	for part_name in GhostRecording.PARTS:
		var part = player.get_node(part_name)
		# relative to the player
		part_positions.append(part.position)
		part_rotations.append(part.rotation)
		part_scales.append(part.scale)

func _save() -> void:
	recording = false
	rec.positions = positions
	rec.part_positions = part_positions
	rec.part_scales = part_scales
	rec.part_rotations = part_rotations
	
	DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	var path := _unused_path()
	ResourceSaver.save(rec, path)
	print("END RECORDING: SAVED %d FRAMES TO %s" % [rec.frame_count(), path])

# new_trick.tres, then new_trick_2.tres, new_trick_3.tres... so a new recording never overwrites an old one
func _unused_path() -> String:
	var path := save_path
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s_%d.%s" % [save_path.get_basename(), n, save_path.get_extension()]
		n += 1
	return path
