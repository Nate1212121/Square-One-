extends Camera2D
## Room camera: shows one room at a time.
##
## Rooms are scenes with scripts/room.gd on their root (see that file). A room can
## be one screen or several: inside a room the camera follows the target but never
## shows anything outside the room, and when the target moves into another room
## the camera slides over to it.
##
## Anywhere outside every room, the world is treated as a grid of one-screen rooms
## (cell_size, starting at grid_offset), like the old room camera.

@export var target: Node2D                   # who to follow; empty = a sibling node named "Player"
@export var cell_size := Vector2(400, 224)   # one screen: 25 x 14 tiles of 16 px (the screen is 400 x 225)
@export var grid_offset := Vector2.ZERO      # where the fallback grid starts
@export var slide_time := 0.35               # seconds to slide to the next room

var current_room := Rect2()   # the room we're in, in world coordinates
var has_room := false
var slide_from := Vector2.ZERO
var slide_t := 1.0            # 0 -> 1 while sliding between rooms; 1 = following


func _ready() -> void:
	if target == null:
		target = get_parent().get_node_or_null("Player") as Node2D
	# Take over from any other camera (the player's own Camera2D, for example).
	make_current()


func _physics_process(delta: float) -> void:
	if target == null:
		return

	var room := _room_at(target.global_position)
	if not has_room:
		has_room = true
		current_room = room
		global_position = _framed(target.global_position, room).round()   # first frame: no slide
		return
	if room != current_room:
		current_room = room
		slide_from = global_position
		slide_t = 0.0

	var goal := _framed(target.global_position, current_room)
	if slide_t < 1.0:
		slide_t = minf(slide_t + delta / slide_time, 1.0)
		var eased := 1.0 - pow(1.0 - slide_t, 3.0)   # cubic ease-out
		goal = slide_from.lerp(goal, eased)
	# Whole pixels only, so the pixel art doesn't shimmer while scrolling.
	global_position = goal.round()


## The room containing this point: stay in the current one while still inside it
## (so overlapping edges don't flicker), otherwise the first room that has it,
## otherwise a one-screen cell of the fallback grid.
func _room_at(point: Vector2) -> Rect2:
	if has_room and current_room.has_point(point):
		return current_room
	for node in get_tree().get_nodes_in_group("rooms"):
		var rect: Rect2 = node.get_world_rect()
		if rect.has_point(point):
			return rect
	var cell := ((point - grid_offset) / cell_size).floor()
	return Rect2(grid_offset + cell * cell_size, cell_size)


## Where the camera should be to follow `point` without showing outside `room`.
func _framed(point: Vector2, room: Rect2) -> Vector2:
	var half := get_viewport_rect().size / zoom / 2.0
	var result := point
	for axis in 2:
		var low := room.position[axis] + half[axis]
		var high := room.end[axis] - half[axis]
		if low > high:
			result[axis] = room.get_center()[axis]   # room is no bigger than the screen here
		else:
			result[axis] = clampf(point[axis], low, high)
	return result
