extends StaticBody2D
## Security turret, run by a tiny operator sitting in a glass cage on top.
##
## The barrel tracks the player. When it has a clear shot it blinks its light as
## a warning, then fires a slow shot that kills on touch. The turret and its cage
## are solid: thrown fists bounce off the glass, so the only way to stop it is its
## lever: pick one in the "Lever" setting (Inspector). A thin wire is drawn from
## the turret to its lever. Without a lever, the turret can't be switched off.
##
## Sits on the floor by default; rotate the node to mount it on a wall or ceiling
## (it only aims into the half facing away from what it's mounted on).
## Dying resets the room: turrets come back on.

signal fired
signal turned_off

const Bullet := preload("res://scripts/turret_bullet.gd")

@export_node_path("Node2D") var lever: NodePath   # the lever that switches this turret off
@export var start_on := true
@export var sight_range := 220.0       # only shoots at a player this close...
@export var needs_clear_shot := true   # ...and with nothing solid in between
@export var fire_interval := 1.6       # seconds between shots
@export var warning_time := 0.4        # light blinks this long before each shot
@export var bullet_speed := 130.0
@export var turn_speed := 5.0          # how fast the barrel swings toward the player

var active := true
var reload := 0.0          # counts down to the next shot
var player: CharacterBody2D
var bullets: Array[Node] = []
var operator_home := Vector2.ZERO
var bob_time := 0.0

@onready var barrel_pivot: Node2D = $BarrelPivot
@onready var light: Polygon2D = $Light
@onready var operator: Polygon2D = $Operator
@onready var light_color := light.color
@onready var operator_color := operator.color


func _ready() -> void:
	add_to_group("turrets")
	operator_home = operator.position
	var switch := get_node_or_null(lever)
	if switch and switch.has_signal("flipped"):
		switch.connect("flipped", turn_off)
	elif not lever.is_empty():
		push_warning("%s: its Lever setting doesn't point at a lever, so it can't be switched off." % get_path())
	var room := _my_room()
	if room:
		if not room.has_signal("reset"):
			room.add_user_signal("reset")   # still works if room.gd is an old copy without it
		room.connect("reset", reset)
	reset()


func reset() -> void:
	for b in bullets:
		if is_instance_valid(b):
			b.queue_free()
	bullets.clear()
	reload = fire_interval
	barrel_pivot.rotation = -PI * 0.2   # up and to the right, clear of the cage
	operator.position = operator_home
	operator.color = operator_color
	light.color = light_color
	active = start_on
	if not active:
		_show_off()


## Called when our lever is flipped.
func turn_off() -> void:
	if not active:
		return
	active = false
	_show_off()
	turned_off.emit()


func _show_off() -> void:
	light.color = Color(0.15, 0.15, 0.18)
	var t := create_tween().set_parallel()
	# barrel droops toward the floor on whichever side it was pointing
	var side := -1.0 if cos(barrel_pivot.rotation) < 0.0 else 1.0
	t.tween_property(barrel_pivot, "rotation", PI / 2 - side * 1.2, 0.5) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	# the operator gives a startled hop, then slumps and goes grey
	t.tween_property(operator, "position", operator_home + Vector2(0, -3), 0.12).set_ease(Tween.EASE_OUT)
	t.chain().tween_property(operator, "position", operator_home + Vector2(0, 1), 0.2).set_ease(Tween.EASE_IN)
	t.tween_property(operator, "color", operator_color.darkened(0.55), 0.3)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return

	var to_player := player.global_position - barrel_pivot.global_position
	var in_range := to_player.length() <= sight_range and not player.has_meta("dying")
	var on_target := false
	if in_range:
		# Aim, in our own (possibly rotated) frame, only into the half facing away from the mount
		var local_angle := to_player.rotated(-global_rotation).angle()
		if local_angle > 0.0:   # below our horizon: aim along the floor instead
			local_angle = 0.0 if local_angle < PI / 2 else -PI
		# The glass cage is straight above: the barrel can't point through it,
		# so right above the turret is a blind spot
		var cage_edge := PI * 0.3   # half-width of the blind cone, from straight up
		if absf(local_angle + PI / 2) < cage_edge:
			local_angle = -PI / 2 + (cage_edge if local_angle > -PI / 2 else -cage_edge)
		barrel_pivot.rotation = lerp_angle(barrel_pivot.rotation, local_angle, 1.0 - exp(-turn_speed * delta))
		# Only shoot when the barrel really points at the player (not stuck at the blind spot's edge)
		var true_angle := to_player.rotated(-global_rotation).angle()
		on_target = absf(angle_difference(barrel_pivot.rotation, true_angle)) < 0.25

	reload -= delta
	if reload <= 0.0:
		if in_range and on_target and (not needs_clear_shot or _clear_shot()):
			_fire()
			reload = fire_interval
		else:
			reload = 0.0   # ready: fire as soon as there's a shot


func _process(delta: float) -> void:
	if not active:
		return
	# Warning: the light blinks white just before a shot; the operator bounces
	var warning := reload < warning_time and reload > 0.0 and player != null and not player.has_meta("dying")
	light.color = Color.WHITE if warning and int(reload * 20.0) % 2 == 0 else light_color
	bob_time += delta * (14.0 if warning else 4.0)
	operator.position = operator_home + Vector2(0, -1 if sin(bob_time) > 0.6 else 0)


## Where shots come out: the end of the barrel.
func _muzzle() -> Vector2:
	return barrel_pivot.global_position + Vector2.RIGHT.rotated(barrel_pivot.global_rotation) * 13.0


func _clear_shot() -> bool:
	var query := PhysicsRayQueryParameters2D.create(_muzzle(), player.global_position, 1, [get_rid(), player.get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _fire() -> void:
	var b := Bullet.new()
	b.player = player
	b.ignore = [get_rid()]
	b.velocity = Vector2.RIGHT.rotated(barrel_pivot.global_rotation) * bullet_speed
	get_parent().add_child(b)
	b.global_position = _muzzle()
	bullets.append(b)
	bullets = bullets.filter(func(x): return is_instance_valid(x))
	# recoil: barrel kicks back a pixel
	var barrel := barrel_pivot.get_node("Barrel") as Node2D
	barrel.position.x = -2
	create_tween().tween_property(barrel, "position:x", 0.0, 0.15)
	fired.emit()


func _my_room() -> Node2D:
	var n := get_parent()
	while n != null and not n.has_method("get_world_rect"):
		n = n.get_parent()
	return n as Node2D
