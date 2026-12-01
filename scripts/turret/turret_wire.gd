@tool
class_name TurretWire
extends Node2D
# Thin straight wire from a turret (its parent) to the turret's lever.
# Flashes green when the lever flips; also drawn in the editor.

const COLOR := Color(0, 0, 0, 0.35)
const FLASH_COLOR := Color(0.3, 0.95, 0.4, 0.9)
const TURRET_END := Vector2(0, -5)    # where the wire leaves the turret
const LEVER_END := Vector2(0, -2)     # where it enters the lever's base

var flash := 0.0   # 1 right after the lever flips, fades to 0


func _ready() -> void:
	top_level = true   # draw in world space, ignoring the turret's rotation
	global_position = Vector2.ZERO
	z_index = -1       # behind the tiles
	if Engine.is_editor_hint():
		return
	var lever := _lever() as Lever
	if lever:
		lever.flipped.connect(_on_lever_flipped)


func _on_lever_flipped() -> void:
	flash = 1.0


func _process(delta: float) -> void:
	global_position = Vector2.ZERO
	if flash > 0.0:
		flash = maxf(flash - delta * 2.0, 0.0)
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


func _draw() -> void:
	var lever := _lever()
	var turret := get_parent() as Node2D
	if lever == null or turret == null:
		return
	var a := (turret.global_position + TURRET_END).round()
	var b := (lever.global_position + LEVER_END).round()
	_line(a, b, COLOR.lerp(FLASH_COLOR, flash))


# A crisp 1-pixel line at any angle, one whole pixel per step (Bresenham).
func _line(from: Vector2, to: Vector2, color: Color) -> void:
	var x := int(from.x)
	var y := int(from.y)
	var end_x := int(to.x)
	var end_y := int(to.y)
	var dx := absi(end_x - x)
	var dy := -absi(end_y - y)
	var step_x := 1 if x < end_x else -1
	var step_y := 1 if y < end_y else -1
	var error := dx + dy
	while true:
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
