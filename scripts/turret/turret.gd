class_name Turret
extends StaticBody2D
# Security turret with a tiny operator in a glass cage. Aims at the player and
# fires slow shots. Only its lever (the "Lever" setting) can switch it off.

signal fired
signal turned_off

const WARNING_TIME := 0.4          # light blinks this long before each shot
const TURN_SPEED := 5.0            # how fast the barrel swings toward the player
const CAGE_BLIND_SPOT := PI * 0.3  # the barrel can't point this close to straight up (the cage is there)
const ON_TARGET_ANGLE := 0.25      # only fires when the barrel is this close to the player's direction
const MUZZLE_DISTANCE := 13.0      # shots come out this far along the barrel

@export_node_path("Node2D") var lever: NodePath   # the lever that switches this turret off
@export var start_on := true
@export var sight_range := 220.0   # only shoots at a player this close
@export var fire_interval := 1.6   # seconds between shots
@export var bullet_speed := 130.0

var active := true
var reload := 0.0   # counts down to the next shot
var player: CharacterBody2D
var bullets: Array[Node] = []
var operator_home := Vector2.ZERO
var bob_time := 0.0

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
	active = start_on
	if not active:
		_show_off()


# Called when our lever is flipped.
func turn_off() -> void:
	if not active:
		return
	active = false
	_show_off()
	turned_off.emit()


func _show_off() -> void:
	light.color = Color(0.15, 0.15, 0.18)
	var tween := create_tween().set_parallel()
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
		barrel_pivot.rotation = lerp_angle(barrel_pivot.rotation, _aim_angle(player_angle), weight)
		on_target = absf(angle_difference(barrel_pivot.rotation, player_angle)) < ON_TARGET_ANGLE

	reload -= delta
	if reload <= 0.0:
		if in_range and on_target and _clear_shot():
			_fire()
			reload = fire_interval
		else:
			reload = 0.0   # ready: fire as soon as there's a shot


# Where the barrel can point to aim at `player_angle`: only into the half facing
# away from the mount, and not through the cage straight above.
func _aim_angle(player_angle: float) -> float:
	var angle := player_angle
	if angle > 0.0:
		# Below our horizon: aim flat along the floor instead.
		if angle < PI / 2:
			angle = 0.0
		else:
			angle = -PI
	var straight_up := -PI / 2
	if absf(angle - straight_up) < CAGE_BLIND_SPOT:
		# Inside the blind spot: stop at its nearest edge.
		if angle > straight_up:
			angle = straight_up + CAGE_BLIND_SPOT
		else:
			angle = straight_up - CAGE_BLIND_SPOT
	return angle


# Nothing solid between the barrel and the player?
func _clear_shot() -> bool:
	var query := PhysicsRayQueryParameters2D.create(_muzzle(), player.global_position, 1, [get_rid(), player.get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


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


# Look ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not active:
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
