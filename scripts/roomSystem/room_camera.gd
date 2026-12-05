class_name RoomCamera
extends Camera2D

const SLIDE_TIME := 0.35

var target: Node2D
var current_room := Rect2()
var has_room := false
var slide_from := Vector2.ZERO
var slide_t := 1.0


func _ready() -> void:
	if target == null:
		target = get_parent().get_node_or_null("Player") as Node2D
	make_current()


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var room := _room_at(target.global_position)
	if not has_room:
		_jump_to(room)
		return
	if room != current_room:
		_start_slide(room)

	var goal := _framed(target.global_position, current_room)
	if slide_t < 1.0:
		slide_t = minf(slide_t + delta / SLIDE_TIME, 1.0)
		var eased := 1.0 - pow(1.0 - slide_t, 3.0)
		goal = slide_from.lerp(goal, eased)
	global_position = _pixel_snapped(goal)


func _jump_to(room: Rect2) -> void:
	has_room = true
	current_room = room
	global_position = _pixel_snapped(_framed(target.global_position, room))


func _pixel_snapped(center: Vector2) -> Vector2:
	var half := get_viewport_rect().size / zoom / 2.0
	return (center - half).round() + half


func _start_slide(room: Rect2) -> void:
	current_room = room
	slide_from = global_position
	slide_t = 0.0


func _room_at(point: Vector2) -> Rect2:
	if has_room and current_room.has_point(point):
		return current_room
	for node in get_tree().get_nodes_in_group("rooms"):
		var rect: Rect2 = node.get_world_rect()
		if rect.has_point(point):
			return rect
	var cell := (point / Room.SCREEN).floor()
	return Rect2(cell * Room.SCREEN, Room.SCREEN)


func _framed(point: Vector2, room: Rect2) -> Vector2:
	var half := get_viewport_rect().size / zoom / 2.0
	var result := point
	for axis in 2:
		var low := room.position[axis] + half[axis]
		var high := room.end[axis] - half[axis]
		if low > high:
			result[axis] = room.get_center()[axis]
		else:
			result[axis] = clampf(point[axis], low, high)
	return result
