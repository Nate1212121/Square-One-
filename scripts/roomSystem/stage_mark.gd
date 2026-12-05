@tool
class_name StageMark
extends Node2D

const DAD_SIZE := Vector2(12, 12)

@export var width := 16.0:
	set(value):
		width = value
		queue_redraw()
@export var color := Color(0.92, 0.93, 0.91, 0.85):
	set(value):
		color = value
		queue_redraw()

var stepped := false
var _player: Node2D


func is_on() -> bool:
	return stepped


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or stepped:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
		if _player == null:
			return
	var spot := Rect2(global_position + Vector2(-width / 2.0, -20.0), Vector2(width, 22.0))
	var dad := Rect2(_player.global_position - DAD_SIZE / 2.0, DAD_SIZE)
	if spot.intersects(dad):
		stepped = true


func _draw() -> void:
	draw_rect(Rect2(-4, 0, 3, 1), color)
	draw_rect(Rect2(2, 0, 3, 1), color)
	draw_rect(Rect2(-1, 0, 3, 1), Color(color, color.a * 0.55))
	if Engine.is_editor_hint():
		draw_rect(Rect2(-width / 2.0, -20.0, width, 22.0), Color(1.0, 0.85, 0.3, 0.35), false, 1.0)
