@tool
extends Node2D
## Wires from a piston door to the buttons / levers that work it. piston_door.gd adds
## this by itself (in the editor too), so there's nothing to set up.
##
## Each wire runs up (or down) from the button to the door's height, then across into
## the door, drawn behind the level's tiles. Faint black normally; it lights up in
## the door's color while its button is on. Wires from closing triggers are dashed.

const COLOR := Color(0, 0, 0, 0.35)
const BUTTON_END := Vector2(0, -2)   # where the wire leaves a button / lever (just above the floor)


func _ready() -> void:
	top_level = true          # draw in world coordinates
	z_index = -2              # behind the tiles (and behind the door's own halves)


func _process(_delta: float) -> void:
	global_position = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var door := get_parent() as Node2D
	if door == null:
		return
	var gap: Vector2 = door.call("_gap_size") if door.has_method("_gap_size") else Vector2(48, 16)
	# Middle of the door's gap, following the door's rotation / flip / scale
	var target := door.to_global(gap / 2.0).round()
	var lit_color: Color = door.get("color") if door.get("color") is Color else Color.WHITE
	lit_color.a = 0.9
	for list_name in ["trigger_paths", "close_trigger_paths"]:
		var paths = door.get(list_name)
		if not (paths is Array):
			continue
		for path in paths:
			var trigger := door.get_node_or_null(path) as Node2D
			if trigger == null:
				continue
			var on: bool = not Engine.is_editor_hint() and (trigger.get("active") == true or trigger.get("is_flipped") == true)
			var color := lit_color if on else COLOR
			var dashed: bool = list_name == "close_trigger_paths"
			# Just "above" the button's floor, in the button's own rotated frame
			var start := trigger.to_global(BUTTON_END).round()
			var corner := Vector2(start.x, target.y)
			_line(start, corner, color, dashed)
			_line(corner, target, color, dashed)


## A crisp 1-pixel horizontal or vertical line, optionally dashed (2 on, 2 off).
func _line(from: Vector2, to: Vector2, color: Color, dashed: bool) -> void:
	var length := int(from.distance_to(to))
	if length == 0:
		return
	if not dashed:
		draw_rect(Rect2(Rect2(from, Vector2.ZERO).expand(to).position, Rect2(from, Vector2.ZERO).expand(to).size + Vector2.ONE), color)
		return
	var step := (to - from) / length
	for i in range(0, length + 1, 4):
		var a := from + step * i
		var b := from + step * mini(i + 1, length)
		var r := Rect2(a, Vector2.ZERO).expand(b)
		draw_rect(Rect2(r.position, r.size + Vector2.ONE), color)
