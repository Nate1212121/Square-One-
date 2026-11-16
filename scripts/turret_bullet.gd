extends Node2D
## A turret shot: flies straight, pops on the level, kills the player on touch.
## Made by turret.gd; not meant to be placed by hand.

const DeathEffect := preload("res://scripts/death_effect.gd")

var velocity := Vector2.ZERO
var radius := 2.0
var player: CharacterBody2D
var ignore: Array[RID] = []   # the turret's own body
var life := 4.0               # seconds before it disappears on its own


func _ready() -> void:
	var look := Polygon2D.new()
	look.color = Color(1.0, 0.55, 0.15)
	look.polygon = PackedVector2Array([Vector2(-2, -1), Vector2(-1, -2), Vector2(1, -2), Vector2(2, -1),
		Vector2(2, 1), Vector2(1, 2), Vector2(-1, 2), Vector2(-2, 1)])
	add_child(look)
	var core := Polygon2D.new()
	core.color = Color(1.0, 0.92, 0.6)
	core.polygon = PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	add_child(core)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var from := global_position
	var to := from + velocity * delta

	# Player in the way? (checked along the whole step so fast shots can't skip them)
	if player and not DeathEffect.is_dying(player) and _path_touches_player(from, to):
		DeathEffect.kill(player)
		queue_free()
		return

	# Level in the way? Pop.
	var query := PhysicsRayQueryParameters2D.create(from, to, 1, ignore)
	if player:
		query.exclude = ignore + [player.get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_pop(hit.position)
		return
	global_position = to


func _path_touches_player(from: Vector2, to: Vector2) -> bool:
	var size := Vector2(12, 12)
	var shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape and shape.shape is RectangleShape2D:
		size = shape.shape.size
	var box := Rect2(player.global_position - size / 2, size).grow(radius)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))
	for i in steps + 1:
		if box.has_point(from.lerp(to, float(i) / steps)):
			return true
	return false


## Little burst where it hit, then gone.
func _pop(at: Vector2) -> void:
	set_physics_process(false)
	global_position = at
	var t := create_tween().set_parallel()
	t.tween_property(self, "scale", Vector2(2, 2), 0.08)
	t.tween_property(self, "modulate:a", 0.0, 0.12)
	t.chain().tween_callback(queue_free)
