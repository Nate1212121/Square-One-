class_name RoomCamera
extends Camera2D
# Shows one room at a time: follows the target without showing anything outside its
# room, and slides over when the target moves into another room.

const SLIDE_TIME := 0.35   # seconds to slide to the next room

var target: Node2D            # who to follow (cutscenes change it); empty = the sibling "Player"
var current_room := Rect2()   # the room we're showing, in world coordinates
var has_room := false         # false = jump straight to the target's room next frame
var slide_from := Vector2.ZERO
var slide_t := 1.0            # 0 -> 1 while sliding between rooms; 1 = just following


func _ready() -> void:
	if target == null:
		target = get_parent().get_node_or_null("Player") as Node2D
	make_current()   # take over from any other camera (like the player's own)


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
		var eased := 1.0 - pow(1.0 - slide_t, 3.0)   # cubic ease-out
		goal = slide_from.lerp(goal, eased)
	global_position = _pixel_snapped(goal)


func _jump_to(room: Rect2) -> void:
	has_room = true
	current_room = room
	global_position = _pixel_snapped(_framed(target.global_position, room))


# Snaps so the screen's top-left corner lands on a whole pixel. The screen is
# 225 tall (odd), so a camera centered on a whole pixel puts the edge half a
# pixel off, and rows of pixel art get doubled or dropped.
func _pixel_snapped(center: Vector2) -> Vector2:
	var half := get_viewport_rect().size / zoom / 2.0
	return (center - half).round() + half


func _start_slide(room: Rect2) -> void:
	current_room = room
	slide_from = global_position
	slide_t = 0.0


# The room containing this point. We stay in the current room while still inside it,
# so overlapping edges don't flicker. Outside every room, the world is a grid of screens.
func _room_at(point: Vector2) -> Rect2:
	if has_room and current_room.has_point(point):
		return current_room
	for node in get_tree().get_nodes_in_group("rooms"):
		var rect: Rect2 = node.get_world_rect()
		if rect.has_point(point):
			return rect
	var cell := (point / Room.SCREEN).floor()
	return Rect2(cell * Room.SCREEN, Room.SCREEN)


# Where the camera should be to follow `point` without showing anything outside `room`.
func _framed(point: Vector2, room: Rect2) -> Vector2:
	var half := get_viewport_rect().size / zoom / 2.0
	var result := point
	for axis in 2:
		var low := room.position[axis] + half[axis]
		var high := room.end[axis] - half[axis]
		if low > high:
			result[axis] = room.get_center()[axis]   # the room isn't bigger than the screen here
		else:
			result[axis] = clampf(point[axis], low, high)
	return result
