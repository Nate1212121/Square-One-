class_name TurretBullet
extends Node2D
# A turret shot: flies straight (through one-way platforms), pops on the level,
# kills the player on touch.
# Made by turret.gd; not placed by hand.

const RADIUS := 2.0
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

var velocity := Vector2.ZERO
var player: CharacterBody2D
var ignore: Array[RID] = []   # the turret's own body
var life := 4.0               # seconds left before it disappears on its own


func _ready() -> void:
	_add_look()


func _add_look() -> void:
	var glow := Polygon2D.new()
	glow.color = Color(1.0, 0.55, 0.15)
	glow.polygon = PackedVector2Array([Vector2(-2, -1), Vector2(-1, -2), Vector2(1, -2), Vector2(2, -1),
		Vector2(2, 1), Vector2(1, 2), Vector2(-1, 2), Vector2(-2, 1)])
	add_child(glow)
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

	if player and not DeathEffect.is_dying(player) and _path_touches_player(from, to):
		DeathEffect.kill(player)
		queue_free()
		return

	var wall_hit := _level_in_the_way(from, to)
	if not wall_hit.is_empty():
		_pop(wall_hit.position)
		return
	global_position = to


# Raycast against the level (not the turret or the player). One-way platforms
# don't count: the shot flies straight through them.
func _level_in_the_way(from: Vector2, to: Vector2) -> Dictionary:
	var exclude: Array[RID] = ignore.duplicate()
	if player:
		exclude.append(player.get_rid())
	return LevelRay.cast(get_world_2d(), from, to, exclude)


# Checked along the whole step, so a fast shot can't skip past the player.
func _path_touches_player(from: Vector2, to: Vector2) -> bool:
	var size := Vector2(12, 12)
	var shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape and shape.shape is RectangleShape2D:
		size = shape.shape.size
	var box := Rect2(player.global_position - size / 2, size).grow(RADIUS)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))   # a check every 2 pixels
	for i in steps + 1:
		if box.has_point(from.lerp(to, float(i) / steps)):
			return true
	return false


# Little burst where it hit, then gone.
func _pop(at: Vector2) -> void:
	set_physics_process(false)
	global_position = at
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2(2, 2), 0.08)
	tween.tween_property(self, "modulate:a", 0.0, 0.12)
	tween.chain().tween_callback(queue_free)
