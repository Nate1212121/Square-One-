class_name FistShockwave
extends Sprite2D

const REACH := 7.5

@export var min_speed := 240.0
@export var fade_time := 0.1

var spent := false
var last_position := Vector2.INF

@onready var hand: Hand = get_parent()


func _ready() -> void:
	modulate.a = 0.0
	hand.bounced.connect(_on_hand_bounced)


func _physics_process(delta: float) -> void:
	var here := hand.global_position
	if last_position == Vector2.INF:
		last_position = here
	if not spent and not _fast_and_flying():
		spent = true
	if spent:
		modulate.a = move_toward(modulate.a, 0.0, delta / fade_time)
	else:
		modulate.a = 1.0
		global_rotation = hand.linear_velocity.angle()
		_burst_shots(last_position, here, hand.linear_velocity.normalized())
	last_position = here


func _on_hand_bounced() -> void:
	if spent:
		return
	spent = true
	var here := hand.global_position
	var from := here if last_position == Vector2.INF else last_position
	if _fast_and_flying():
		_burst_shots(from, here, hand.linear_velocity.normalized())


func _fast_and_flying() -> bool:
	return hand.state == Hand.State.FLYING and hand.linear_velocity.length() >= min_speed


func _burst_shots(from: Vector2, to: Vector2, facing: Vector2) -> void:
	var reach := REACH + TurretBullet.RADIUS
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))
	for shot: TurretBullet in get_tree().get_nodes_in_group(TurretBullet.GROUP):
		for i in steps + 1:
			var off := shot.global_position - from.lerp(to, float(i) / steps)
			if off.length() <= reach and off.dot(facing) >= -TurretBullet.RADIUS:
				shot.burst()
				break
