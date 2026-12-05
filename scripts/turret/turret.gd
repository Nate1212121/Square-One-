class_name Turret
extends StaticBody2D
# An office printer that shoots crumpled paper balls: its output chute swivels to aim at
# the player, and its status light blinks white just before each shot. Only its lever
# (the "Lever" setting) can switch it off. (Still called Turret in the code and scenes.)
# A thrown fist that hits it hard enough knocks it out for a few seconds (stun_time).

signal fired
signal turned_off

const WARNING_TIME := 0.4          # light blinks this long before each shot
const TURN_SPEED := 5.0            # how fast the barrel swings toward the player
const ON_TARGET_ANGLE := 0.25      # only fires when the barrel is this close to the player's direction
const MUZZLE_DISTANCE := 13.0      # shots come out this far along the barrel
const HIT_BOX := Rect2(-7, -18, 14, 18)   # base + glass cage, in our own frame
const HAND_HIT_SPEED := 60.0       # thrown fists slower than this just bump off
const HAND_TOUCH_MARGIN := 1.0     # a fist this close to HIT_BOX (past its own edge) is touching us: always a hit
const HAND_NEAR_MARGIN := 6.0      # a fist this close is a near miss: still a hit if it's flying toward us
const STUN_BLINK_TIME := 0.5       # the light blinks red this long before it wakes up
const BURST_GAP := 0.15            # seconds between the shots of one burst
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

@export_node_path("Node2D") var lever: NodePath   # the lever that switches this turret off
@export var start_on := true
@export var sight_range := 133.0   # only shoots at a player this close (133 = a third of a room's width)
@export var lock_on_time := 0.75   # seconds it has to see the player before its first shot
@export var fire_interval := 3.0   # seconds between bursts while it keeps seeing them (from a burst's last shot)
@export_range(1, 20) var shots_per_burst := 1   # shots it fires each time, BURST_GAP seconds apart
@export var bullet_speed := 130.0
@export var stun_time := 6.0       # seconds a thrown fist knocks it out for

var active := true
var lock_time := 0.0   # how long it has seen the player without a break (0 = not locked on)
var cooldown := 0.0    # counts down after each shot; the next one waits for it
var burst_left := 0    # shots still to come in the burst it's firing (0 = not mid-burst)
var player: CharacterBody2D
var bullets: Array[Node] = []
var bob_time := 0.0
var stun_left := 0.0               # > 0: knocked out by a fist, counting down
var hand_last := {}                # thrown hand -> [position, speed] last frame
var off_tween: Tween

enum Look { READY, WARNING, OFF }   # the frames of printer.png: its status light red, white, dark

@onready var barrel_pivot: Node2D = $BarrelPivot
@onready var barrel: Node2D = $BarrelPivot/Barrel
@onready var body: Sprite2D = $Body


func _ready() -> void:
	add_to_group("turrets")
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
	lock_time = 0.0
	cooldown = 0.0
	burst_left = 0
	barrel_pivot.rotation = -PI * 0.2   # up and to the right, clear of the feeder on top
	body.position = Vector2.ZERO
	body.frame = Look.READY
	stun_left = 0.0
	hand_last.clear()
	if off_tween:
		off_tween.kill()
	active = start_on
	var switch := get_node_or_null(lever) as Lever
	if switch and switch.stays_flicked and switch.is_on():
		active = false   # its lever stayed flicked through the reset
	if not active:
		_show_off()


# Called when our lever is flipped.
func turn_off() -> void:
	if not active:
		return
	active = false
	stun_left = 0.0
	_show_off()
	Sfx.play(self, "printer_off")
	turned_off.emit()


# Knocked out by a thrown fist: goes limp like it's switched off, then wakes up.
# Another hit while knocked out starts the count again.
func stun() -> void:
	if not active:
		return
	var was_stunned := stun_left > 0.0
	stun_left = stun_time
	burst_left = 0   # a knockout cuts a burst short
	if not was_stunned:
		_show_off()
	# Flash white on the hit
	modulate = Color(2.5, 2.5, 2.5)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.15)


func _wake_up() -> void:
	stun_left = 0.0
	if off_tween:
		off_tween.kill()
	body.frame = Look.READY
	body.position = Vector2.ZERO
	lock_time = 0.0   # has to lock on again before it shoots
	# Barrel swings back up (it aims at the player again from here)
	var tween := create_tween()
	tween.tween_property(barrel_pivot, "rotation", -PI * 0.2, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_off() -> void:
	body.frame = Look.OFF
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
	# The printer gives a last jolt as it powers down.
	tween.tween_property(body, "position", Vector2(0, -2), 0.08).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(body, "position", Vector2.ZERO, 0.15).set_ease(Tween.EASE_IN)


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

	cooldown = maxf(cooldown - delta, 0.0)
	# Locked on while it can see the player. Losing sight starts the lock-on over.
	if in_range and _sees_player():
		lock_time += delta
	else:
		lock_time = 0.0
		if burst_left > 0:
			# Lost sight mid-burst: the rest of the burst is dropped, and the wait
			# for the next one starts now.
			burst_left = 0
			cooldown = fire_interval
		return
	if lock_time >= lock_on_time and cooldown <= 0.0 and on_target and _muzzle_clear():
		_fire()
		if burst_left > 0:
			burst_left -= 1   # a follow-up shot in the burst
		else:
			burst_left = shots_per_burst - 1   # first shot of a new burst
		cooldown = BURST_GAP if burst_left > 0 else fire_interval


# Seconds until the next shot if it keeps seeing the player (INF if it isn't locked on).
func time_to_shot() -> float:
	if lock_time <= 0.0:
		return INF
	return maxf(lock_on_time - lock_time, cooldown)


# Nothing solid between the turret's middle and the player? (Shots go through
# one-way platforms, so those don't count.)
func _sees_player() -> bool:
	var exclude: Array[RID] = [get_rid(), player.get_rid()]
	return LevelRay.cast(get_world_2d(), barrel_pivot.global_position, player.global_position, exclude).is_empty()


# Is the end of the barrel out in the open? Aimed into a wall or floor the muzzle pokes
# inside it, and a shot from there would come out the other side. Checked from the
# turret's middle out to the muzzle, since rays ignore whatever they start inside of.
func _muzzle_clear() -> bool:
	return LevelRay.cast(get_world_2d(), barrel_pivot.global_position, _muzzle(), [get_rid()]).is_empty()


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
	Sfx.play(self, "printer_fire")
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
		if maxf(speed, last[1]) >= HAND_HIT_SPEED \
				and _path_hits_us(last[0], hand.global_position, hand.linear_velocity):
			hit = true
	for hand in hand_last.keys():
		if not seen.has(hand):
			hand_last.erase(hand)
	if hit:
		stun()


# Touching us counts from any direction. A near miss only counts while the fist is
# heading toward our middle, so a fist thrown away from a printer Dad stands next to
# (it starts out inside the near-miss box) doesn't knock it out.
func _path_hits_us(from: Vector2, to: Vector2, velocity: Vector2) -> bool:
	var touch_box := HIT_BOX.grow(Hand.RADIUS + HAND_TOUCH_MARGIN)
	var near_box := HIT_BOX.grow(Hand.RADIUS + HAND_NEAR_MARGIN)
	var heading := to_local(to + velocity) - to_local(to)   # in our own frame (we may be on a wall)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))   # a check every 2 pixels
	for i in steps + 1:
		var point := to_local(from.lerp(to, float(i) / steps))
		if touch_box.has_point(point):
			return true
		if near_box.has_point(point) and heading.dot(HIT_BOX.get_center() - point) > 0.0:
			return true
	return false


# Look ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active:
		return
	if stun_left > 0.0:
		# About to wake up: the light blinks
		if stun_left < STUN_BLINK_TIME and int(stun_left * 12.0) % 2 == 0:
			body.frame = Look.READY
		else:
			body.frame = Look.OFF
		return
	# Just before a burst the light blinks white and the printer chugs, getting ready.
	# (Not again between the shots of a burst.)
	var wait := time_to_shot()
	var warning := burst_left == 0 and wait < WARNING_TIME and wait > 0.0 \
			and player != null and not DeathEffect.is_dying(player)
	if warning and int(wait * 20.0) % 2 == 0:
		body.frame = Look.WARNING
	else:
		body.frame = Look.READY
	if warning:
		bob_time += delta * 30.0
		var up := sin(bob_time) > 0.0
		if up and body.position.y == 0.0 and player.global_position.distance_to(global_position) <= sight_range:
			Sfx.play(self, "printer_chug")   # each chug up (not the blink when its room starts up)
		body.position.y = -1.0 if up else 0.0
	else:
		body.position.y = 0.0
