class_name Shockwave
extends Area2D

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
	position.x += step * direction
	amtTraveled += step
	modulate.a = 1.0 - amtTraveled / max_distance
	if amtTraveled >= max_distance:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if body is Guard:
		body.hit_with_shockwave(direction);
