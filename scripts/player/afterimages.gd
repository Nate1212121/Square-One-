class_name PlayerAfterimages
extends Node
# Leaves fading copies of Dad behind when he sprints or ground pounds.
# PlayerMovement calls update() every physics tick, right after it moves.

const SILHOUETTE := Color("8dcf7f")   # Dad's jelly green (art/characters/dad.aseprite)

@export var interval := 0.04     # seconds between afterimages
@export var lifetime := 0.25     # seconds for one to fade out
@export var max_alpha := 0.5     # opacity of the strongest afterimage

var timer := 0.0

@onready var player: PlayerMovement = get_parent()
@onready var parts: Array[Polygon2D] = [
	player.get_node("MainBody"), player.get_node("LeftFist"), player.get_node("RightFist")]


func update(delta: float) -> void:
	# A ground pound always leaves full-strength afterimages
	var strength := 1.0 if player.is_ground_pounding else player.sprint_amount()
	if strength <= 0.0:
		timer = 0.0   # so one appears right away next time
		return
	timer -= delta
	if timer <= 0.0:
		timer = interval
		for part in parts:
			_spawn_ghost_of(part, strength)


func _spawn_ghost_of(part: Polygon2D, strength: float) -> void:
	# The ghost goes in the level, not on Dad, so it stays behind when he moves.
	# It copies the polygon, so a fist hidden by the hands (empty polygon) leaves no ghost.
	var ghost := Polygon2D.new()
	ghost.polygon = part.polygon
	ghost.color = SILHOUETTE   # (the parts are untinted art now: a plain green shape)
	ghost.modulate.a = max_alpha * strength

	var level := player.get_parent()
	level.add_child(ghost)
	level.move_child(ghost, player.get_index())   # just behind Dad
	ghost.global_transform = part.global_transform

	var fade := ghost.create_tween()
	fade.tween_property(ghost, "modulate:a", 0.0, lifetime)
	fade.tween_callback(ghost.queue_free)
