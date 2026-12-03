@tool
class_name DoorWire
extends Node2D
# Wires from a piston door to its buttons / levers. PistonDoor adds this by itself (to
# every door, even one that shows no wires: it also tells WireRouter where the door is, so
# other doors' wires go round it).
# A 2-pixel cable in the door's colour: dim while its trigger is off; bright while it's on,
# with light running along it into the door. Close-trigger wires are dashed. Wires are drawn
# over the walls and floors, so you can follow one all the way from its trigger to its door.
# Wires that share a line with others (this door's or any other wire in the room) are
# spread side by side by WireRouter, so you can tell them apart, and go round other doors.

const WireRouter := preload("res://scripts/puzzle/wire_router.gd")

const BUTTON_END := Vector2(0, -2)   # where the wire leaves a button / lever (just above the floor)
const OFF_DARKEN := 0.5              # an off wire is the door's colour this much darker...
const SHADE_DARKEN := 0.35           # ...and each wire's second pixel row is this much darker again
const PULSE_SPACING := 10            # lit wires: a bright blip every this many pixels...
const PULSE_SPEED := 30.0            # ...running toward the door this fast (pixels per second)

var _time := 0.0
var _triggers: Array[Node2D] = []    # the trigger at the far end of each wire handed to the router
var _dashed: Array[bool] = []        # ...and whether that wire is a close-trigger one
var _gap := Rect2()                  # the door's gap, in world coordinates
var _submitted := false


func _ready() -> void:
	top_level = true   # draw in world coordinates
	z_as_relative = false
	z_index = 0        # over the room's tiles, under the player and the things after the door in the room


func _exit_tree() -> void:
	WireRouter.remove(self)
	_submitted = false


func _process(delta: float) -> void:
	_time += delta
	global_position = Vector2.ZERO
	_submit()
	queue_redraw()


# Works out where each wire would run on its own and hands them to the router: up (or
# down) from the trigger to the door's height, then across into the door, stopping at the
# edge of the door's gap (wires don't cross the door's halves or the open doorway).
func _submit() -> void:
	_submitted = true
	_triggers.clear()
	_dashed.clear()
	var paths: Array[PackedVector2Array] = []
	var door := get_parent() as PistonDoor
	_gap = Rect2()
	if door != null:
		# Middle of the door's gap, following the door's rotation / flip / scale
		var target := door.to_global(door.get_gap_size() / 2.0).round()
		_gap = Rect2(door.to_global(Vector2.ZERO), Vector2.ZERO).expand(door.to_global(door.get_gap_size()))
		var shown := door.show_wires and not door.entrance
		for closing in ([false, true] if shown else []):
			for node in door.get_wired_triggers(closing):
				if not is_instance_valid(node) or not node is Node2D:
					continue
				var trigger := node as Node2D
				# Just "above" the trigger's floor, in the trigger's own rotated frame
				var start := trigger.to_global(BUTTON_END).round()
				paths.append(_clip(PackedVector2Array([start, Vector2(start.x, target.y), target]), _gap))
				_triggers.append(trigger)
				_dashed.append(closing)
	WireRouter.submit(self, paths, _gap)


func _draw() -> void:
	var door := get_parent() as PistonDoor
	if door == null:
		return
	if not _submitted:
		_submit()   # drawn before our first _process
	var paths := WireRouter.routed(self)
	for i in mini(paths.size(), _triggers.size()):
		var trigger := _triggers[i]
		if not is_instance_valid(trigger):
			continue
		var lit := _is_on(trigger)
		var color := door.color if lit else door.color.darkened(OFF_DARKEN)
		color.a = 1.0
		var points: PackedVector2Array = paths[i]
		var along := 0
		for k in points.size() - 1:
			if not _cable(points[k], points[k + 1], color, _dashed[i], lit, along, _gap):
				break
			along += int(points[k].distance_to(points[k + 1]))


func _is_on(trigger) -> bool:
	if Engine.is_editor_hint():
		return false   # buttons and levers don't run in the editor
	return trigger.has_method("is_on") and trigger.is_on()


# `path` up to the last pixel before it would first enter the door's gap.
static func _clip(path: PackedVector2Array, gap: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array([path[0]])
	if gap.has_point(path[0] + Vector2(0.5, 0.5)):
		return out   # the trigger is in the doorway: no wire
	for k in path.size() - 1:
		var from := path[k]
		var to := path[k + 1]
		if not Rect2(from, Vector2.ONE).expand(to + Vector2.ONE).intersects(gap):
			out.append(to)
			continue
		var length := int(from.distance_to(to))
		var step := Vector2.ZERO if length == 0 else (to - from) / length
		for i in range(1, length + 1):
			if gap.has_point(from + step * i + Vector2(0.5, 0.5)):
				if i > 1:
					out.append(from + step * (i - 1))
				return out
		out.append(to)
	return out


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
		if dashed and (along + i) % 4 >= 2:
			continue   # dashed: 2 pixels on, 2 off
		var c := color
		if lit and posmod(along + i - run, PULSE_SPACING) < 2:
			c = bright
		draw_rect(Rect2(at, Vector2.ONE), c)
		draw_rect(Rect2(at + side, Vector2.ONE), shade)
	return true
