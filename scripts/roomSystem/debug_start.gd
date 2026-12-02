@tool
class_name DebugStart
extends Marker2D
## Testing helper: drop this anywhere under the Tower (in tower.tscn) and the
## game starts with the player here instead of in the start room. Untick Active
## to switch it off without deleting it. Drawn green when on, grey when off;
## it's invisible in the game.

@export var active := true:
	set(value):
		active = value
		queue_redraw()


func _ready() -> void:
	if not Engine.is_editor_hint():
		hide()


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var color := Color(0.2, 1.0, 0.3) if active else Color(0.6, 0.6, 0.6, 0.6)
	# A player-sized box with a flag on top
	draw_rect(Rect2(-6, -16, 12, 16), color, false, 1.0)
	draw_line(Vector2(0, -16), Vector2(0, -30), color, 1.0)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -30), Vector2(9, -27), Vector2(0, -24)]), color)
