class_name RoomIntroPan
extends Node

@export var duration := 8.0
@export_range(0.5, 1.0, 0.01) var widest_zoom := 0.7
@export var zoom_time := 2.0
@export_range(0.0, 4.0, 0.1) var squareness := 1.0
@export var settle_time := 0.3

const PATH_SAMPLES := 256

static var _seen := {}

var _room: Room
var _player: CharacterBody2D
var _cam: RoomCamera
var _look: Node2D
var _old_target: Node2D
var _base_zoom := Vector2.ONE
var _widest := 0.7
var _rect := Rect2()
var _arc := PackedFloat32Array()
var _start_along := 0.0
var _start_offset := Vector2.ZERO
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


func _can_start() -> bool:
	if not _room.get_world_rect().has_point(_player.global_position):
		return false
	if not _player.is_on_floor() or DeathEffect.is_dying(_player):
		return false
	if _player.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	if Engine.time_scale != 1.0:
		return false
	var director := get_tree().get_first_node_in_group("story_director")
	if director and (director.busy or director.climb_over):
		return false
	var cam := get_viewport().get_camera_2d() as RoomCamera
	if cam == null or not cam.has_room or cam.slide_t < 1.0:
		return false
	return cam.current_room.is_equal_approx(_room.get_world_rect())


func _start() -> void:
	_seen[_key()] = true
	_cam = get_viewport().get_camera_2d() as RoomCamera
	_rect = _room.get_world_rect()
	_base_zoom = _cam.zoom
	var view := _cam.get_viewport_rect().size
	var fits := maxf(view.x / _rect.size.x, view.y / _rect.size.y) / _base_zoom.x
	_widest = clampf(widest_zoom, minf(fits, 1.0), 1.0)

	var start := _cam.global_position
	var reach := _reach(_base_zoom).max(Vector2.ONE)
	_build_arc(reach)
	var n := (start - _rect.get_center()) / reach
	_start_along = _along_at(atan2(_unsoft(n.y), _unsoft(n.x)))
	_start_offset = start - (_rect.get_center() + _shape(_angle_at(_start_along)) * reach)

	_freeze_player(true)
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = true
	_look = Node2D.new()
	_room.add_child(_look)
	_look.global_position = start
	_old_target = _cam.target
	_cam.target = _look
	_time = 0.0
	_playing = true


func _pan_to(t: float) -> void:
	var rise := clampf(zoom_time / maxf(duration, 0.01), 0.01, 0.5)
	var pulled_back := smoothstep(0.0, rise, t) * smoothstep(0.0, rise, 1.0 - t)
	var zoom := _base_zoom * lerpf(1.0, _widest, pulled_back)
	var along := 0.5 - 0.5 * cos(PI * t)
	var point := _rect.get_center() + _shape(_angle_at(_start_along + along)) * _reach(zoom)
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


func _reach(zoom: Vector2) -> Vector2:
	var half_view := _cam.get_viewport_rect().size / zoom / 2.0
	return (_rect.size / 2.0 - half_view).max(Vector2.ZERO)


func _shape(angle: float) -> Vector2:
	return Vector2(_soft(cos(angle)), _soft(sin(angle)))


func _soft(v: float) -> float:
	if squareness <= 0.0:
		return v
	return tanh(squareness * v) / tanh(squareness)


func _unsoft(v: float) -> float:
	if squareness <= 0.0:
		return clampf(v, -1.0, 1.0)
	var x := clampf(v, -1.0, 1.0) * tanh(squareness)
	return 0.5 * log((1.0 + x) / (1.0 - x)) / squareness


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


func _angle_at(along: float) -> float:
	along = fposmod(along, 1.0)
	var i := clampi(_arc.bsearch(along), 1, PATH_SAMPLES)
	var w := inverse_lerp(_arc[i - 1], _arc[i], along)
	return TAU * (i - 1 + w) / PATH_SAMPLES


func _along_at(angle: float) -> float:
	var x := fposmod(angle, TAU) / TAU * PATH_SAMPLES
	var i := mini(int(x), PATH_SAMPLES - 1)
	return lerpf(_arc[i], _arc[i + 1], x - i)


func _freeze_player(frozen: bool) -> void:
	if frozen:
		_player.velocity = Vector2.ZERO
		_player.set_meta("dying", true)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _player.has_meta("dying"):
			_player.remove_meta("dying")
		_player.process_mode = Node.PROCESS_MODE_INHERIT
