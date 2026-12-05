@tool
class_name TurretWire
extends Node2D

const WireRouter := preload("res://scripts/puzzle/wire_router.gd")
const Conduit := preload("res://scripts/puzzle/conduit.gd")

const LIVE_COLOR := Color(0.72, 0.24, 0.22)
const DEAD_COLOR := Color(0.3, 0.33, 0.38)
const FLASH_COLOR := Color(0.3, 0.95, 0.4)
const RISE := 10.0
const TURRET_END := Vector2(0, -5)
const LEVER_END := Vector2(0, -2)

var flash := 0.0
var _submitted := false


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_as_relative = false
	z_index = Conduit.Z
	if Engine.is_editor_hint():
		return
	var lever := _lever() as Lever
	if lever:
		lever.flipped.connect(_on_lever_flipped)


var _drawn := Vector2(-1, -1)
var _drawn_paths: Array = []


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
	var path = turret.get("lever")
	if not (path is NodePath) or path.is_empty():
		return null
	return turret.get_node_or_null(path) as Node2D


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
		_submit()
	var paths := WireRouter.routed(self)
	if paths.is_empty():
		return
	var dead: bool = not Engine.is_editor_hint() and lever.has_method("is_on") and lever.is_on()
	var color := (DEAD_COLOR if dead else LIVE_COLOR).lerp(FLASH_COLOR, flash)
	Conduit.wire(self, paths[0], color, false, false, 0.0)
