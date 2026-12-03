@tool
class_name TurretWire
extends Node2D
# The power cable from a printer (its parent) up, across and down to its lever: a 2-pixel
# red cable while the printer is on, dark grey once the lever has cut it off (with a green
# flash as it flips). Also drawn in the editor. Where it shares a line with other wires in
# the room, WireRouter spreads them side by side so you can tell them apart.

const WireRouter := preload("res://scripts/puzzle/wire_router.gd")

const LIVE_COLOR := Color(0.72, 0.24, 0.22)   # the printer has power (the lever's red light)
const DEAD_COLOR := Color(0.3, 0.33, 0.38)    # the lever cut the power
const FLASH_COLOR := Color(0.3, 0.95, 0.4)
const SHADE_DARKEN := 0.35                    # the cable's second pixel row is this much darker
const RISE := 10.0                    # how far above the higher end the wire runs
const TURRET_END := Vector2(0, -5)    # where the wire leaves the turret
const LEVER_END := Vector2(0, -2)     # where it enters the lever's base

var flash := 0.0   # 1 right after the lever flips, fades to 0
var _submitted := false


func _ready() -> void:
	top_level = true   # draw in world space, ignoring the turret's rotation
	global_position = Vector2.ZERO
	# Over the walls and floors (so you can follow it through them to its lever), under the
	# printer itself and everything that comes after it in the room
	z_as_relative = false
	z_index = 0
	if Engine.is_editor_hint():
		return
	var lever := _lever() as Lever
	if lever:
		lever.flipped.connect(_on_lever_flipped)


func _on_lever_flipped() -> void:
	flash = 1.0


func _exit_tree() -> void:
	WireRouter.remove(self)
	_submitted = false


func _process(delta: float) -> void:
	global_position = Vector2.ZERO
	if flash > 0.0:
		flash = maxf(flash - delta * 2.0, 0.0)
	_submit()
	queue_redraw()   # cheap, and keeps up with things moved in the editor


func _lever() -> Node2D:
	var turret := get_parent()
	if turret == null:
		return null
	# get() works in the editor too, where turret.gd isn't running.
	var path = turret.get("lever")
	if not (path is NodePath) or path.is_empty():
		return null
	return turret.get_node_or_null(path) as Node2D


# Hands the router the way the wire would run on its own: up from the printer, across
# above both ends, and down into the lever.
func _submit() -> void:
	_submitted = true
	var paths: Array[PackedVector2Array] = []
	var lever := _lever()
	var turret := get_parent() as Node2D
	if lever != null and turret != null:
		var a := (turret.global_position + TURRET_END).round()
		var b := (lever.global_position + LEVER_END).round()
		var top := minf(a.y, b.y) - RISE
		paths.append(PackedVector2Array([a, Vector2(a.x, top), Vector2(b.x, top), b]))
	WireRouter.submit(self, paths)


func _draw() -> void:
	var lever := _lever()
	if lever == null:
		return
	if not _submitted:
		_submit()   # drawn before our first _process
	var paths := WireRouter.routed(self)
	if paths.is_empty():
		return
	var dead: bool = not Engine.is_editor_hint() and lever.has_method("is_on") and lever.is_on()
	var color := (DEAD_COLOR if dead else LIVE_COLOR).lerp(FLASH_COLOR, flash)
	var points: PackedVector2Array = paths[0]
	for k in points.size() - 1:
		_line(points[k], points[k + 1], color)


# A crisp 2-pixel horizontal or vertical cable: one row in `color`, the row beside it darker.
func _line(from: Vector2, to: Vector2, color: Color) -> void:
	var rect := Rect2(from, Vector2.ZERO).expand(to)
	rect.size += Vector2.ONE
	var side := Vector2(1, 0) if rect.size.y > rect.size.x else Vector2(0, 1)
	draw_rect(Rect2(rect.position + side, rect.size), color.darkened(SHADE_DARKEN))
	draw_rect(rect, color)
