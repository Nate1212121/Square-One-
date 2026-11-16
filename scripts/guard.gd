extends CharacterBody2D
## Basic security guard.
##
## Patrols back and forth (turning at walls and ledges). When the player is close
## and roughly level, it notices them (cap tilts up), chases, winds up (cap dips,
## fist pulls back) and punches. Touching it or getting punched sends the player
## back to the room's PlayerStart. A ground pound onto it defeats it: the cap flies
## off and the player bounces up.
##
## Place guards inside a room scene (as children of the room) so they reset when
## the player dies there.

signal defeated

const DeathEffect := preload("res://scripts/death_effect.gd")

@export var start_facing := 1                # 1 = right, -1 = left
@export var patrol_speed := 35.0
@export var chase_speed := 80.0
@export var sight_range := 110.0             # notices the player this far away (sideways)...
@export var sight_height := 24.0             # ...if they're at most this far above/below
@export var give_up_range := 180.0           # stops chasing when the player gets this far away
@export var punch_range := 20.0              # starts a punch when this close
@export var alert_time := 0.3                # pause after noticing the player
@export var windup_time := 0.35              # warning before the punch (cap dips, fist pulls back)
@export var punch_time := 0.15               # how long the punch can hit
@export var recover_time := 0.5              # pause after punching
@export var stomp_bounce := -320.0           # player's upward speed after pounding a guard
@export var fist_kill_speed := 60.0          # a thrown fist moving at least this fast defeats us (resting fists are harmless)
@export var fist_hit_size := Vector2(14, 18)  # thrown fists hit anywhere in this box (body + cap, a bit generous)
@export var fist_hit_offset := Vector2(0, -3) # its center, relative to the guard's center (up = toward the cap)
@export var hit_stop_time := 0.06            # freeze-frame when defeated (seconds; 0 = off)
@export var debris_lifetime := 1.4           # seconds the flying pieces stay before fading out
@export var hit_size := Vector2(10, 10)      # touching this box (centered on the guard) kills the player
@export var punch_offset := Vector2(13, 0)   # where the punch hits, in front of the guard
@export var punch_size := Vector2(10, 8)     # size of the punch's hit box

enum State { PATROL, ALERT, CHASE, WINDUP, PUNCH, RECOVER, DEAD }

var state := State.PATROL
var state_time := 0.0
var facing := 1
var start_position := Vector2.ZERO
var player: CharacterBody2D
var bob_time := 0.0
var player_was_pounding := false   # last frame: a pound that lands this frame still counts
var hand_last_position := {}       # thrown hand -> where it was last frame (so fast throws can't skip over us)
var debris: Array[Node] = []       # physics pieces from our last defeat (cleared on reset)

@onready var visual: Node2D = $Visual
@onready var body_poly: Polygon2D = $Visual/Body
@onready var hat: Polygon2D = $Visual/Hat
@onready var front_fist: Polygon2D = $Visual/FrontFist
@onready var back_fist: Polygon2D = $Visual/BackFist
@onready var shape: CollisionShape2D = $CollisionShape2D
@onready var hat_home := hat.position
@onready var front_home := front_fist.position
@onready var back_home := back_fist.position


func _ready() -> void:
	start_position = position   # in the room (the generator moves the room into place after this)
	facing = 1 if start_facing >= 0 else -1
	var room := _my_room()
	if room:
		if not room.has_signal("reset"):
			room.add_user_signal("reset")   # still works if room.gd is an old copy without it
		room.connect("reset", reset)


func reset() -> void:
	position = start_position
	velocity = Vector2.ZERO
	facing = 1 if start_facing >= 0 else -1
	_set_state(State.PATROL)
	shape.set_deferred("disabled", false)
	visual.show()
	visual.modulate = Color.WHITE
	visual.scale = Vector2(facing, 1)
	hat.position = hat_home
	hat.rotation = 0.0
	hat.modulate = Color.WHITE
	body_poly.scale = Vector2.ONE
	body_poly.position = Vector2.ZERO
	body_poly.rotation = 0.0
	front_fist.position = front_home
	back_fist.position = back_home
	hand_last_position.clear()
	for piece in debris:
		if is_instance_valid(piece):
			piece.queue_free()
	debris.clear()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player:
			# The player is on the same physics layer as walls; don't let our body
			# shove or get shoved by theirs (touching is handled by _check_contact).
			add_collision_exception_with(player)

	if not is_on_floor():
		velocity += get_gravity() * delta
	state_time += delta

	var dx := 0.0
	var dy := 0.0
	if player:
		dx = player.global_position.x - global_position.x
		dy = player.global_position.y - global_position.y

	match state:
		State.PATROL:
			if not _can_walk(facing):
				facing = -facing
			velocity.x = facing * patrol_speed
			if player and absf(dx) < sight_range and absf(dy) < sight_height:
				_face(dx)
				_set_state(State.ALERT)
		State.ALERT:
			velocity.x = 0.0
			if state_time >= alert_time:
				_set_state(State.CHASE)
		State.CHASE:
			_face(dx)
			if absf(dx) > give_up_range or absf(dy) > sight_height * 2.0:
				_set_state(State.PATROL)
			elif absf(dx) <= punch_range:
				velocity.x = 0.0
				_set_state(State.WINDUP)
			elif _can_walk(facing):
				velocity.x = facing * chase_speed
			else:
				velocity.x = 0.0   # don't follow the player off a ledge
		State.WINDUP:
			velocity.x = 0.0
			if state_time >= windup_time:
				_set_state(State.PUNCH)
		State.PUNCH:
			velocity.x = 0.0
			if not DeathEffect.is_dying(player) and _player_touches(global_position + Vector2(punch_offset.x * facing, punch_offset.y), punch_size):
				_kill_player()
				return
			if state_time >= punch_time:
				_set_state(State.RECOVER)
		State.RECOVER:
			velocity.x = 0.0
			if state_time >= recover_time:
				_set_state(State.CHASE)

	move_and_slide()
	_check_contact()
	if state != State.DEAD:
		_check_thrown_fists()


## The room scene we're placed in: the nearest parent with a get_world_rect().
func _my_room() -> Node2D:
	var n := get_parent()
	while n != null and not n.has_method("get_world_rect"):
		n = n.get_parent()
	return n as Node2D


## Player got hit: the death effect (blue burst, black wipe) respawns them at the
## room's PlayerStart and resets the room.
func _kill_player() -> void:
	DeathEffect.kill(player)


func _set_state(new_state: State) -> void:
	state = new_state
	state_time = 0.0


func _face(dx: float) -> void:
	if dx != 0.0:
		facing = 1 if dx > 0.0 else -1


## Can we keep walking this way? No wall right in front, and floor ahead.
func _can_walk(dir: int) -> bool:
	if test_move(global_transform, Vector2(dir * 2, 0)):
		return false   # wall
	# Shift a copy of our body one full body-width ahead and look for floor under it:
	# it only finds some while our front edge is still over the floor.
	var width := 12.0
	if shape.shape is RectangleShape2D:
		width = shape.shape.size.x
	var ahead := global_transform.translated(Vector2(dir * width, 0))
	return test_move(ahead, Vector2(0, 6))


## Does the player's collision box overlap a box of this size centered here?
func _player_touches(center: Vector2, size: Vector2) -> bool:
	if player == null:
		return false
	var player_size := Vector2(12, 12)
	var player_shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if player_shape and player_shape.shape is RectangleShape2D:
		player_size = player_shape.shape.size
	var player_rect := Rect2(player_shape.global_position if player_shape else player.global_position, Vector2.ZERO).grow_individual(
		player_size.x / 2, player_size.y / 2, player_size.x / 2, player_size.y / 2)
	return player_rect.intersects(Rect2(center - size / 2, size))


## Touching the player: a ground pound defeats us (pounds only go straight down,
## so they always come from above), anything else kills them.
func _check_contact() -> void:
	if DeathEffect.is_dying(player):
		return
	var pounding: bool = player != null and player.get("is_ground_pounding") == true
	if _player_touches(global_position, hit_size):
		if pounding or player_was_pounding:
			_stomped()
			return
		_kill_player()
	player_was_pounding = pounding


## Thrown fists (from the player's HandThrower, see hand_throw.gd): one flying at us
## fast enough defeats us. Resting fists and recalled fists flying home are harmless.
func _check_thrown_fists() -> void:
	var thrower := player.get_node_or_null("HandThrower") if player else null
	if thrower == null or not ("thrown" in thrower):
		return
	var seen := {}
	for fist in thrower.thrown:
		var hand = thrower.thrown[fist]
		if not is_instance_valid(hand):
			continue
		seen[hand] = true
		var from: Vector2 = hand_last_position.get(hand, hand.global_position)
		var to: Vector2 = hand.global_position
		hand_last_position[hand] = to
		if thrower.returning.has(fist):
			continue   # recalled fists fly home without hitting anything
		var hand_velocity: Vector2 = hand.linear_velocity
		if hand_velocity.length() < fist_kill_speed:
			continue
		if _path_hits_us(from, to, _hand_radius(hand)):
			hand.linear_velocity = Vector2(-hand_velocity.x * 0.4, -absf(hand_velocity.y) * 0.3 - 60.0)   # fist bounces off
			_defeat(hand_velocity.normalized())
			return
	for hand in hand_last_position.keys():
		if not seen.has(hand):
			hand_last_position.erase(hand)   # recalled or gone


## Did a circle of this radius, moving from `from` to `to` this frame, touch our hit box?
func _path_hits_us(from: Vector2, to: Vector2, radius: float) -> bool:
	var box := Rect2(global_position + fist_hit_offset - fist_hit_size / 2, fist_hit_size).grow(radius)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))   # check every 2 pixels along the way
	for i in steps + 1:
		if box.has_point(from.lerp(to, float(i) / steps)):
			return true
	return false


func _hand_radius(hand: Node) -> float:
	for child in hand.get_children():
		if child is CollisionShape2D and child.shape is CircleShape2D:
			return child.shape.radius
	return 2.0


func _stomped() -> void:
	player.is_ground_pounding = false
	player.velocity.y = stomp_bounce
	# Squashed from above: the pieces burst out sideways, away from the player
	var away := signf(global_position.x - player.global_position.x)
	_defeat(Vector2(away if away != 0.0 else -facing, 0.2).normalized())


## Defeated: a tiny freeze-frame, then the guard breaks into physics pieces (body,
## cap, two fists) that get knocked in `knock` direction. They tumble, bounce off
## the level, can fall off ledges, and fade out after a moment.
func _defeat(knock: Vector2) -> void:
	_set_state(State.DEAD)
	velocity = Vector2.ZERO
	shape.set_deferred("disabled", true)
	defeated.emit()
	var side := signf(knock.x) if knock.x != 0.0 else float(-facing)
	#               part        size              launch speed                                 spin
	_launch_piece(body_poly,  Vector2(12, 12), knock * 200.0 + Vector2(0, -150),                 side * 14.0)
	_launch_piece(hat,        Vector2(12, 5),  knock * 140.0 + Vector2(side * 30.0, -280),       side * 22.0)
	_launch_piece(front_fist, Vector2(3, 3),   knock * 260.0 + Vector2(side * 40.0, -220),       side * 30.0)
	_launch_piece(back_fist,  Vector2(3, 3),   knock * 170.0 + Vector2(-side * 50.0, -240),      -side * 30.0)
	visual.hide()
	_hit_stop()


## Copy one visible part into its own RigidBody2D out in the level and throw it.
func _launch_piece(part: Polygon2D, size: Vector2, launch: Vector2, spin: float) -> void:
	var piece := RigidBody2D.new()
	piece.collision_layer = 0          # nothing bumps into the pieces...
	piece.collision_mask = 1           # ...but they bounce off the level
	piece.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	var material := PhysicsMaterial.new()
	material.bounce = 0.35
	material.friction = 0.8
	piece.physics_material_override = material
	var box := RectangleShape2D.new()
	box.size = size
	var collider := CollisionShape2D.new()
	collider.shape = box
	piece.add_child(collider)
	var look := part.duplicate() as Polygon2D
	look.position = Vector2.ZERO
	look.rotation = 0.0
	look.scale = Vector2(facing, 1)   # keep facing the same way as the guard was
	piece.add_child(look)
	get_parent().add_child(piece)
	piece.global_position = part.global_position
	piece.linear_velocity = launch
	piece.angular_velocity = spin
	debris.append(piece)
	# Flash white on the hit, then fade out after a while
	var color := look.color
	look.color = Color.WHITE
	var t := piece.create_tween()
	t.tween_property(look, "color", color, 0.12)
	t.tween_interval(debris_lifetime)
	t.tween_property(piece, "modulate:a", 0.0, 0.3)
	t.tween_callback(piece.queue_free)


## Freeze the game for a split second on the hit, so it lands with a punch.
func _hit_stop() -> void:
	if hit_stop_time <= 0.0:
		return
	Engine.time_scale = 0.05
	# Timer in real time (not slowed), wired straight to Engine so the game speeds
	# back up even if this guard is freed in the meantime
	get_tree().create_timer(hit_stop_time, true, false, true).timeout.connect(Engine.set.bind("time_scale", 1.0))


# Visuals ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if state == State.DEAD:
		return
	bob_time += delta * 5.0
	visual.scale = Vector2(facing, 1)   # everything below is drawn facing right

	var bob := Vector2(0, round(sin(bob_time)))
	var front := front_home + bob
	var back := back_home + bob
	var hat_tilt := 0.0
	var hat_pos := hat_home
	match state:
		State.ALERT:
			hat_tilt = -0.35            # cap tilts up: "huh?"
			hat_pos += Vector2(0, -2)
		State.CHASE:
			front += Vector2(-2, 0)     # fists swing back while running
			back += Vector2(-2, 0)
		State.WINDUP:
			hat_tilt = 0.3              # cap dips forward: "here it comes"
			front = front_home + Vector2(-5, -1)
		State.PUNCH:
			front = front_home + Vector2(8, -1)
		State.RECOVER:
			front = front_home + Vector2(2, 0)
	hat.rotation = hat_tilt
	hat.position = hat_pos
	front_fist.position = front_fist.position.lerp(front, 1.0 - exp(-30.0 * delta)).round()
	back_fist.position = back_fist.position.lerp(back, 1.0 - exp(-20.0 * delta)).round()
