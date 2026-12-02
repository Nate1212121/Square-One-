class_name Hand
extends CharacterBody2D
# One thrown kid. It flies in an arc, bounces off walls, splats when it lands,
# rolls to a stop, and flies straight back to Dad when called home.
#
# It moves itself every tick with move_and_collide, which sweeps the kid's circle along
# its whole path. So even a fast throw straight into the floor can't skip through a
# wall or get pushed out the far side like the old physics-engine kid could.

signal came_home(hand: Hand)

enum State { FLYING, ROLLING, RETURNING, POPPED }

const RADIUS := 2.5      # same as the circle in hand.tscn
const MAX_HITS := 4      # bounces handled in one tick (e.g. into a corner)
const MAX_SPEED := 1200.0
const POP_DOTS := 6          # popped on spikes: a mini version of Dad's death burst
const POP_RADIUS := 10.0
const POP_BURST_TIME := 0.35
const POP_SOUND := preload("res://assets/sound effects/crash.wav")

@export var bounciness := 0.4           # speed kept bouncing off a plain wall or floor
@export var stick_speed := 40.0         # bouncing off the floor slower than this = stay down
@export var landing_keep_speed := 0.5   # sideways speed kept on landing (lower = bigger splat)
@export var roll_friction := 400.0      # how fast it slows down while rolling
@export var settle_speed := 6.0         # slower than this on the floor = stop completely
@export var spin_damp := 3.0            # how fast the tumble slows down in the air
@export var stuck_time_limit := 0.25    # stuck inside something (e.g. a closing door) this long = come home
@export var return_start_speed := 150.0
@export var return_accel := 1500.0
@export var return_time_limit := 2.0    # a recall never takes longer than this: it just reappears on Dad
@export var pop_time := 4.0             # popped on spikes: this long before it pops back onto Dad

# Kept under the RigidBody names so guards, levers and buttons can read and set them.
var linear_velocity := Vector2.ZERO
var angular_velocity := 0.0

var state := State.FLYING
var home: Node2D          # the fist this kid flies back to
var return_speed := 0.0
var return_time := 0.0
var stuck_time := 0.0
var pop_time_left := 0.0

var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
	* ProjectSettings.get_setting("physics/2d/default_gravity_vector")


func _ready() -> void:
	add_to_group("thrown_hands")


func _physics_process(delta: float) -> void:
	match state:
		State.FLYING, State.ROLLING:
			fly(delta)
			check_stuck(delta)
		State.RETURNING:
			fly_home(delta)
		State.POPPED:
			pop_time_left -= delta
			if pop_time_left <= 0.0:
				came_home.emit(self)   # HandThrower pops the fist back into place


func fly(delta: float) -> void:
	linear_velocity += gravity * delta
	linear_velocity = linear_velocity.limit_length(MAX_SPEED)

	var on_floor := false
	var time_left := 1.0   # share of this tick still to travel
	for i in MAX_HITS:
		var hit := move_and_collide(linear_velocity * delta * time_left)
		if hit == null:
			break
		var motion_length := (linear_velocity * delta * time_left).length()
		time_left *= hit.get_remainder().length() / maxf(motion_length, 0.0001)
		if bounce_off(hit):
			on_floor = true
		if time_left <= 0.001:
			break

	if on_floor:
		roll(delta)
	else:
		state = State.FLYING
		angular_velocity *= maxf(0.0, 1.0 - spin_damp * delta)
	rotation += angular_velocity * delta


# Bounce off whatever we hit. Returns true if it was the floor.
func bounce_off(hit: KinematicCollision2D) -> bool:
	var normal := hit.get_normal()
	var into := linear_velocity.dot(normal)
	if into >= 0.0:
		return normal.y < -0.7   # already moving away from it

	var bounce := clampf(bounciness + surface_bounce(hit.get_collider()), 0.0, 1.0)
	linear_velocity -= normal * into * (1.0 + bounce)

	if normal.y < -0.7:   # the floor
		if state == State.FLYING:
			linear_velocity.x *= landing_keep_speed   # just landed: splat
		var up_speed := linear_velocity.dot(normal)
		if up_speed < stick_speed:
			linear_velocity -= normal * up_speed   # too soft to bounce: stay on the floor
		return true

	if absf(normal.x) > 0.7:
		angular_velocity *= -0.6   # hit a wall: tumble the other way
	return false


# Bouncy things (like slime blocks) add their own bounce, same as the physics engine did.
func surface_bounce(collider: Object) -> float:
	if collider is PhysicsBody2D and collider.get("physics_material_override") is PhysicsMaterial:
		return collider.physics_material_override.bounce
	return 0.0


func roll(delta: float) -> void:
	state = State.ROLLING
	linear_velocity.x = move_toward(linear_velocity.x, 0.0, roll_friction * delta)
	if linear_velocity.length() < settle_speed:
		linear_velocity = Vector2.ZERO
	angular_velocity = linear_velocity.x / RADIUS   # roll along the floor


# If something moves into the kid (a closing door) and it can't get out, send it home
# instead of letting it sit inside the wall.
func check_stuck(delta: float) -> void:
	var circle := CircleShape2D.new()
	circle.radius = RADIUS - 0.5
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		stuck_time = 0.0
		return
	stuck_time += delta
	if stuck_time >= stuck_time_limit:
		go_home()


# Puzzle buttons call this so a kid landing on them stays put.
func stick() -> void:
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0


func go_home() -> void:
	if state == State.RETURNING or state == State.POPPED:
		return
	state = State.RETURNING
	return_speed = return_start_speed
	return_time = 0.0
	# No collisions: it flies straight through walls
	collision_layer = 0
	collision_mask = 0


func fly_home(delta: float) -> void:
	return_time += delta
	if return_time >= return_time_limit or not is_instance_valid(home):
		came_home.emit(self)   # taking too long: just reappear on Dad
		return
	return_speed += return_accel * delta
	global_position = global_position.move_toward(home.global_position, return_speed * delta)
	rotation = lerp_angle(rotation, 0.0, 1.0 - exp(-12.0 * delta))
	if global_position.distance_to(home.global_position) < 2.0:
		came_home.emit(self)


func is_going_home() -> bool:
	return state == State.RETURNING


func is_popped() -> bool:
	return state == State.POPPED


# Spikes call this. The kid bursts like a tiny Dad death and is out of play for
# pop_time seconds, then pops back onto Dad.
func pop() -> void:
	if state == State.RETURNING or state == State.POPPED:
		return
	state = State.POPPED
	pop_time_left = pop_time
	remove_from_group("thrown_hands")   # guards, levers and spikes ignore it now
	collision_layer = 0                 # buttons stop feeling it
	collision_mask = 0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	pop_burst()
	hide()


func pop_burst() -> void:
	var world := get_parent()
	var color := Color.WHITE
	for child in get_children():
		if child is Polygon2D:
			color = child.color
			break
	var dot_shape := PackedVector2Array()
	for i in 6:
		dot_shape.append(Vector2.from_angle(TAU * i / 6.0) * 1.5)
	for i in POP_DOTS:
		var dot := Polygon2D.new()
		dot.polygon = dot_shape
		dot.color = color
		dot.z_index = 50
		world.add_child(dot)
		dot.global_position = global_position
		var dir := Vector2.from_angle(TAU * i / POP_DOTS - PI / 2.0)
		var t := dot.create_tween().set_parallel()
		t.tween_property(dot, "position", dot.position + dir * POP_RADIUS, POP_BURST_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(dot, "scale", Vector2(0.3, 0.3), POP_BURST_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(dot, "modulate:a", 0.0, POP_BURST_TIME * 0.5).set_delay(POP_BURST_TIME * 0.5)
		t.chain().tween_callback(dot.queue_free)

	# A small, high-pitched version of Dad's death sound
	var sound := AudioStreamPlayer2D.new()
	sound.stream = POP_SOUND
	sound.pitch_scale = 1.8
	sound.volume_db = -6.0
	world.add_child(sound)
	sound.global_position = global_position
	sound.play()
	sound.finished.connect(sound.queue_free)


# Where a thrown kid will be after `time` seconds. It steps one physics tick at a
# time like fly() does, so the aim dots line up exactly with the real flight.
static func predicted_position(start: Vector2, velocity: Vector2, time: float) -> Vector2:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ticks := roundf(time / tick)
	var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
		* ProjectSettings.get_setting("physics/2d/default_gravity_vector")
	return start + velocity * (ticks * tick) + gravity * (tick * tick * ticks * (ticks + 1.0) / 2.0)
