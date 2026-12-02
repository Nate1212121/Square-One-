@tool
class_name Room
extends Node2D
# Put this on the root of every room scene. The room starts at this node (its top-left
# corner) and is size_in_screens screens big; the editor draws its outline in orange.

signal reset   # the player died in this room: guards, turrets and levers go back to how they started

const SCREEN := Vector2(400, 224)   # 50 x 28 tiles (8 px)

@export var size_in_screens := Vector2i(1, 1):
	set(value):
		size_in_screens = value.max(Vector2i.ONE)
		queue_redraw()


func _ready() -> void:
	if Engine.is_editor_hint():
		set_notify_local_transform(true)   # so we can snap when moved inside a Tower
	else:
		add_to_group("rooms")


# Editor: moving a room inside a Tower snaps it to the Tower's grid.
func _notification(what: int) -> void:
	if what != NOTIFICATION_LOCAL_TRANSFORM_CHANGED or not Engine.is_editor_hint():
		return
	var tower := get_parent()
	if tower == null or not tower.has_method("snap_step"):   # not inside a Tower
		return
	var step: Vector2 = tower.snap_step()
	if step == Vector2.ZERO:
		return
	var on_grid := position.snapped(step)
	if on_grid != position:
		position = on_grid


# The room's area in world coordinates.
func get_world_rect() -> Rect2:
	return Rect2(global_position, SCREEN * Vector2(size_in_screens))


# Editor only: the outline, with dashed lines where each screen ends.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var size := SCREEN * Vector2(size_in_screens)
	var color := Color(1.0, 0.55, 0.1)
	for i in range(1, size_in_screens.x):
		draw_dashed_line(Vector2(SCREEN.x * i, 0), Vector2(SCREEN.x * i, size.y), Color(color, 0.5), 1.0, 6.0)
	for i in range(1, size_in_screens.y):
		draw_dashed_line(Vector2(0, SCREEN.y * i), Vector2(size.x, SCREEN.y * i), Color(color, 0.5), 1.0, 6.0)
	draw_rect(Rect2(Vector2.ZERO, size), color, false, 2.0)
