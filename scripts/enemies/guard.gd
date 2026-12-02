class_name Guard
extends CharacterBody2D
# Security guard: types at a desk (or patrols), spots the player, chases and punches them.
# A ground pound or a fast thrown hand breaks it into pieces.

signal defeated

enum State { DESK, HOP, PATROL, ALERT, CHASE, WINDUP, PUNCH, RECOVER, DEAD }

const HAND_KILL_SPEED := 60.0               # thrown hands slower than this are harmless
const HAND_HIT_SIZE := Vector2(14, 18)      # thrown hands hit anywhere in this box (body + cap)
const HAND_HIT_OFFSET := Vector2(0, -3)     # center of that box, from the guard's center
const TOUCH_SIZE := Vector2(10, 10)         # touching this box kills the player
const PUNCH_OFFSET := Vector2(13, 0)        # where the punch hits, in front of the guard
const PUNCH_SIZE := Vector2(10, 8)          # size of the punch's hit box
const HIT_STOP_TIME := 0.06                 # freeze-frame when defeated (seconds)
const DEBRIS_LIFETIME := 1.4                # seconds the flying pieces stay before fading
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

@export var start_facing := 1         # 1 = right, -1 = left
@export var starts_at_desk := true    # sits typing until it spots the player
@export var desk_hop_speed := -130.0  # little hop up out of the chair when it spots the player
@export var type_speed := 9.0         # key presses per second while typing
@export var patrol_speed := 35.0
@export var chase_speed := 80.0
@export var sight_range := 110.0      # notices the player this far away in front of it...
@export var sight_behind := 20.0      # ...or this close behind it (it hears you)...
@export var sight_height := 24.0      # ...if they're at most this far above or below, and no wall is in the way
@export var give_up_range := 180.0    # stops chasing when the player gets this far away
@export var punch_range := 20.0       # starts a punch when this close
@export var alert_time := 0.3         # pause after noticing the player
@export var windup_time := 0.35       # warning before the punch
@export var punch_time := 0.15        # how long the punch can hit
@export var recover_time := 0.5       # pause after punching
@export var step_height := 4.0        # walks up ledges this tall instead of turning around

var state := State.PATROL
var state_time := 0.0
var facing := 1
var start_position := Vector2.ZERO
var player: CharacterBody2D
var bob_time := 0.0
var type_time := 0.0
var player_was_pounding := false   # a pound that lands one frame late still counts
var hand_last_position := {}       # thrown hand -> where it was last frame
var debris: Array[Node] = []       # pieces from our last defeat (cleared on reset)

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
	# Local position, so it stays right wherever the room sits in the tower.
	start_position = position
	facing = _start_direction()
	_set_state(_start_state())
	var room := _my_room()
	if room:
		room.reset.connect(reset)


func reset() -> void:
	position = start_position
	velocity = Vector2.ZERO
	facing = _start_direction()
	_set_state(_start_state())
	type_time = 0.0
	shape.set_deferred("disabled", false)
	hand_last_position.clear()
	_reset_look()
	_clear_debris()


func _reset_look() -> void:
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


func _clear_debris() -> void:
	for piece in debris:
		if is_instance_valid(piece):
			piece.queue_free()
	debris.clear()


func _start_state() -> State:
	if starts_at_desk:
		return State.DESK
	return State.PATROL


func _start_direction() -> int:
	if start_facing >= 0:
		return 1
	return -1


# The Room we were placed in (null if we're not inside one).
func _my_room() -> Room:
	var node := get_parent()
	while node != null and not (node is Room):
		node = node.get_parent()
	return node as Room


# Brain -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if player == null:
		_find_player()
	if not is_on_floor():
		velocity += get_gravity() * delta
	state_time += delta

	var to_player := Vector2.ZERO
	if player:
		to_player = player.global_position - global_position

	match state:
		State.DESK:
			velocity.x = 0.0
			if _sees_player(to_player):
				_face(to_player.x)
				velocity.y = desk_hop_speed
				_set_state(State.HOP)
		State.HOP:
			velocity.x = 0.0
			# Back on the floor after the hop: get up and start patrolling.
			if state_time > 0.1 and is_on_floor():
				_set_state(State.PATROL)
		State.PATROL:
			_patrol(to_player)
		State.ALERT:
			_wait_then(alert_time, State.CHASE)
		State.CHASE:
			_chase(to_player)
		State.WINDUP:
			_wait_then(windup_time, State.PUNCH)
		State.PUNCH:
			velocity.x = 0.0
			if _punch_lands():
				DeathEffect.kill(player)
				return
			if state_time >= punch_time:
				_set_state(State.RECOVER)
		State.RECOVER:
			_wait_then(recover_time, State.CHASE)

	var snap := floor_snap_length
	if _try_step_up(delta):
		floor_snap_length = step_height + snap   # settle onto the step's top this move
	move_and_slide()
	floor_snap_length = snap
	_check_contact()
	if state != State.DEAD:
		_check_thrown_hands()


func _find_player() -> void:
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	if player:
		# Don't let our bodies push each other (touching is handled by _check_contact).
		add_collision_exception_with(player)


func _set_state(new_state: State) -> void:
	state = new_state
	state_time = 0.0
	if new_state == State.ALERT:
		Sfx.play(self, "guard_alert")
	elif new_state == State.PUNCH:
		Sfx.play(self, "guard_punch")


# Stand still, then move on to the next state after `wait` seconds.
func _wait_then(wait: float, next_state: State) -> void:
	velocity.x = 0.0
	if state_time >= wait:
		_set_state(next_state)


func _patrol(to_player: Vector2) -> void:
	if not _can_walk(facing):
		facing = -facing
	velocity.x = facing * patrol_speed
	if _sees_player(to_player):
		_face(to_player.x)
		_set_state(State.ALERT)


# What the guard can see: the way its cap faces (and a little behind), at about its own
# height, and never through walls, floors or closed doors (one-way platforms don't block it).
func _sees_player(to_player: Vector2) -> bool:
	if player == null or DeathEffect.is_dying(player):
		return false
	if absf(to_player.y) >= sight_height:
		return false
	var ahead := to_player.x * facing
	if ahead >= sight_range or ahead <= -sight_behind:
		return false
	var eye := global_position + Vector2(0, -3)
	var exclude: Array[RID] = [get_rid(), player.get_rid()]
	return LevelRay.cast(get_world_2d(), eye, player.global_position, exclude).is_empty()   # (sees through one-way platforms)


func _chase(to_player: Vector2) -> void:
	_face(to_player.x)
	if absf(to_player.x) > give_up_range or absf(to_player.y) > sight_height * 2.0:
		_set_state(State.PATROL)
	elif absf(to_player.x) <= punch_range:
		velocity.x = 0.0
		_set_state(State.WINDUP)
	elif _can_walk(facing):
		velocity.x = facing * chase_speed
	else:
		velocity.x = 0.0   # don't follow the player off a ledge


func _punch_lands() -> bool:
	if DeathEffect.is_dying(player):
		return false
	var fist_center := global_position + Vector2(PUNCH_OFFSET.x * facing, PUNCH_OFFSET.y)
	return _player_touches(fist_center, PUNCH_SIZE)


func _face(dx: float) -> void:
	if dx > 0.0:
		facing = 1
	elif dx < 0.0:
		facing = -1


# Can we keep walking this way? No wall right in front, and floor ahead.
func _can_walk(dir: int) -> bool:
	if test_move(global_transform, Vector2(dir * 2, 0)):
		return _is_step(Vector2(dir * 2, 0))   # a low step is fine, a wall isn't
	# Test a copy of our body one body-width ahead: it only finds floor below it
	# while our front edge is still over the floor.
	var width := 12.0
	if shape.shape is RectangleShape2D:
		width = shape.shape.size.x
	var ahead := global_transform.translated(Vector2(dir * width, 0))
	return test_move(ahead, Vector2(0, 6))


# Is what's blocking a move by `ahead` low enough to step up onto?
func _is_step(ahead: Vector2) -> bool:
	var up := Vector2(0.0, -step_height)
	if test_move(global_transform, up):
		return false   # no headroom above us
	return not test_move(global_transform.translated(up), ahead)


# Walking into a low step: lift the body up by step_height so this frame's move
# carries us over it (move_and_slide then snaps us down onto the step).
# Returns true if we lifted.
func _try_step_up(delta: float) -> bool:
	if not is_on_floor() or velocity.x == 0.0 or velocity.y < 0.0:
		return false
	var ahead := Vector2(signf(velocity.x) * maxf(absf(velocity.x) * delta, 1.0), 0.0)
	if not test_move(global_transform, ahead) or not _is_step(ahead):
		return false
	position.y -= step_height
	return true


# Does the player's collision box overlap a box of this size centered here?
func _player_touches(center: Vector2, size: Vector2) -> bool:
	if player == null:
		return false
	var player_center := player.global_position
	var player_size := Vector2(12, 12)
	var player_shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if player_shape:
		player_center = player_shape.global_position
		if player_shape.shape is RectangleShape2D:
			player_size = player_shape.shape.size
	var player_box := Rect2(player_center - player_size / 2, player_size)
	return player_box.intersects(Rect2(center - size / 2, size))


# Touching the player: a ground pound defeats us (pounds only go straight down,
# so they always come from above). Any other touch kills the player.
func _check_contact() -> void:
	if DeathEffect.is_dying(player):
		return
	var pounding: bool = player != null and player.is_ground_pounding
	if _player_touches(global_position, TOUCH_SIZE):
		if pounding or player_was_pounding:
			_stomped()
			return
		DeathEffect.kill(player)
	player_was_pounding = pounding


# A thrown hand flying at us fast enough defeats us. Resting hands and hands
# flying home are harmless.
func _check_thrown_hands() -> void:
	var seen := {}
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		seen[hand] = true
		# Check the whole path since last frame, so fast hands can't skip past us.
		var from: Vector2 = hand_last_position.get(hand, hand.global_position)
		var to: Vector2 = hand.global_position
		hand_last_position[hand] = to
		if hand.is_going_home():
			continue
		var hand_velocity: Vector2 = hand.linear_velocity
		if hand_velocity.length() < HAND_KILL_SPEED:
			continue
		if _path_hits_us(from, to, Hand.RADIUS):
			# The hand bounces back off us.
			hand.linear_velocity = Vector2(-hand_velocity.x * 0.4, -absf(hand_velocity.y) * 0.3 - 60.0)
			_defeat(hand_velocity.normalized())
			KidQuip.maybe_say(hand, "guard")
			return
	# Forget hands that were recalled or freed.
	for hand in hand_last_position.keys():
		if not seen.has(hand):
			hand_last_position.erase(hand)


# Did a circle of this radius, moving from `from` to `to`, touch our hit box?
func _path_hits_us(from: Vector2, to: Vector2, radius: float) -> bool:
	var box := Rect2(global_position + HAND_HIT_OFFSET - HAND_HIT_SIZE / 2, HAND_HIT_SIZE).grow(radius)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))   # a check every 2 pixels
	for i in steps + 1:
		if box.has_point(from.lerp(to, float(i) / steps)):
			return true
	return false


# The pound smashes straight through us and keeps going (no bounce back up).
func _stomped() -> void:
	# The pieces burst out sideways, away from the player.
	var away := signf(global_position.x - player.global_position.x)
	if away == 0.0:
		away = -facing
	_defeat(Vector2(away, 0.2).normalized())

func hit_with_shockwave(dir: float) -> void:
	print_debug("hit")
	if state == State.DEAD:
		return
	# The shockwave tells us from inside a physics callback (body_entered), where
	# new physics bodies can't be set up, so break apart right after it. Dead now,
	# though, so we can't still kill the player or get hit twice meanwhile.
	_set_state(State.DEAD)
	_defeat.call_deferred(Vector2(dir, -0.3).normalized())
	


# Defeat ----------------------------------------------------------------------

# Break into physics pieces knocked toward `knock`, after a tiny freeze-frame.
func _defeat(knock: Vector2) -> void:
	_set_state(State.DEAD)
	velocity = Vector2.ZERO
	shape.set_deferred("disabled", true)
	defeated.emit()
	var side := signf(knock.x)
	if knock.x == 0.0:
		side = -facing
	#             part        size             launch speed                                spin
	_launch_piece(body_poly,  Vector2(12, 12), knock * 200.0 + Vector2(0, -150),           side * 14.0)
	_launch_piece(hat,        Vector2(12, 5),  knock * 140.0 + Vector2(side * 30.0, -280), side * 22.0)
	_launch_piece(front_fist, Vector2(3, 3),   knock * 260.0 + Vector2(side * 40.0, -220), side * 30.0)
	_launch_piece(back_fist,  Vector2(3, 3),   knock * 170.0 + Vector2(-side * 50.0, -240), -side * 30.0)
	visual.hide()
	Sfx.play(self, "guard_ko")
	Sfx.play(self, "guard_oof")
	_hit_stop()


# Copy one body part into its own RigidBody2D out in the level and throw it.
func _launch_piece(part: Polygon2D, size: Vector2, launch: Vector2, spin: float) -> void:
	var piece := RigidBody2D.new()
	piece.collision_layer = 0   # nothing bumps into the pieces...
	piece.collision_mask = 1    # ...but they bounce off the level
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
	look.scale = Vector2(facing, 1)   # keep facing the way the guard was
	piece.add_child(look)

	get_parent().add_child(piece)
	piece.global_position = part.global_position
	piece.linear_velocity = launch
	piece.angular_velocity = spin
	debris.append(piece)
	_flash_then_fade(piece, look)


# Flash white on the hit, then fade the piece out after a while.
func _flash_then_fade(piece: Node2D, look: Polygon2D) -> void:
	var color := look.color
	look.color = Color.WHITE
	var tween := piece.create_tween()
	tween.tween_property(look, "color", color, 0.12)
	tween.tween_interval(DEBRIS_LIFETIME)
	tween.tween_property(piece, "modulate:a", 0.0, 0.3)
	tween.tween_callback(piece.queue_free)


# Slow the game almost to a stop for a split second, so the hit lands hard.
func _hit_stop() -> void:
	Engine.time_scale = 0
	# Real-time timer that sets Engine.time_scale back to 1 directly, so the game
	# speeds up again even if this guard is freed in the meantime.
	var timer := get_tree().create_timer(HIT_STOP_TIME, true, false, true)
	timer.timeout.connect(Engine.set.bind("time_scale", 1.0))


# Look ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if state == State.DEAD:
		return
	bob_time += delta * 5.0
	visual.scale = Vector2(facing, 1)   # the poses below are drawn facing right
	if state == State.DESK:
		_type_at_desk(delta)
		return

	var bob := Vector2(0, round(sin(bob_time)))
	var front := front_home + bob
	var back := back_home + bob
	var hat_tilt := 0.0
	var hat_pos := hat_home
	match state:
		State.ALERT, State.HOP:
			hat_tilt = -0.35   # cap tilts up: "huh?"
			hat_pos += Vector2(0, -2)
		State.CHASE:
			front += Vector2(-2, 0)   # fists swing back while running
			back += Vector2(-2, 0)
		State.WINDUP:
			hat_tilt = 0.3   # cap dips forward: "here it comes"
			front = front_home + Vector2(-5, -1)
		State.PUNCH:
			front = front_home + Vector2(8, -1)
		State.RECOVER:
			front = front_home + Vector2(2, 0)
	hat.rotation = hat_tilt
	hat.position = hat_pos
	# Fists slide smoothly toward their pose, snapped to whole pixels.
	front_fist.position = front_fist.position.lerp(front, 1.0 - exp(-30.0 * delta)).round()
	back_fist.position = back_fist.position.lerp(back, 1.0 - exp(-20.0 * delta)).round()


# One hand on each side of the body, tapping keys in turn, with a short pause
# every so often like someone reading what they typed.
func _type_at_desk(delta: float) -> void:
	type_time += delta
	hat.rotation = 0.0
	hat.position = hat_home
	var front := Vector2(7, 1)    # right of the body (when facing right)
	var back := Vector2(-8, 1)    # left of the body
	if fmod(type_time, 2.5) < 2.0:
		if int(type_time * type_speed) % 2 == 0:
			front.y -= 2
		else:
			back.y -= 2
	front_fist.position = front
	back_fist.position = back
