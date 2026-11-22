@tool
class_name DoorWire
extends Node2D
# Wires from a piston door to its buttons / levers. PistonDoor adds this by itself.
# Faint black, lit in the door's color while the trigger is on; dashed for close triggers.

const COLOR := Color(0, 0, 0, 0.35)
const BUTTON_END := Vector2(0, -2)   # where the wire leaves a button / lever (just above the floor)


func _ready() -> void:
	top_level = true   # draw in world coordinates
	z_index = -2       # behind the tiles (and behind the door's own halves)


func _process(_delta: float) -> void:
	global_position = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var door := get_parent() as PistonDoor
	if door == null:
		return
	# Middle of the door's gap, following the door's rotation / flip / scale
	var target := door.to_global(door.get_gap_size() / 2.0).round()
	var lit_color := door.color
	lit_color.a = 0.9
	_draw_wires(door, door.trigger_paths, target, lit_color, false)
	_draw_wires(door, door.close_trigger_paths, target, lit_color, true)


# Each wire runs up (or down) from the trigger to the door's height, then across into it.
func _draw_wires(door: PistonDoor, paths: Array[NodePath], target: Vector2, lit_color: Color, dashed: bool) -> void:
	for path in paths:
		var trigger := door.get_node_or_null(path) as Node2D
		if trigger == null:
			continue
		var wire_color := COLOR
		if _is_on(trigger):
			wire_color = lit_color
		# Just "above" the trigger's floor, in the trigger's own rotated frame
		var start := trigger.to_global(BUTTON_END).round()
		var corner := Vector2(start.x, target.y)
		_line(start, corner, wire_color, dashed)
		_line(corner, target, wire_color, dashed)


func _is_on(trigger) -> bool:
	if Engine.is_editor_hint():
		return false   # buttons and levers don't run in the editor
	return trigger.has_method("is_on") and trigger.is_on()


# A crisp 1-pixel horizontal or vertical line. Dashed = 2 pixels on, 2 off.
func _line(from: Vector2, to: Vector2, color: Color, dashed: bool) -> void:
	var length := int(from.distance_to(to))
	if length == 0:
		return
	if not dashed:
		_pixel_rect(from, to, color)
		return
	var step := (to - from) / length
	for i in range(0, length + 1, 4):
		_pixel_rect(from + step * i, from + step * mini(i + 1, length), color)


# Fills every pixel from `a` to `b` (both ends included).
func _pixel_rect(a: Vector2, b: Vector2, color: Color) -> void:
	var area := Rect2(a, Vector2.ZERO).expand(b)
	area.size += Vector2.ONE
	draw_rect(area, color)
