class_name Shockwave
extends Area2D

const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

@export var speed := 220.0
@export var max_distance := 64.0

# 1 = right, -1 = left (set by whoever spawns it)
var direction := 1.0 
var amtTraveled := 0.0

func _ready() -> void:
	body_entered.connect(_on_body_entered);
	scale.x = direction
	
func _physics_process(delta: float) -> void:
	var step := speed * delta
	if _blocked(step):
		queue_free()   # it runs along the floor: a wall stops it, and so does the floor's edge
		return
	position.x += step * direction
	amtTraveled += step
	modulate.a = 1.0 - amtTraveled / max_distance
	if amtTraveled >= max_distance:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if body is Guard:
		# deferred: the guard breaks into physics pieces, which can't be added mid-query
		body.call_deferred("hit_with_shockwave", direction)


# A wall in the way of this step, or no floor under where it would be.
func _blocked(step: float) -> bool:
	var space := get_world_2d().direct_space_state
	var front := global_position + Vector2(step * direction, 0)
	if not LevelRay.cast(get_world_2d(), global_position + Vector2(0, -4), front + Vector2(0, -4)).is_empty():
		return true
	var floor_probe := PhysicsPointQueryParameters2D.new()
	floor_probe.position = front + Vector2(0, 2)
	floor_probe.collision_mask = 1
	return space.intersect_point(floor_probe, 1).is_empty()
