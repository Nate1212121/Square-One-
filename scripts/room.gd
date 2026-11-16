@tool
class_name Room
extends Node2D
## Put this on the root of every room scene.
##
## A room is size_in_screens screens big, starting at this node's position (its
## top-left corner) and growing right and DOWN. One screen = 400 x 224 px
## (25 x 14 tiles). Inside a room the camera follows the player but never shows
## anything outside the room; moving into another room slides the camera over.
##
## In the editor the room's outline is drawn in orange (dashed lines = where each
## screen ends), so you can see how big it is while placing tiles.

## Sent when the player dies in this room: guards, turrets and levers connect to it
## and put themselves back how they started. (Sent by scripts/death_effect.gd.)
signal reset

const SCREEN := Vector2(400, 224)

@export var size_in_screens := Vector2i(1, 1):
	set(value):
		size_in_screens = value.max(Vector2i.ONE)
		queue_redraw()


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("rooms")


## The room's area in world coordinates.
func get_world_rect() -> Rect2:
	return Rect2(global_position, SCREEN * Vector2(size_in_screens))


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
