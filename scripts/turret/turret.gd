class_name Turret
extends StaticBody2D
# Security turret with a tiny operator in a glass cage. Aims at the player in
# any direction (all the way around) when they come close, and fires slow shots. Only its lever (the "Lever" setting) can switch it off.
# A thrown fist that hits it hard enough knocks it out for a few seconds (stun_time).

signal fired
signal turned_off

const WARNING_TIME := 0.4          # light blinks this long before each shot
const TURN_SPEED := 5.0            # how fast the barrel swings toward the player
const ON_TARGET_ANGLE := 0.25      # only fires when the barrel is this close to the player's direction
const MUZZLE_DISTANCE := 13.0      # shots come out this far along the barrel
const HIT_BOX := Rect2(-7, -18, 14, 18)   # base + glass cage, in our own frame
const HAND_HIT_SPEED := 60.0       # thrown fists slower than this just bump off
const STUN_BLINK_TIME := 0.5       # the light blinks red this long before it wakes up
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

@export_node_path("Node2D") var lever: NodePath   # the lever that switches this turret off
@export var start_on := true
@export var sight_range := 133.0   # only shoots at a player this close (133 = a third of a room's width)
@export var fire_interval := 1.6   # seconds between shots
@export var bullet_speed := 130.0
@export var stun_time := 3.0       # seconds a thrown fist knocks it out for

var active := true
var reload := 0.0   # counts down to the next shot
var player: CharacterBody2D
var bullets: Array[Node] = []
var operator_home := Vector2.ZERO
var bob_time := 0.0
var stun_left := 0.0               # > 0: knocked out by a fist, counting down
var hand_last := {}                # thrown hand -> [position, speed] last frame
var off_tween: Tween

@onready var barrel_pivot: Node2D = $BarrelPivot
@onready var barrel: Node2D = $BarrelPivot/Barrel
@onready var light: Polygon2D = $Light
@onready var operator: Polygon2D = $Operator
@onready var light_color := light.color
@onready var operator_color := operator.color


func _ready() -> void:
	add_to_group("turrets")
	operator_home = operator.position
	_connect_lever()
	var room := _my_room()
	if room:
		room.reset.connect(reset)
	reset()


func _connect_lever() -> void:
	var switch := get_node_or_null(lever) as Lever
	if switch:
		switch.flipped.connect(turn_off)
	elif not lever.is_empty():
		push_warning("%s: its Lever setting doesn't point at a lever, so it can't be switched off." % get_path())


# The Room we were placed in (null if we're not inside one).
func _my_room() -> Room:
	var node := get_parent()
	while node != null and not (node is Room):
		node = node.get_parent()
	return node as Room


func reset() -> void:
	for bullet in bullets:
		if is_instance_valid(bullet):
			bullet.queue_free()
	bullets.clear()
	reload = fire_interval
	barrel_pivot.rotation = -PI * 0.2   # up and to the right, clear of the cage
	operator.position = operator_home
	operator.color = operator_color
	light.color = light_color
	stun_left = 0.0
	hand_last.clear()
	if off_tween:
		off_tween.kill()
	active = start_on
	if not active:
		_show_off()


# Called when our lever is flipped.
func turn_off() -> void:
	if not active:
		return
	active = false
	stun_left = 0.0
	_show_off()
	turned_off.emit()


# Knocked out by a thrown fist: goes limp like it's switched off, then wakes up.
# Another hit while knocked out starts the count again.
func stun() -> void:
	if not active:
		return
	var was_stunned := stun_left > 0.0
	stun_left = stun_time
	if not was_stunned:
		_show_off()
	# Flash white on the hit
	modulate = Color(2.5, 2.5, 2.5)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.15)


func _wake_up() -> void:
	stun_left = 0.0
	if off_tween:
		off_tween.kill()
	light.color = light_color
	operator.color = operator_color
	operator.position = operator_home
	reload = fire_interval   # a moment to get away before the first shot
	# Barrel swings back up (it aims at the player again from here)
	var tween := create_tween()
	tween.tween_property(barrel_pivot, "rotation", -PI * 0.2, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_off() -> void:
	light.color = Color(0.15, 0.15, 0.18)
	if off_tween:
		off_tween.kill()
	var tween := create_tween().set_parallel()
	off_tween = tween
	# The barrel droops toward the floor on whichever side it was pointing.
	var side := 1.0
	if cos(barrel_pivot.rotation) < 0.0:
		side = -1.0
	tween.tween_property(barrel_pivot, "rotation", PI / 2 - side * 1.2, 0.5) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	# The operator hops in surprise, then slumps and goes grey.
	tween.tween_property(operator, "position", operator_home + Vector2(0, -3), 0.12).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(operator, "position", operator_home + Vector2(0, 1), 0.2).set_ease(Tween.EASE_IN)
	tween.tween_property(operator, "color", operator_color.darkened(0.55), 0.3)


# Aiming and shooting ---------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not active:
		return
	_check_thrown_hands()
	if stun_left > 0.0:
		stun_left -= delta
		if stun_left <= 0.0:
			_wake_up()
		return
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return

	var to_player := player.global_position - barrel_pivot.global_position
	var in_range := to_player.length() <= sight_range and not DeathEffect.is_dying(player)
	var on_target := false
	if in_range:
		# Angles are in our own frame, since the turret may be rotated onto a wall.
		var player_angle := to_player.rotated(-global_rotation).angle()
		var weight := 1.0 - exp(-TURN_SPEED * delta)
		barrel_pivot.rotation = lerp_angle(barrel_pivot.rotation, player_angle, weight)
		on_target = absf(angle_difference(barrel_pivot.rotation, player_angle)) < ON_TARGET_ANGLE

	reload -= delta
	if reload <= 0.0:
		if in_range and on_target and _clear_shot():
			_fire()
			reload = fire_interval
		else:
			reload = 0.0   # ready: fire as soon as there's a shot


# Nothing solid between the turret and the player? (Shots go through one-way
# platforms, so those don't count.) Checked from the turret's middle, not the
# muzzle: aiming down, the muzzle can poke into the floor, and rays ignore
# whatever they start inside of.
func _clear_shot() -> bool:
	var exclude: Array[RID] = [get_rid(), player.get_rid()]
	return LevelRay.cast(get_world_2d(), barrel_pivot.global_position, player.global_position, exclude).is_empty()


# Where shots come out: the end of the barrel.
func _muzzle() -> Vector2:
	return barrel_pivot.global_position + Vector2.RIGHT.rotated(barrel_pivot.global_rotation) * MUZZLE_DISTANCE


func _fire() -> void:
	var bullet := TurretBullet.new()
	bullet.player = player
	bullet.ignore = [get_rid()]
	bullet.velocity = Vector2.RIGHT.rotated(barrel_pivot.global_rotation) * bullet_speed
	get_parent().add_child(bullet)
	bullet.global_position = _muzzle()
	bullets.append(bullet)
	_forget_gone_bullets()
	# Recoil: the barrel kicks back a bit.
	barrel.position.x = -2
	create_tween().tween_property(barrel, "position:x", 0.0, 0.15)
	fired.emit()


func _forget_gone_bullets() -> void:
	var still_flying: Array[Node] = []
	for bullet in bullets:
		if is_instance_valid(bullet):
			still_flying.append(bullet)
	bullets = still_flying


# Thrown fists ----------------------------------------------------------------

# A thrown fist flying into us fast enough stuns us. Fists bounce off us (we're
# solid), so the speed it had the frame before counts too, and the whole path
# since then is checked so fast ones can't skip past.
func _check_thrown_hands() -> void:
	var seen := {}
	var hit := false
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		seen[hand] = true
		var last: Array = hand_last.get(hand, [hand.global_position, 0.0])
		var speed := hand.linear_velocity.length()
		hand_last[hand] = [hand.global_position, speed]
		if hand.is_going_home() or hit:
			continue
		if maxf(speed, last[1]) >= HAND_HIT_SPEED and _path_hits_us(last[0], hand.global_position):
			hit = true
	for hand in hand_last.keys():
		if not seen.has(hand):
			hand_last.erase(hand)
	if hit:
		stun()


func _path_hits_us(from: Vector2, to: Vector2) -> bool:
	var box := HIT_BOX.grow(Hand.RADIUS + 1.0)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))   # a check every 2 pixels
	for i in steps + 1:
		if box.has_point(to_local(from.lerp(to, float(i) / steps))):
			return true
	return false


# Look ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active:
		return
	if stun_left > 0.0:
		# About to wake up: the light blinks red
		if stun_left < STUN_BLINK_TIME and int(stun_left * 12.0) % 2 == 0:
			light.color = light_color
		else:
			light.color = Color(0.15, 0.15, 0.18)
		return
	# Just before a shot the light blinks white and the operator bounces faster.
	var warning := reload < WARNING_TIME and reload > 0.0 and player != null and not DeathEffect.is_dying(player)
	if warning and int(reload * 20.0) % 2 == 0:
		light.color = Color.WHITE
	else:
		light.color = light_color
	if warning:
		bob_time += delta * 14.0
	else:
		bob_time += delta * 4.0
	if sin(bob_time) > 0.6:
		operator.position = operator_home + Vector2(0, -1)
	else:
		operator.position = operator_home
