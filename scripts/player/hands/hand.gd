class_name Hand
extends RigidBody2D
# One thrown kid. It flies like a normal physics object, splats when it lands,
# rolls to a stop, and flies straight back to Dad when called home.

signal came_home(hand: Hand)

enum State { FLYING, ROLLING, RETURNING }

const RADIUS := 2.5   # same as the circle in hand.tscn

@export var landing_keep_speed := 0.5   # sideways speed kept on landing (lower = bigger splat)
@export var roll_friction := 400.0      # how fast it slows down while rolling
@export var settle_speed := 6.0         # slower than this on the floor = stop completely
@export var return_start_speed := 150.0
@export var return_accel := 1500.0

var state := State.FLYING
var home: Node2D          # the fist this kid flies back to
var return_speed := 0.0


func _ready() -> void:
	add_to_group("thrown_hands")


func _physics_process(delta: float) -> void:
	match state:
		State.FLYING, State.ROLLING:
			check_floor(delta)
		State.RETURNING:
			fly_home(delta)


func check_floor(delta: float) -> void:
	if not touching_floor():
		state = State.FLYING
		return

	if state == State.FLYING:
		linear_velocity.x *= landing_keep_speed   # just landed: splat
	state = State.ROLLING

	linear_velocity.x = move_toward(linear_velocity.x, 0.0, roll_friction * delta)
	if linear_velocity.length() < settle_speed:
		linear_velocity = Vector2.ZERO
		angular_velocity = 0.0


func touching_floor() -> bool:
	var physics := PhysicsServer2D.body_get_direct_state(get_rid())
	for i in physics.get_contact_count():
		if physics.get_contact_local_normal(i).y < -0.7:   # something pushing up on us = floor
			return true
	return false


func go_home() -> void:
	if state == State.RETURNING:
		return
	state = State.RETURNING
	return_speed = return_start_speed
	# Physics off and no collisions: it flies straight through walls
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0


func fly_home(delta: float) -> void:
	return_speed += return_accel * delta
	global_position = global_position.move_toward(home.global_position, return_speed * delta)
	rotation = lerp_angle(rotation, 0.0, 1.0 - exp(-12.0 * delta))
	if global_position.distance_to(home.global_position) < 2.0:
		came_home.emit(self)


func is_going_home() -> bool:
	return state == State.RETURNING


# Where a thrown kid will be after `time` seconds. It steps one physics tick at a
# time like the engine does, so the aim dots line up exactly with the real flight.
static func predicted_position(start: Vector2, velocity: Vector2, time: float) -> Vector2:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ticks := roundf(time / tick)
	var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
		* ProjectSettings.get_setting("physics/2d/default_gravity_vector")
	return start + velocity * (ticks * tick) + gravity * (tick * tick * ticks * (ticks + 1.0) / 2.0)
