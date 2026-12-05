class_name Guard
extends CharacterBody2D

enum State { DESK, HOP, PATROL, ALERT, CHASE, WINDUP, PUNCH, RECOVER, DEAD }

const HAND_KILL_SPEED := 60.0
const HAND_HIT_SIZE := Vector2(14, 18)
const HAND_HIT_OFFSET := Vector2(0, -3)
const TOUCH_SIZE := Vector2(10, 10)
const PUNCH_OFFSET := Vector2(13, 0)
const PUNCH_SIZE := Vector2(10, 8)
const HIT_STOP_TIME := 0.06
const DEBRIS_LIFETIME := 1.4
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")
const HitStop := preload("res://scripts/player/hit_stop.gd")

@export var start_facing := 1
@export var starts_at_desk := true
@export var desk_hop_speed := -130.0
@export var type_speed := 9.0
@export var patrol_speed := 35.0
@export var chase_speed := 80.0
@export var sight_range := 110.0
@export var sight_behind := 20.0
@export var sight_height := 24.0
@export var give_up_range := 180.0
@export var punch_range := 20.0
@export var alert_time := 0.3
@export var windup_time := 0.35
@export var punch_time := 0.15
@export var recover_time := 0.5
@export var step_height := 4.0

var state := State.PATROL
var state_time := 0.0
var facing := 1
var start_position := Vector2.ZERO
var player: CharacterBody2D
var bob_time := 0.0
var type_time := 0.0
var player_was_pounding := false
var hand_last_position := {}
var debris: Array[Node] = []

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


func _my_room() -> Room:
	var node := get_parent()
	while node != null and not (node is Room):
		node = node.get_parent()
	return node as Room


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
		floor_snap_length = step_height + snap
	move_and_slide()
	floor_snap_length = snap
	_check_contact()
	if state != State.DEAD:
		_check_thrown_hands()


func _find_player() -> void:
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	if player:
		add_collision_exception_with(player)


func _set_state(new_state: State) -> void:
	state = new_state
	state_time = 0.0
	if new_state == State.ALERT:
		Sfx.play(self, "guard_alert")
	elif new_state == State.PUNCH:
		Sfx.play(self, "guard_punch")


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
	return LevelRay.cast(get_world_2d(), eye, player.global_position, exclude).is_empty()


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
		velocity.x = 0.0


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


func _can_walk(dir: int) -> bool:
	if test_move(global_transform, Vector2(dir * 2, 0)):
		return _is_step(Vector2(dir * 2, 0))
	var width := 12.0
	if shape.shape is RectangleShape2D:
		width = shape.shape.size.x
	var ahead := global_transform.translated(Vector2(dir * width, 0))
	return test_move(ahead, Vector2(0, 6))


func _is_step(ahead: Vector2) -> bool:
	var up := Vector2(0.0, -step_height)
	if test_move(global_transform, up):
		return false
	return not test_move(global_transform.translated(up), ahead)


func _try_step_up(delta: float) -> bool:
	if not is_on_floor() or velocity.x == 0.0 or velocity.y < 0.0:
		return false
	var ahead := Vector2(signf(velocity.x) * maxf(absf(velocity.x) * delta, 1.0), 0.0)
	if not test_move(global_transform, ahead) or not _is_step(ahead):
		return false
	position.y -= step_height
	return true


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


func _check_thrown_hands() -> void:
	var seen := {}
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		seen[hand] = true
		var from: Vector2 = hand_last_position.get(hand, hand.global_position)
		var to: Vector2 = hand.global_position
		hand_last_position[hand] = to
		if hand.is_going_home():
			continue
		var hand_velocity: Vector2 = hand.linear_velocity
		if hand_velocity.length() < HAND_KILL_SPEED:
			continue
		if _path_hits_us(from, to, Hand.RADIUS):
			hand.linear_velocity = Vector2(-hand_velocity.x * 0.4, -absf(hand_velocity.y) * 0.3 - 60.0)
			_defeat(hand_velocity.normalized())
			KidQuip.maybe_say(hand, "guard")
			return
	for hand in hand_last_position.keys():
		if not seen.has(hand):
			hand_last_position.erase(hand)


func _path_hits_us(from: Vector2, to: Vector2, radius: float) -> bool:
	var box := Rect2(global_position + HAND_HIT_OFFSET - HAND_HIT_SIZE / 2, HAND_HIT_SIZE).grow(radius)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))
	for i in steps + 1:
		if box.has_point(from.lerp(to, float(i) / steps)):
			return true
	return false


func _stomped() -> void:
	var away := signf(global_position.x - player.global_position.x)
	if away == 0.0:
		away = -facing
	_defeat(Vector2(away, 0.2).normalized())

func hit_with_shockwave(dir: float) -> void:
	if state == State.DEAD:
		return
	_set_state(State.DEAD)
	_defeat.call_deferred(Vector2(dir, -0.3).normalized())


func _defeat(knock: Vector2) -> void:
	_set_state(State.DEAD)
	velocity = Vector2.ZERO
	shape.set_deferred("disabled", true)
	var side := signf(knock.x)
	if knock.x == 0.0:
		side = -facing
	_launch_piece(body_poly,  Vector2(12, 12), knock * 200.0 + Vector2(0, -150),           side * 14.0)
	_launch_piece(hat,        Vector2(12, 5),  knock * 140.0 + Vector2(side * 30.0, -280), side * 22.0)
	_launch_piece(front_fist, Vector2(3, 3),   knock * 260.0 + Vector2(side * 40.0, -220), side * 30.0)
	_launch_piece(back_fist,  Vector2(3, 3),   knock * 170.0 + Vector2(-side * 50.0, -240), -side * 30.0)
	visual.hide()
	Sfx.play(self, "guard_ko")
	Sfx.play(self, "guard_oof")
	HitStop.start(get_tree(), HIT_STOP_TIME)


func _launch_piece(part: Polygon2D, size: Vector2, launch: Vector2, spin: float) -> void:
	var piece := RigidBody2D.new()
	piece.collision_layer = 0
	piece.collision_mask = 1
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
	look.scale = Vector2(facing, 1)
	piece.add_child(look)

	get_parent().add_child(piece)
	piece.global_position = part.global_position
	piece.linear_velocity = launch
	piece.angular_velocity = spin
	debris.append(piece)
	_flash_then_fade(piece, look)


func _flash_then_fade(piece: Node2D, look: Polygon2D) -> void:
	var color := look.color
	look.color = Color.WHITE
	var tween := piece.create_tween()
	tween.tween_property(look, "color", color, 0.12)
	tween.tween_interval(DEBRIS_LIFETIME)
	tween.tween_property(piece, "modulate:a", 0.0, 0.3)
	tween.tween_callback(piece.queue_free)


func _process(delta: float) -> void:
	if state == State.DEAD:
		return
	bob_time += delta * 5.0
	visual.scale = Vector2(facing, 1)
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
			hat_tilt = -0.35
			hat_pos += Vector2(0, -2)
		State.CHASE:
			front += Vector2(-2, 0)
			back += Vector2(-2, 0)
		State.WINDUP:
			hat_tilt = 0.3
			front = front_home + Vector2(-5, -1)
		State.PUNCH:
			front = front_home + Vector2(8, -1)
		State.RECOVER:
			front = front_home + Vector2(2, 0)
	hat.rotation = hat_tilt
	hat.position = hat_pos
	front_fist.position = front_fist.position.lerp(front, 1.0 - exp(-30.0 * delta)).round()
	back_fist.position = back_fist.position.lerp(back, 1.0 - exp(-20.0 * delta)).round()


func _type_at_desk(delta: float) -> void:
	type_time += delta
	hat.rotation = 0.0
	hat.position = hat_home
	var front := Vector2(7, 1)
	var back := Vector2(-8, 1)
	if fmod(type_time, 2.5) < 2.0:
		if int(type_time * type_speed) % 2 == 0:
			front.y -= 2
		else:
			back.y -= 2
	front_fist.position = front
	back_fist.position = back
