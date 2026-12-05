class_name Hand
extends CharacterBody2D
# One thrown kid. It flies in an arc, bounces off walls, splats when it lands,
# rolls to a stop, and flies straight back to Dad when called home.
#
# It moves itself every tick with move_and_collide, which sweeps the kid's circle along
# its whole path. So even a fast throw straight into the floor can't skip through a
# wall or get pushed out the far side like the old physics-engine kid could.

signal came_home(hand: Hand)
signal bounced   # hit something (wall, floor, printer...); sent at the touching point, before the bounce changes its speed

enum State { FLYING, ROLLING, RETURNING, POPPED }

const RADIUS := 2.5      # same as the circle in hand.tscn
const MAX_HITS := 4      # bounces handled in one tick (e.g. into a corner)
const MAX_SPEED := 1200.0
const POP_DOTS := 6          # popped on spikes: a mini version of Dad's death burst
const POP_RADIUS := 10.0
const POP_BURST_TIME := 0.35
const QUIP_HIT_SPEED := 60.0   # hitting a wall at least this fast can make the kid say something (kid_lines.gd)
const SOUND_HIT_SPEED := 30.0  # hitting anything at least this fast makes a sound (sound_bank.gd)
const LOUD_HIT_SPEED := 400.0  # hitting this fast or faster makes the sound at full volume
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")
const Slime := preload("res://scripts/slime/slime_trails.gd")
const SLIME_SPLAT_SPEED := 120.0  # hitting a tile at least this fast splats slime on it (with droplets)...
const SLIME_FULL_SPEED := 600.0   # ...the most at this speed
const SLIME_TRAIL := 0.4          # rolling or sliding: chance per tick each pixel it touches gets slimed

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
var quip_left := 0           # lines this throw may still say (HandThrower.throw_at rolls it: kid_lines.gd THROW_CHANCE)
var thrown_line_in := -1.0   # game time left until its "thrown" line (HandThrower.throw_at sets it); < 0 = none coming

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
		bounced.emit()
		cancel_thrown_line()   # it hit something first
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


# A moment after the throw (KidLines.THROWN_DELAY), a kid still sailing through the air may
# yell about it (kid_lines.gd "thrown"). Counted in game time: slow motion and pauses count right.
func _thrown_line(delta: float) -> void:
	if thrown_line_in < 0.0:
		return
	thrown_line_in -= delta
	if thrown_line_in <= 0.0:
		thrown_line_in = -1.0
		if state == State.FLYING:
			KidQuip.maybe_say(self, "thrown")


# Too late to yell about the throw: it hit something (anything that hits a kid calls
# KidQuip.maybe_say, which calls this), or it was called home or popped.
func cancel_thrown_line() -> void:
	thrown_line_in = -1.0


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
			KidQuip.maybe_say(self, _quip_kind(hit, "ground"))
			_hit_sound(hit, -into, "kid_land")
		var up_speed := linear_velocity.dot(normal)
		if up_speed < stick_speed:
			linear_velocity -= normal * up_speed   # too soft to bounce: stay on the floor
		return true

	if absf(normal.x) > 0.7:
		angular_velocity *= -0.6   # hit a wall: tumble the other way
	if -into >= QUIP_HIT_SPEED:
		KidQuip.maybe_say(self, _quip_kind(hit, "wall"))
	_hit_sound(hit, -into, "kid_bonk")
	return false


# The bump of hitting something at `speed`: louder the faster, and printers and steel doors
# clank, strip curtains flap. `plain` is the sound for anything else (the floor or a wall).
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


# Which of the kids' word banks (kid_lines.gd) a hit is: a printer, a strip curtain, or
# `plain` (the ground or a wall).
func _quip_kind(hit: KinematicCollision2D, plain: String) -> String:
	var thing := hit.get_collider()
	if thing is Turret:
		return "printer"
	if thing is TileMapLayer:
		# the tile just behind the point it touched (collision bodies cover several tiles)
		var cell: Vector2i = thing.local_to_map(thing.to_local(hit.get_position() - hit.get_normal()))
		var data: TileData = thing.get_cell_tile_data(cell)
		# the strip curtain is the tile that only stops thrown kids (the HandBlocker physics layer)
		var blocker := _hand_blocker_layer(thing.tile_set)
		if data and blocker >= 0 and data.get_collision_polygons_count(blocker) > 0 \
				and data.get_collision_polygons_count(0) == 0:
			return "curtain"
	return plain


# The tileset's physics layer on the HandBlocker collision layer (16), or -1.
func _hand_blocker_layer(tile_set: TileSet) -> int:
	if tile_set == null:
		return -1
	for i in tile_set.get_physics_layers_count():
		if tile_set.get_physics_layer_collision_layer(i) == 16:
			return i
	return -1


# Slime on the tile the kid touched (before the bounce changes its speed): a splat with
# droplets if it hit hard, a little smear if it's rolling or sliding along. Only tiles:
# doors, printers, guards and the like stay clean.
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
	cancel_thrown_line()
	Sfx.play(self, "recall")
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
	cancel_thrown_line()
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
	var color := Color("8dcf7f")   # the kids' jelly green (art/characters/kid.aseprite)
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

	Sfx.play(self, "kid_pop")   # a small, high-pitched version of Dad's old death sound


# Where a thrown kid will be after `time` seconds. It steps one physics tick at a
# time like fly() does, so the aim dots line up exactly with the real flight.
static func predicted_position(start: Vector2, velocity: Vector2, time: float) -> Vector2:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ticks := roundf(time / tick)
	var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
		* ProjectSettings.get_setting("physics/2d/default_gravity_vector")
	return start + velocity * (ticks * tick) + gravity * (tick * tick * ticks * (ticks + 1.0) / 2.0)


# What a thrown kid flying straight from `from` to `to` would hit first (like intersect_ray),
# or {} if nothing. Kids fly up (and sideways) through one-way platforms and only land on
# one when coming down onto its top, so that's the only time a platform counts. A plain
# raycast stops at every platform, from any side.
static func path_hit(world: World2D, from: Vector2, to: Vector2, exclude: Array[RID] = []) -> Dictionary:
	var ray := PhysicsRayQueryParameters2D.create(from, to, HandThrower.WORLD_LAYER, exclude)
	var dir := (to - from).normalized()
	for i in LevelRay.MAX_PLATFORMS:
		var hit := world.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or not LevelRay.is_platform(hit, HandThrower.WORLD_LAYER):
			return hit
		if dir.y > 0.0 and hit.normal.y < -0.5:
			return hit   # falling onto the platform's top: the kid lands here
		if hit.position.distance_to(to) <= 0.5:
			return {}    # the platform is at the very end of this stretch
		ray.from = hit.position + dir * 0.5   # carry on from inside it (rays ignore shapes they start in)
		if LevelRay.solid_at(world, ray.from, HandThrower.WORLD_LAYER, exclude):
			return hit   # clipped the end of a platform where it runs into a wall
	return {}
