@tool
class_name DoorWire
extends Node2D

const WireRouter := preload("res://scripts/puzzle/wire_router.gd")
const Conduit := preload("res://scripts/puzzle/conduit.gd")

const BUTTON_END := Vector2(0, -2)
const OFF_DARKEN := 0.5

var _time := 0.0
var _triggers: Array[Node2D] = []
var _dashed: Array[bool] = []
var _gap := Rect2()
var _submitted := false
var _drawn_lit := -1
var _drawn_paths: Array = []


func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = Conduit.Z


func _exit_tree() -> void:
	WireRouter.remove(self)
	_submitted = false


func _process(delta: float) -> void:
	_time += delta
	global_position = Vector2.ZERO
	_submit()
	var lit := 0
	for i in _triggers.size():
		if is_instance_valid(_triggers[i]) and _is_on(_triggers[i]):
			lit |= 1 << i
	var paths := WireRouter.routed(self)
	if Engine.is_editor_hint() or lit != 0 or lit != _drawn_lit or paths != _drawn_paths:
		_drawn_lit = lit
		_drawn_paths = paths
		queue_redraw()


func _submit() -> void:
	_submitted = true
	_triggers.clear()
	_dashed.clear()
	var paths: Array[PackedVector2Array] = []
	var door := get_parent() as PistonDoor
	_gap = Rect2()
	if door != null:
		var target := door.to_global(door.get_gap_size() / 2.0).round()
		_gap = Rect2(door.to_global(Vector2.ZERO), Vector2.ZERO).expand(door.to_global(door.get_gap_size()))
		var shown := door.show_wires and not door.entrance
		for closing in ([false, true] if shown else []):
			for node in door.get_wired_triggers(closing):
				if not is_instance_valid(node) or not node is Node2D:
					continue
				var trigger := node as Node2D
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
		_submit()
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
		return false
	return trigger.has_method("is_on") and trigger.is_on()


static func _clip(path: PackedVector2Array, gap: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array([path[0]])
	if gap.has_point(path[0] + Vector2(0.5, 0.5)):
		return out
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
