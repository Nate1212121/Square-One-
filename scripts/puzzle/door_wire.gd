@tool
class_name DoorWire
extends Node2D
# Wires from a piston door to its buttons / levers. PistonDoor adds this by itself (to
# every door, even one that shows no wires: it also tells WireRouter where the door is, so
# other doors' wires go round it).
# A conduit on the back wall in the door's colour (scripts/puzzle/conduit.gd): dim while its
# trigger is off; bright while it's on, with light running along it into the door. Close-trigger
# wires are dashed. Wires run behind the walls and floors (2026-12-03, the user: "make the wires
# look better": they used to be drawn across them).
# Wires that share a line with others (this door's or any other wire in the room) are
# spread side by side by WireRouter, so you can tell them apart, and go round other doors.

const WireRouter := preload("res://scripts/puzzle/wire_router.gd")
const Conduit := preload("res://scripts/puzzle/conduit.gd")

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
var _drawn_lit := -1                 # which triggers were on when we last drew (bits)
var _drawn_paths: Array = []         # the routed paths we last drew (the router can move them)


func _ready() -> void:
	top_level = true   # draw in world coordinates
	z_as_relative = false
	z_index = Conduit.Z   # behind the room's terrain, over its back wall


func _exit_tree() -> void:
	WireRouter.remove(self)
	_submitted = false


func _process(delta: float) -> void:
	_time += delta
	global_position = Vector2.ZERO
	_submit()
	# Redraw only while a wire is lit (its running light moves) or when one turns on or off: an
	# unlit wire never changes, and every awake room's wires redrawing every frame was costly.
	var lit := 0
	for i in _triggers.size():
		if is_instance_valid(_triggers[i]) and _is_on(_triggers[i]):
			lit |= 1 << i
	var paths := WireRouter.routed(self)
	if Engine.is_editor_hint() or lit != 0 or lit != _drawn_lit or paths != _drawn_paths:
		_drawn_lit = lit
		_drawn_paths = paths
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
		Conduit.wire(self, paths[i], color, lit, _dashed[i], _time, _gap)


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
