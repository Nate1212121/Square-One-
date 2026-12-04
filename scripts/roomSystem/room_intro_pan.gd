class_name RoomIntroPan
extends Node
# Put one in a room (as a child of the room's root): the first time the player comes into
# that room (once per game), the camera sweeps once round the room, clockwise, starting
# and ending on the player, to show what the room is about (bigpuzzle1: the three
# ground-pound doors on the way to its exit). The player is frozen while it plays.
#
# On the way round the camera pulls back to show more of the room, then closes in again,
# both eased; and it speeds up and slows down smoothly. Guards and turrets leave the
# frozen player alone (they ignore a player marked "dying", like in the other cutscenes).
#
# The path: an ellipse round the middle of the room, squared off a little (Squareness) so
# it passes near the corners, as big as it can be without the camera ever showing anything
# outside the room (so it shrinks while the camera is pulled back). The eased speed is
# measured along the path, so the camera doesn't rush along the long top and bottom and
# crawl up the sides.

## How long the sweep takes (seconds).
@export var duration := 8.0
## The camera's zoom at its widest, as a fraction of normal (0.7 = 30% further out).
@export_range(0.5, 1.0, 0.01) var widest_zoom := 0.7
## Seconds to pull back to the widest (and to close in again at the end).
@export var zoom_time := 2.0
## 0 = an ellipse; higher = more like a rounded rectangle, reaching further into the corners.
@export_range(0.0, 4.0, 0.1) var squareness := 1.0
## How long the player has to be standing in the room before it starts (seconds).
@export var settle_time := 0.3

const PATH_SAMPLES := 256

static var _seen := {}   # rooms (by node path) whose sweep has played this game

var _room: Room
var _player: CharacterBody2D
var _cam: RoomCamera
var _look: Node2D             # the camera's target while it plays
var _old_target: Node2D
var _base_zoom := Vector2.ONE
var _widest := 0.7            # widest_zoom, made sure the room still fills the screen
var _rect := Rect2()          # the room, in world coordinates
var _arc := PackedFloat32Array()   # how far round the path (0..1) each of its sample angles is
var _start_along := 0.0       # where on the path (0..1) the camera starts
var _start_offset := Vector2.ZERO  # from that point on the path to where the camera really was
var _settled := 0.0
var _playing := false
var _time := 0.0


func _ready() -> void:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	_room = node as Room
	if _room == null:
		push_warning("%s: RoomIntroPan has to be inside a room." % name)
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	if _playing:
		_time += delta
		var t := minf(_time / maxf(duration, 0.01), 1.0)
		_pan_to(t)
		if t >= 1.0:
			_finish()
		return
	if _seen.has(_key()):
		set_physics_process(false)
		return
	if _player == null:
		_player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if _player == null:
			return
	_settled = _settled + delta if _can_start() else 0.0
	if _settled >= settle_time:
		_start()


func _key() -> String:
	return str(_room.get_path())


# The player has come into the room and is standing in it, with nothing else going on.
func _can_start() -> bool:
	if not _room.get_world_rect().has_point(_player.global_position):
		return false
	if not _player.is_on_floor() or DeathEffect.is_dying(_player):
		return false
	if _player.process_mode == Node.PROCESS_MODE_DISABLED:
		return false   # frozen for another cutscene
	if Engine.time_scale != 1.0:
		return false   # aiming (slow-mo) or a hit-stop
	var director := get_tree().get_first_node_in_group("story_director")
	if director and (director.busy or director.climb_over):
		return false
	var cam := get_viewport().get_camera_2d() as RoomCamera
	if cam == null or not cam.has_room or cam.slide_t < 1.0:
		return false   # still sliding over from the room below
	return cam.current_room.is_equal_approx(_room.get_world_rect())


func _start() -> void:
	_seen[_key()] = true
	_cam = get_viewport().get_camera_2d() as RoomCamera
	_rect = _room.get_world_rect()
	_base_zoom = _cam.zoom
	# Never pull back so far that the screen is bigger than the room
	var view := _cam.get_viewport_rect().size
	var fits := maxf(view.x / _rect.size.x, view.y / _rect.size.y) / _base_zoom.x
	_widest = clampf(widest_zoom, minf(fits, 1.0), 1.0)

	# The path, and where on it the camera is now
	var start := _cam.global_position
	var reach := _reach(_base_zoom).max(Vector2.ONE)
	_build_arc(reach)
	var n := (start - _rect.get_center()) / reach
	_start_along = _along_at(atan2(_unsoft(n.y), _unsoft(n.x)))
	_start_offset = start - (_rect.get_center() + _shape(_angle_at(_start_along)) * reach)

	_freeze_player(true)
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = true   # no pausing, and no other cutscene, while it plays
	_look = Node2D.new()
	_room.add_child(_look)
	_look.global_position = start
	_old_target = _cam.target
	_cam.target = _look
	_time = 0.0
	_playing = true


# `t` (0..1) of the way through: the camera's zoom and where it's looking.
func _pan_to(t: float) -> void:
	var rise := clampf(zoom_time / maxf(duration, 0.01), 0.01, 0.5)
	var pulled_back := smoothstep(0.0, rise, t) * smoothstep(0.0, rise, 1.0 - t)   # 0 -> 1 -> 0, eased
	var zoom := _base_zoom * lerpf(1.0, _widest, pulled_back)
	var along := 0.5 - 0.5 * cos(PI * t)   # once round, eased: slow, fast, slow
	var point := _rect.get_center() + _shape(_angle_at(_start_along + along)) * _reach(zoom)
	# Starting a little off the path (the player wasn't exactly on it): drift onto it as
	# the camera pulls back, and back to the player at the end.
	point += _start_offset * (1.0 - pulled_back)
	_cam.zoom = zoom
	_look.global_position = point


func _finish() -> void:
	_playing = false
	set_physics_process(false)
	_cam.zoom = _base_zoom
	_cam.target = _old_target if is_instance_valid(_old_target) else _player
	_look.queue_free()
	_freeze_player(false)
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = false


# How far the camera's middle can go from the room's middle at this zoom without showing
# anything outside the room.
func _reach(zoom: Vector2) -> Vector2:
	var half_view := _cam.get_viewport_rect().size / zoom / 2.0
	return (_rect.size / 2.0 - half_view).max(Vector2.ZERO)


# --- The path ---------------------------------------------------------------------
# A loop round (0, 0) through (±1, 0) and (0, ±1). Angles grow clockwise on screen (y is
# down), so going round it from the bottom heads left first, then up, right and down.

func _shape(angle: float) -> Vector2:
	return Vector2(_soft(cos(angle)), _soft(sin(angle)))


# Squares the circle off: pushes -1..1 out toward the ends, smoothly.
func _soft(v: float) -> float:
	if squareness <= 0.0:
		return v
	return tanh(squareness * v) / tanh(squareness)


func _unsoft(v: float) -> float:
	if squareness <= 0.0:
		return clampf(v, -1.0, 1.0)
	var x := clampf(v, -1.0, 1.0) * tanh(squareness)
	return 0.5 * log((1.0 + x) / (1.0 - x)) / squareness   # atanh(x) / squareness


# Measures the path (stretched to `size`) so we can move along it at an even speed.
func _build_arc(size: Vector2) -> void:
	_arc.resize(PATH_SAMPLES + 1)
	_arc[0] = 0.0
	var length := 0.0
	var last := _shape(0.0) * size
	for i in range(1, PATH_SAMPLES + 1):
		var p := _shape(TAU * i / PATH_SAMPLES) * size
		length += last.distance_to(p)
		_arc[i] = length
		last = p
	for i in _arc.size():
		_arc[i] /= length


# The angle `along` (0..1, wrapping round) of the way round the path.
func _angle_at(along: float) -> float:
	along = fposmod(along, 1.0)
	var i := clampi(_arc.bsearch(along), 1, PATH_SAMPLES)
	var w := inverse_lerp(_arc[i - 1], _arc[i], along)
	return TAU * (i - 1 + w) / PATH_SAMPLES


# How far round the path (0..1) this angle is.
func _along_at(angle: float) -> float:
	var x := fposmod(angle, TAU) / TAU * PATH_SAMPLES
	var i := mini(int(x), PATH_SAMPLES - 1)
	return lerpf(_arc[i], _arc[i + 1], x - i)


# Frozen for the sweep: the player can't move, and can't die either (DeathEffect.kill
# skips a player marked "dying"; guards and turrets ignore one). Same as StoryDirector's.
func _freeze_player(frozen: bool) -> void:
	if frozen:
		_player.velocity = Vector2.ZERO
		_player.set_meta("dying", true)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _player.has_meta("dying"):
			_player.remove_meta("dying")
		_player.process_mode = Node.PROCESS_MODE_INHERIT
