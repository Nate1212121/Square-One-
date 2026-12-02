class_name FistShockwave
extends Sprite2D
# The shockwave a thrown fist pushes ahead of itself: a semi-circle hugging the front of
# the fist (assets/sprites/pieces/fist_shockwave.png). Only a fast throw makes one, and it
# lasts until the fist first hits something (or slows down): after that it's gone for good,
# even if the fist speeds up again. While it lasts, any printer paper ball it sweeps over
# bursts. Lives on hand.tscn.

const REACH := 7.5   # the semi-circle's outer edge, from the fist's middle (the arc in the sprite)

@export var min_speed := 240.0   # the fist has to fly at least this fast (throws go 80-480)
@export var fade_time := 0.1     # seconds to fade out once it's spent

var spent := false                 # bounced or slowed down: no more shockwave this throw
var last_position := Vector2.INF   # where the fist was last tick (INF = not placed yet)

@onready var hand: Hand = get_parent()


func _ready() -> void:
	modulate.a = 0.0
	hand.bounced.connect(_on_hand_bounced)


# Runs after the fist has moved this tick (parents go before their children).
func _physics_process(delta: float) -> void:
	var here := hand.global_position
	if last_position == Vector2.INF:
		last_position = here   # the fist was just thrown: its first tick starts here
	if not spent and not _fast_and_flying():
		spent = true
	if spent:
		modulate.a = move_toward(modulate.a, 0.0, delta / fade_time)
	else:
		modulate.a = 1.0
		global_rotation = hand.linear_velocity.angle()   # face where it's flying, not the fist's tumble
		_burst_shots(last_position, here, hand.linear_velocity.normalized())
	last_position = here


# The fist just touched something. It's sitting at the touching point with its speed from
# before the bounce, so the last bit of the path up to the wall still counts, then the wave ends.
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


# Bursts every paper ball the front half-circle touched on its way from `from` to `to`.
# Checked along the whole step, so a fast fist can't skip past a shot.
func _burst_shots(from: Vector2, to: Vector2, facing: Vector2) -> void:
	var reach := REACH + TurretBullet.RADIUS
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))   # a check every 2 pixels
	for shot: TurretBullet in get_tree().get_nodes_in_group(TurretBullet.GROUP):
		for i in steps + 1:
			var off := shot.global_position - from.lerp(to, float(i) / steps)
			# inside the circle, and on its front half (the ball's own size counts)
			if off.length() <= reach and off.dot(facing) >= -TurretBullet.RADIUS:
				shot.burst()
				break
