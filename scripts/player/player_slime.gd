extends Node

const Slime := preload("res://scripts/slime/slime_trails.gd")

const TRAIL_DENSITY := 0.3
const POUND_SPLASH := 1.5
const HIT_SPEED := 100.0
const HIT_FULL_SPEED := 400.0
const HIT_SPLASH := 0.6
const WALL_KICK_SPLASH := 0.25
const TILE := 8.0

const SIDES: Array[Vector2] = [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]

@onready var player: PlayerMovement = get_parent()

var _touching := {}
var _last_velocity := Vector2.ZERO


func _ready() -> void:
	player.landed.connect(_on_landed)
	player.wall_jumped.connect(_on_wall_jumped)
	player.block_smashed.connect(_on_block_smashed)


func _physics_process(_delta: float) -> void:
	if DeathEffect.is_dying(player) or not player.is_visible_in_tree():
		_touching.clear()
		_last_velocity = Vector2.ZERO
		return
	var box := _body_box()
	for side in SIDES:
		var edge := _edge(box, side)
		var touching := Slime.smear(player, edge[0], edge[1], -side, TRAIL_DENSITY) > 0
		if touching and side != Vector2.DOWN and not _touching.get(side, false):
			_hit(box, side)
		_touching[side] = touching
	_last_velocity = player.velocity


func _on_landed(impact: float) -> void:
	if DeathEffect.is_dying(player):
		return
	var box := _body_box()
	var strength := POUND_SPLASH if player.is_ground_pounding else impact
	Slime.splash(player, Vector2(box.get_center().x, box.end.y), Vector2.UP, strength, box.size.x)


func _on_wall_jumped() -> void:
	var box := _body_box()
	var side := Vector2(-player.wall_normal_x, 0.0)
	var edge := _edge(box, side)
	Slime.splash(player, (edge[0] + edge[1]) / 2.0, -side, WALL_KICK_SPLASH, box.size.y)


func _on_block_smashed(at: Vector2) -> void:
	Slime.erase(player, Rect2(at - Vector2(TILE, TILE) / 2.0, Vector2(TILE, TILE)))


func _hit(box: Rect2, side: Vector2) -> void:
	var blocked := player.is_on_ceiling() if side == Vector2.UP else player.is_on_wall()
	var speed := _last_velocity.dot(side)
	if not blocked or speed < HIT_SPEED:
		return
	var t := clampf(inverse_lerp(HIT_SPEED, HIT_FULL_SPEED, speed), 0.0, 1.0)
	var edge := _edge(box, side)
	Slime.splash(player, (edge[0] + edge[1]) / 2.0, -side, lerpf(0.1, HIT_SPLASH, t), edge[0].distance_to(edge[1]))


func _body_box() -> Rect2:
	var shape := player.body_shape
	var rect := shape.shape.get_rect()
	return Rect2(shape.global_position + rect.position, rect.size)


func _edge(box: Rect2, side: Vector2) -> Array[Vector2]:
	match side:
		Vector2.DOWN:
			return [Vector2(box.position.x, box.end.y), box.end]
		Vector2.UP:
			return [box.position, Vector2(box.end.x, box.position.y)]
		Vector2.LEFT:
			return [box.position, Vector2(box.position.x, box.end.y)]
	return [Vector2(box.end.x, box.position.y), box.end]
