class_name Hand
extends CharacterBody2D

signal came_home(hand: Hand)
signal bounced

enum State { FLYING, ROLLING, RETURNING, POPPED }

const RADIUS := 2.5
const MAX_HITS := 4
const MAX_SPEED := 1200.0
const POP_DOTS := 6
const POP_RADIUS := 10.0
const POP_BURST_TIME := 0.35
const QUIP_HIT_SPEED := 60.0
const SOUND_HIT_SPEED := 30.0
const LOUD_HIT_SPEED := 400.0
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")
const Slime := preload("res://scripts/slime/slime_trails.gd")
const SLIME_SPLAT_SPEED := 120.0
const SLIME_FULL_SPEED := 600.0
const SLIME_TRAIL := 0.4

@export var bounciness := 0.4
@export var stick_speed := 40.0
@export var landing_keep_speed := 0.5
@export var roll_friction := 400.0
@export var settle_speed := 6.0
@export var spin_damp := 3.0
@export var stuck_time_limit := 0.25
@export var return_start_speed := 150.0
@export var return_accel := 1500.0
@export var return_time_limit := 2.0
@export var pop_time := 4.0

var linear_velocity := Vector2.ZERO
var angular_velocity := 0.0

var state := State.FLYING
var home: Node2D
var return_speed := 0.0
var return_time := 0.0
var stuck_time := 0.0
var pop_time_left := 0.0
var quip_left := 0
var thrown_line_in := -1.0

var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
	* ProjectSettings.get_setting("physics/2d/default_gravity_vector")


func _ready() -> void:
	add_to_group("thrown_hands")


func _physics_process(delta: float) -> void:
	match state:
		State.FLYING, State.ROLLING:
			fly(delta)
			check_stuck(delta)
			_thrown_line(delta)
		State.RETURNING:
			fly_home(delta)
		State.POPPED:
			pop_time_left -= delta
			if pop_time_left <= 0.0:
				came_home.emit(self)


func fly(delta: float) -> void:
	linear_velocity += gravity * delta
	linear_velocity = linear_velocity.limit_length(MAX_SPEED)

	var on_floor := false
	var time_left := 1.0
	for i in MAX_HITS:
		var hit := move_and_collide(linear_velocity * delta * time_left)
		if hit == null:
			break
		bounced.emit()
		cancel_thrown_line()
		_slime(hit)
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


func _thrown_line(delta: float) -> void:
	if thrown_line_in < 0.0:
		return
	thrown_line_in -= delta
	if thrown_line_in <= 0.0:
		thrown_line_in = -1.0
		if state == State.FLYING:
			KidQuip.maybe_say(self, "thrown")


func cancel_thrown_line() -> void:
	thrown_line_in = -1.0


func bounce_off(hit: KinematicCollision2D) -> bool:
	var normal := hit.get_normal()
	var into := linear_velocity.dot(normal)
	if into >= 0.0:
		return normal.y < -0.7

	var bounce := clampf(bounciness + surface_bounce(hit.get_collider()), 0.0, 1.0)
	linear_velocity -= normal * into * (1.0 + bounce)

	if normal.y < -0.7:
		if state == State.FLYING:
			linear_velocity.x *= landing_keep_speed
			KidQuip.maybe_say(self, _quip_kind(hit, "ground"))
			_hit_sound(hit, -into, "kid_land")
		var up_speed := linear_velocity.dot(normal)
		if up_speed < stick_speed:
			linear_velocity -= normal * up_speed
		return true

	if absf(normal.x) > 0.7:
		angular_velocity *= -0.6
	if -into >= QUIP_HIT_SPEED:
		KidQuip.maybe_say(self, _quip_kind(hit, "wall"))
	_hit_sound(hit, -into, "kid_bonk")
	return false


func _hit_sound(hit: KinematicCollision2D, speed: float, plain: String) -> void:
	if speed < SOUND_HIT_SPEED:
		return
	var sound := plain
	var thing := hit.get_collider()
	if thing is Turret or thing is DoorHalf:
		sound = "kid_hit_metal"
	elif _quip_kind(hit, plain) == "curtain":
		sound = "kid_hit_curtain"
	Sfx.play(self, sound, 1.0, linear_to_db(clampf(speed / LOUD_HIT_SPEED, 0.25, 1.0)))


func _quip_kind(hit: KinematicCollision2D, plain: String) -> String:
	var thing := hit.get_collider()
	if thing is Turret:
		return "printer"
	if thing is TileMapLayer:
		var cell: Vector2i = thing.local_to_map(thing.to_local(hit.get_position() - hit.get_normal()))
		var data: TileData = thing.get_cell_tile_data(cell)
		var blocker := _hand_blocker_layer(thing.tile_set)
		if data and blocker >= 0 and data.get_collision_polygons_count(blocker) > 0 \
				and data.get_collision_polygons_count(0) == 0:
			return "curtain"
	return plain


func _hand_blocker_layer(tile_set: TileSet) -> int:
	if tile_set == null:
		return -1
	for i in tile_set.get_physics_layers_count():
		if tile_set.get_physics_layer_collision_layer(i) == 16:
			return i
	return -1


func _slime(hit: KinematicCollision2D) -> void:
	if hit.get_collider() is not TileMapLayer:
		return
	var normal := hit.get_normal()
	var at := hit.get_position()
	var speed := -linear_velocity.dot(normal)
	if speed >= SLIME_SPLAT_SPEED:
		var t := clampf(inverse_lerp(SLIME_SPLAT_SPEED, SLIME_FULL_SPEED, speed), 0.0, 1.0)
		Slime.splash(self, at, normal, lerpf(0.05, 0.45, t), RADIUS)
	else:
		var along := Vector2(-normal.y, normal.x) * RADIUS * 0.6
		Slime.smear(self, at - along, at + along, normal, SLIME_TRAIL, 2)


func surface_bounce(collider: Object) -> float:
	if collider is PhysicsBody2D and collider.get("physics_material_override") is PhysicsMaterial:
		return collider.physics_material_override.bounce
	return 0.0


func roll(delta: float) -> void:
	state = State.ROLLING
	linear_velocity.x = move_toward(linear_velocity.x, 0.0, roll_friction * delta)
	if linear_velocity.length() < settle_speed:
		linear_velocity = Vector2.ZERO
	angular_velocity = linear_velocity.x / RADIUS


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


func stick() -> void:
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0


func go_home() -> void:
	if state == State.RETURNING or state == State.POPPED:
		return
	state = State.RETURNING
	cancel_thrown_line()
	Sfx.play(self, "recall")
	return_speed = return_start_speed
	return_time = 0.0
	collision_layer = 0
	collision_mask = 0


func fly_home(delta: float) -> void:
	return_time += delta
	if return_time >= return_time_limit or not is_instance_valid(home):
		came_home.emit(self)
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


func pop() -> void:
	if state == State.RETURNING or state == State.POPPED:
		return
	state = State.POPPED
	cancel_thrown_line()
	pop_time_left = pop_time
	remove_from_group("thrown_hands")
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	pop_burst()
	hide()


func pop_burst() -> void:
	var world := get_parent()
	var color := Color("8dcf7f")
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

	Sfx.play(self, "kid_pop")


static func predicted_position(start: Vector2, velocity: Vector2, time: float) -> Vector2:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ticks := roundf(time / tick)
	var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
		* ProjectSettings.get_setting("physics/2d/default_gravity_vector")
	return start + velocity * (ticks * tick) + gravity * (tick * tick * ticks * (ticks + 1.0) / 2.0)


static func path_hit(world: World2D, from: Vector2, to: Vector2, exclude: Array[RID] = []) -> Dictionary:
	var ray := PhysicsRayQueryParameters2D.create(from, to, HandThrower.WORLD_LAYER, exclude)
	var dir := (to - from).normalized()
	for i in LevelRay.MAX_PLATFORMS:
		var hit := world.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or not LevelRay.is_platform(hit, HandThrower.WORLD_LAYER):
			return hit
		if dir.y > 0.0 and hit.normal.y < -0.5:
			return hit
		if hit.position.distance_to(to) <= 0.5:
			return {}
		ray.from = hit.position + dir * 0.5
		if LevelRay.solid_at(world, ray.from, HandThrower.WORLD_LAYER, exclude):
			return hit
	return {}
