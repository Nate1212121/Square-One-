class_name DoorReveal
extends Node2D
# Flicking a lever that has Reveal Doors set: the camera cuts straight to each of those doors
# in turn and watches it shut or open, then cuts back to Dad (bigpuzzle1: the main door each
# lever shuts, then the one it opens). The doors wait for the camera: they're held as they
# were until it's looking at them. A door that's already on screen gets no cut of its own.
# Dad is frozen while it plays, and can't be hurt (like the other cutscenes).
#
# It plays the first time each lever is flicked (once per game). After that (say Dad died and
# the room reset the lever), the doors just change, as before.
#
# Lever.flip() starts it. This node is the camera's target while it plays.

const BEFORE_FIRST_CUT := 0.35   # seconds on Dad and the lever, after the flick
const BEFORE_MOVE := 0.35        # looking at a door before it moves
const WATCH := 0.9               # watching it shut or open, before the next cut
const ON_SCREEN_MARGIN := 24.0   # a door this far inside the screen edges needs no cut

static var _seen := {}           # levers (by node path) whose reveal has played this game
static var _playing := false     # one at a time (a thrown kid could flick another lever meanwhile)

var _lever: Lever
var _doors: Array[PistonDoor] = []
var _room: Room
var _player: CharacterBody2D
var _cam: RoomCamera
var _old_target: Node2D


# The lever calls this as it flips: holds its doors and plays the reveal, if it hasn't yet.
static func start(lever: Lever, door_paths: Array[NodePath]) -> void:
	if _seen.has(str(lever.get_path())):
		return
	var reveal := DoorReveal.new()
	reveal._lever = lever
	for path in door_paths:
		var door := lever.get_node_or_null(path) as PistonDoor
		if door:
			reveal._doors.append(door)
		else:
			push_warning("%s: Reveal Doors has %s, which isn't a door." % [lever.get_path(), path])
	if reveal._doors.is_empty():
		reveal.free()
		return
	for door in reveal._doors:
		door.held = true   # not yet: each one moves when the camera's on it
	reveal.name = "DoorReveal"
	reveal.top_level = true
	lever.add_child(reveal)


func _ready() -> void:
	var node := _lever.get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	_room = node as Room
	_play()


func _play() -> void:
	# Wait for Dad to land (not mid-jump, mid-throw or in slow motion) and any other cutscene to end
	while not _can_start():
		if _should_give_up():
			_let_go_of_doors()   # the doors just change, as if there were no reveal
			queue_free()
			return
		await get_tree().physics_frame

	_seen[str(_lever.get_path())] = true
	_playing = true
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = true   # no pausing, and no other cutscene, while it plays
	_freeze_player(true)
	_old_target = _cam.target
	# Only the doors the lever really changes (another of a door's triggers could still be off)
	for door in _doors.duplicate():
		if not door.would_move():
			door.held = false
			_doors.erase(door)

	await _wait(BEFORE_FIRST_CUT)
	for door in _doors:
		if not is_instance_valid(door):
			continue
		if not _on_screen(door):
			_cut_to(_middle_of(door))
		await _wait(BEFORE_MOVE)
		door.held = false   # it slams shut / opens now, on camera
		await _wait(WATCH)

	_cut_to_dad()
	_freeze_player(false)
	if director:
		director.busy = false
	_playing = false
	queue_free()


func _can_start() -> bool:
	if _playing:
		return false
	if _player == null:
		_player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if _player == null:
			return false
	if not _player.is_on_floor() or DeathEffect.is_dying(_player):
		return false
	if _player.process_mode == Node.PROCESS_MODE_DISABLED:
		return false   # frozen for another cutscene
	if Engine.time_scale != 1.0:
		return false   # aiming (slow-mo) or a hit-stop
	var director := get_tree().get_first_node_in_group("story_director")
	if director and director.busy:
		return false
	_cam = get_viewport().get_camera_2d() as RoomCamera
	return _cam != null


# No reveal after all: Dad died before it could start (the room reset the lever), or left the
# room, or there's no room camera to move.
func _should_give_up() -> bool:
	if not is_instance_valid(_lever) or not _lever.is_on():
		return true
	if _room == null or not get_viewport().get_camera_2d() is RoomCamera:
		return true
	if _player and not _room.get_world_rect().has_point(_player.global_position):
		return true
	var director := get_tree().get_first_node_in_group("story_director")
	return director != null and director.climb_over


func _let_go_of_doors() -> void:
	for door in _doors:
		if is_instance_valid(door):
			door.held = false


# --- The camera -----------------------------------------------------------------

# Straight there, no slide: the room camera jumps to whatever it's following.
func _cut_to(point: Vector2) -> void:
	global_position = point
	_cam.target = self
	_jump_camera()


func _cut_to_dad() -> void:
	_cam.target = _old_target if is_instance_valid(_old_target) else _player
	_jump_camera()


func _jump_camera() -> void:
	_cam.has_room = false   # RoomCamera: jump to the target's room and framing next frame
	_cam.slide_t = 1.0      # (and don't finish a slide from where it was)


func _middle_of(door: PistonDoor) -> Vector2:
	return door.to_global(door.get_gap_size() / 2.0)


# The camera already shows the whole door, with room to spare.
func _on_screen(door: PistonDoor) -> bool:
	var half := _cam.get_viewport_rect().size / _cam.zoom / 2.0
	var view := Rect2(_cam.global_position - half, half * 2.0).grow(-ON_SCREEN_MARGIN)
	var gap := Rect2(door.global_position, door.get_gap_size())
	return view.encloses(gap)


# Waits in real time (a hit-stop from a thrown kid doesn't stretch it).
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, true, true).timeout


# Frozen for the reveal: Dad can't move, and can't die either (DeathEffect.kill skips a
# player marked "dying"; guards and turrets ignore one). Same as StoryDirector's.
func _freeze_player(frozen: bool) -> void:
	if frozen:
		_player.velocity = Vector2.ZERO
		_player.set_meta("dying", true)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _player.has_meta("dying"):
			_player.remove_meta("dying")
		_player.process_mode = Node.PROCESS_MODE_INHERIT
