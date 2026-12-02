@tool
class_name DoorWire
extends Node2D
# Wires from a piston door to its buttons / levers. PistonDoor adds this by itself.
# A 2-pixel cable in the door's colour: dim while its trigger is off; bright while it's on,
# with light running along it into the door. Close-trigger wires are dashed. Wires are drawn
# over the walls and floors, so you can follow one all the way from its trigger to its door.

const BUTTON_END := Vector2(0, -2)   # where the wire leaves a button / lever (just above the floor)
const OFF_DARKEN := 0.5              # an off wire is the door's colour this much darker...
const SHADE_DARKEN := 0.35           # ...and each wire's second pixel row is this much darker again
const PULSE_SPACING := 10            # lit wires: a bright blip every this many pixels...
const PULSE_SPEED := 30.0            # ...running toward the door this fast (pixels per second)

var _time := 0.0


func _ready() -> void:
	top_level = true   # draw in world coordinates
	z_as_relative = false
	z_index = 0        # over the room's tiles, under the player and the things after the door in the room


func _process(delta: float) -> void:
	_time += delta
	global_position = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var door := get_parent() as PistonDoor
	if door == null:
		return
	# Middle of the door's gap, following the door's rotation / flip / scale. Wires stop at
	# the gap's edge (they don't cross the door's halves or the open doorway).
	var target := door.to_global(door.get_gap_size() / 2.0).round()
	var gap := Rect2(door.to_global(Vector2.ZERO), Vector2.ZERO).expand(door.to_global(door.get_gap_size()))
	_draw_wires(door, door.get_wired_triggers(false), target, gap, false)
	_draw_wires(door, door.get_wired_triggers(true), target, gap, true)


# Each wire runs up (or down) from the trigger to the door's height, then across into it.
func _draw_wires(door: PistonDoor, triggers: Array[Node], target: Vector2, gap: Rect2, dashed: bool) -> void:
	for node in triggers:
		if not is_instance_valid(node) or not node is Node2D:
			continue
		var trigger := node as Node2D
		var lit := _is_on(trigger)
		var color := door.color if lit else door.color.darkened(OFF_DARKEN)
		color.a = 1.0
		# Just "above" the trigger's floor, in the trigger's own rotated frame
		var start := trigger.to_global(BUTTON_END).round()
		var corner := Vector2(start.x, target.y)
		var first := absi(int(corner.y - start.y))
		if _cable(start, corner, color, dashed, lit, 0, gap):
			_cable(corner, target, color, dashed, lit, first, gap)


func _is_on(trigger) -> bool:
	if Engine.is_editor_hint():
		return false   # buttons and levers don't run in the editor
	return trigger.has_method("is_on") and trigger.is_on()


# A straight 2-pixel cable from `from` to `to` (one of x or y the same): a row in `color`
# and a darker row beside it. `along` is how far along the whole wire `from` is (for the
# running light, so it carries on round the corner). It stops where it reaches the door's
# gap: returns false if it did.
func _cable(from: Vector2, to: Vector2, color: Color, dashed: bool, lit: bool, along: int, gap: Rect2) -> bool:
	var length := int(from.distance_to(to))
	var step := Vector2.ZERO if length == 0 else (to - from) / length
	var side := Vector2(1, 0) if absf(step.y) > 0.5 else Vector2(0, 1)   # the shaded row
	var shade := color.darkened(SHADE_DARKEN)
	var bright := color.lightened(0.55)
	var run := int(_time * PULSE_SPEED)
	for i in length + 1:
		var at := from + step * i
		if gap.has_point(at + Vector2(0.5, 0.5)):
			return false   # reached the door
		if dashed and (i % 4) >= 2:
			continue   # dashed: 2 pixels on, 2 off
		var c := color
		if lit and posmod(along + i - run, PULSE_SPACING) < 2:
			c = bright
		draw_rect(Rect2(at, Vector2.ONE), c)
		draw_rect(Rect2(at + side, Vector2.ONE), shade)
	return true
