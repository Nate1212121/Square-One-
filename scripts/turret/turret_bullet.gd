class_name TurretBullet
extends Node2D
# A printer's shot, a crumpled paper ball: flies straight, tumbling, bursts on the level,
# kills the player on touch. Made by turret.gd; not placed by hand.

const GROUP := "printer_shots"      # every paper ball in flight (a thrown fist's shockwave bursts them)
const RADIUS := 2.5                 # the ball is 6 px across (assets/sprites/pieces/paper_ball.png)
const BALL := preload("res://assets/sprites/pieces/paper_ball.png")
const TUMBLE_TIME := 0.08           # seconds per frame of the tumble
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

var velocity := Vector2.ZERO
var player: CharacterBody2D
var ignore: Array[RID] = []   # the turret's own body
var life := 4.0               # seconds left before it disappears on its own
var _look: Sprite2D
var _tumble := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_add_look()


func _add_look() -> void:
	_look = Sprite2D.new()
	_look.texture = BALL
	_look.hframes = 2
	add_child(_look)


func _physics_process(delta: float) -> void:
	_tumble += delta
	if _tumble >= TUMBLE_TIME:
		_tumble = 0.0
		_look.frame = 1 - _look.frame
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
# don't count: the ball flies straight through them, the same way the printer sees.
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


# Knocked out of the air (by a thrown fist's shockwave): bursts right where it is.
func burst() -> void:
	_pop(global_position)


# It bursts open where it hit, then it's gone.
func _pop(at: Vector2) -> void:
	remove_from_group(GROUP)   # can't be burst twice
	set_physics_process(false)
	global_position = at
	Sfx.play(self, "paper_hit")
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2(2, 2), 0.08)
	tween.tween_property(self, "modulate:a", 0.0, 0.12)
	tween.chain().tween_callback(queue_free)
