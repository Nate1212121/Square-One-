class_name Turret
extends StaticBody2D

const WARNING_TIME := 0.4
const TURN_SPEED := 5.0
const ON_TARGET_ANGLE := 0.25
const MUZZLE_DISTANCE := 13.0
const HIT_BOX := Rect2(-7, -18, 14, 18)
const HAND_HIT_SPEED := 60.0
const HAND_TOUCH_MARGIN := 1.0
const HAND_NEAR_MARGIN := 6.0
const STUN_BLINK_TIME := 0.5
const BURST_GAP := 0.15
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")

@export_node_path("Node2D") var lever: NodePath
@export var start_on := true
@export var sight_range := 133.0
@export var lock_on_time := 0.75
@export var fire_interval := 3.0
@export_range(1, 20) var shots_per_burst := 1
@export var bullet_speed := 130.0
@export var stun_time := 6.0

var active := true
var lock_time := 0.0
var cooldown := 0.0
var burst_left := 0
var player: CharacterBody2D
var bullets: Array[Node] = []
var bob_time := 0.0
var stun_left := 0.0
var hand_last := {}
var off_tween: Tween

enum Look { READY, WARNING, OFF }

@onready var barrel_pivot: Node2D = $BarrelPivot
@onready var barrel: Node2D = $BarrelPivot/Barrel
@onready var body: Sprite2D = $Body


func _ready() -> void:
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
		push_warning("%s: lever doesn't point at a Lever." % get_path())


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
	barrel_pivot.rotation = -PI * 0.2
	body.position = Vector2.ZERO
	body.frame = Look.READY
	stun_left = 0.0
	hand_last.clear()
	if off_tween:
		off_tween.kill()
	active = start_on
	var switch := get_node_or_null(lever) as Lever
	if switch and switch.stays_flicked and switch.is_on():
		active = false
	if not active:
		_show_off()


func turn_off() -> void:
	if not active:
		return
	active = false
	stun_left = 0.0
	_show_off()
	Sfx.play(self, "printer_off")


func stun() -> void:
	if not active:
		return
	var was_stunned := stun_left > 0.0
	stun_left = stun_time
	burst_left = 0
	if not was_stunned:
		_show_off()
	modulate = Color(2.5, 2.5, 2.5)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.15)


func _wake_up() -> void:
	stun_left = 0.0
	if off_tween:
		off_tween.kill()
	body.frame = Look.READY
	body.position = Vector2.ZERO
	lock_time = 0.0
	var tween := create_tween()
	tween.tween_property(barrel_pivot, "rotation", -PI * 0.2, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_off() -> void:
	body.frame = Look.OFF
	if off_tween:
		off_tween.kill()
	var tween := create_tween().set_parallel()
	off_tween = tween
	var side := 1.0
	if cos(barrel_pivot.rotation) < 0.0:
		side = -1.0
	tween.tween_property(barrel_pivot, "rotation", PI / 2 - side * 1.2, 0.5) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(body, "position", Vector2(0, -2), 0.08).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(body, "position", Vector2.ZERO, 0.15).set_ease(Tween.EASE_IN)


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
		var player_angle := to_player.rotated(-global_rotation).angle()
		var weight := 1.0 - exp(-TURN_SPEED * delta)
		barrel_pivot.rotation = lerp_angle(barrel_pivot.rotation, player_angle, weight)
		on_target = absf(angle_difference(barrel_pivot.rotation, player_angle)) < ON_TARGET_ANGLE

	cooldown = maxf(cooldown - delta, 0.0)
	if in_range and _sees_player():
		lock_time += delta
	else:
		lock_time = 0.0
		if burst_left > 0:
			burst_left = 0
			cooldown = fire_interval
		return
	if lock_time >= lock_on_time and cooldown <= 0.0 and on_target and _muzzle_clear():
		_fire()
		if burst_left > 0:
			burst_left -= 1
		else:
			burst_left = shots_per_burst - 1
		cooldown = BURST_GAP if burst_left > 0 else fire_interval


func time_to_shot() -> float:
	if lock_time <= 0.0:
		return INF
	return maxf(lock_on_time - lock_time, cooldown)


func _sees_player() -> bool:
	var exclude: Array[RID] = [get_rid(), player.get_rid()]
	return LevelRay.cast(get_world_2d(), barrel_pivot.global_position, player.global_position, exclude).is_empty()


func _muzzle_clear() -> bool:
	return LevelRay.cast(get_world_2d(), barrel_pivot.global_position, _muzzle(), [get_rid()]).is_empty()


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
	barrel.position.x = -2
	create_tween().tween_property(barrel, "position:x", 0.0, 0.15)
	Sfx.play(self, "printer_fire")


func _forget_gone_bullets() -> void:
	var still_flying: Array[Node] = []
	for bullet in bullets:
		if is_instance_valid(bullet):
			still_flying.append(bullet)
	bullets = still_flying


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


func _path_hits_us(from: Vector2, to: Vector2, velocity: Vector2) -> bool:
	var touch_box := HIT_BOX.grow(Hand.RADIUS + HAND_TOUCH_MARGIN)
	var near_box := HIT_BOX.grow(Hand.RADIUS + HAND_NEAR_MARGIN)
	var heading := to_local(to + velocity) - to_local(to)
	var steps := maxi(1, ceili(from.distance_to(to) / 2.0))
	for i in steps + 1:
		var point := to_local(from.lerp(to, float(i) / steps))
		if touch_box.has_point(point):
			return true
		if near_box.has_point(point) and heading.dot(HIT_BOX.get_center() - point) > 0.0:
			return true
	return false


func _process(delta: float) -> void:
	if not active:
		return
	if stun_left > 0.0:
		if stun_left < STUN_BLINK_TIME and int(stun_left * 12.0) % 2 == 0:
			body.frame = Look.READY
		else:
			body.frame = Look.OFF
		return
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
			Sfx.play(self, "printer_chug")
		body.position.y = -1.0 if up else 0.0
	else:
		body.position.y = 0.0
