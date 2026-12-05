class_name PlayerAfterimages
extends Node

const SILHOUETTE := Color("8dcf7f")

@export var interval := 0.04
@export var lifetime := 0.25
@export var max_alpha := 0.5

var timer := 0.0

@onready var player: PlayerMovement = get_parent()
@onready var parts: Array[Polygon2D] = [
	player.get_node("MainBody"), player.get_node("LeftFist"), player.get_node("RightFist")]


func update(delta: float) -> void:
	var strength := 1.0 if player.is_ground_pounding else player.sprint_amount()
	if strength <= 0.0:
		timer = 0.0
		return
	timer -= delta
	if timer <= 0.0:
		timer = interval
		for part in parts:
			_spawn_ghost_of(part, strength)


func _spawn_ghost_of(part: Polygon2D, strength: float) -> void:
	var ghost := Polygon2D.new()
	ghost.polygon = part.polygon
	ghost.color = SILHOUETTE
	ghost.modulate.a = max_alpha * strength

	var level := player.get_parent()
	level.add_child(ghost)
	level.move_child(ghost, player.get_index())
	ghost.global_transform = part.global_transform

	var fade := ghost.create_tween()
	fade.tween_property(ghost, "modulate:a", 0.0, lifetime)
	fade.tween_callback(ghost.queue_free)
