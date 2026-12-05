@tool
class_name TurretWire
extends Node2D
# The power cable from a printer (its parent) up, across and down to its lever: a 2-pixel
# red cable while the printer is on, dark grey once the lever has cut it off (with a green
# flash as it flips). Also drawn in the editor. Where it shares a line with other wires in
# the room, WireRouter spreads them side by side so you can tell them apart.

const WireRouter := preload("res://scripts/puzzle/wire_router.gd")
const Conduit := preload("res://scripts/puzzle/conduit.gd")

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
	# A conduit behind the walls and floors (scripts/puzzle/conduit.gd), under the printer
	z_as_relative = false
	z_index = Conduit.Z
	if Engine.is_editor_hint():
		return
	var lever := _lever() as Lever
	if lever:
		lever.flipped.connect(_on_lever_flipped)


var _drawn := Vector2(-1, -1)   # (lever on, flash) when we last drew
var _drawn_paths: Array = []      # the routed paths we last drew (the router can move them)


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
	# Redraw when what it shows changes (the lever, its flash), and always in the editor (things move)
	var lever := _lever()
	var now := Vector2(1.0 if (lever and lever.has_method("is_on") and lever.is_on()) else 0.0, flash)
	var paths := WireRouter.routed(self)
	if Engine.is_editor_hint() or now != _drawn or paths != _drawn_paths:
		_drawn = now
		_drawn_paths = paths
		queue_redraw()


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
	Conduit.wire(self, paths[0], color, false, false, 0.0)
