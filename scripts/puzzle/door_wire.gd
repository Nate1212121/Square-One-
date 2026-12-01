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


# Each wire runs in a straight line from the trigger to the middle of the door.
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
		_line(start, target, wire_color, dashed)


func _is_on(trigger) -> bool:
	if Engine.is_editor_hint():
		return false   # buttons and levers don't run in the editor
	return trigger.has_method("is_on") and trigger.is_on()


# A crisp 1-pixel line at any angle, one whole pixel per step (Bresenham).
# Dashed = 2 pixels on, 2 off.
func _line(from: Vector2, to: Vector2, color: Color, dashed: bool) -> void:
	var x := int(from.x)
	var y := int(from.y)
	var end_x := int(to.x)
	var end_y := int(to.y)
	var dx := absi(end_x - x)
	var dy := -absi(end_y - y)
	var step_x := 1 if x < end_x else -1
	var step_y := 1 if y < end_y else -1
	var error := dx + dy
	var i := 0
	while true:
		if not dashed or i % 4 < 2:
			draw_rect(Rect2(x, y, 1, 1), color)
		if x == end_x and y == end_y:
			return
		var e2 := error * 2
		if e2 >= dy:
			error += dy
			x += step_x
		if e2 <= dx:
			error += dx
			y += step_y
		i += 1
