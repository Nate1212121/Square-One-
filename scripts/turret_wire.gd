@tool
extends Node2D
## The thin black wire from a turret to the lever that switches it off.
## Lives inside turret.tscn (child of the turret). Drawn in the editor too, so you
## can see which lever runs which turret while building rooms.
##
## Route: up from the turret, across, and down into the lever, like conduit on the
## back wall. Drawn behind the level's tiles, so it disappears into walls and floors.
## Flashes green when the lever is flicked.

const COLOR := Color(0, 0, 0, 0.35)
const FLASH_COLOR := Color(0.3, 0.95, 0.4, 0.9)
const RISE := 10.0            # how far above the higher of the two ends the wire runs
const TURRET_END := Vector2(0, -5)   # where the wire leaves the turret (its side, mid-height)
const LEVER_END := Vector2(0, -2)    # where it enters the lever's base

var flash := 0.0   # 1 right after the lever is flicked, fades to 0


func _ready() -> void:
	top_level = true          # draw in world coordinates, ignoring the turret's rotation
	global_position = Vector2.ZERO
	z_index = -1              # behind the tiles
	if Engine.is_editor_hint():
		return
	var lever := _lever()
	if lever and lever.has_signal("flipped"):
		lever.connect("flipped", func(): flash = 1.0)


func _process(delta: float) -> void:
	global_position = Vector2.ZERO
	if flash > 0.0:
		flash = maxf(flash - delta * 2.0, 0.0)
	queue_redraw()   # cheap: a few dozen pixels; keeps up with things moved in the editor


func _lever() -> Node2D:
	var turret := get_parent()
	if turret == null:
		return null
	var path = turret.get("lever")   # works in the editor too (the setting is stored on the turret)
	if path == null or (path is NodePath and path.is_empty()):
		return null
	return turret.get_node_or_null(path) as Node2D


func _draw() -> void:
	var lever := _lever()
	var turret := get_parent() as Node2D
	if lever == null or turret == null:
		return
	var a := (turret.global_position + TURRET_END).round()
	var b := (lever.global_position + LEVER_END).round()
	var top := minf(a.y, b.y) - RISE
	var color := COLOR.lerp(FLASH_COLOR, flash)
	_line(a, Vector2(a.x, top), color)
	_line(Vector2(a.x, top), Vector2(b.x, top), color)
	_line(Vector2(b.x, top), b, color)


## A crisp 1-pixel horizontal or vertical line.
func _line(from: Vector2, to: Vector2, color: Color) -> void:
	var r := Rect2(from, Vector2.ZERO).expand(to)
	draw_rect(Rect2(r.position, r.size + Vector2.ONE), color)
