class_name HandAim
extends Node2D
# Hold left click to aim a kid, let go to throw it at the mouse.
# While aiming: the whole game goes slow-mo, Dad hangs in the air (if he's jumping),
# winds up, and dots show exactly where the kid will fly.

signal aim_started

@export var reverse_aim := true        # slingshot: pull back to throw the opposite way
@export var max_aim_time := 6.0       # real seconds before the kid throws itself
@export var slow_motion := 0.3         # game speed while aiming
@export var hang_fall_speed := 6.0     # mid-air: fall this slowly while aiming
@export var hang_brake := 900.0        # mid-air: upward speed is cancelled this fast
@export var windup_time := 0.25        # seconds to fully wind up
@export var windup_lean := 0.15        # Dad leans back this far...
@export var windup_raise := 6.0        # ...and lifts the kid this many pixels
@export var dot_count := 16
@export var dot_spacing := 0.05        # seconds of flight between dots
@export var dot_color := Color(1, 1, 1, 0.8)
@export var press_ring_radius := 6.0   # the ring where you pressed to start aiming (screen pixels)
@export var press_ring_color := Color(1, 1, 1, 0.35)
@export var charge_sound: AudioStream = preload("res://assets/sound effects/dashcharge.wav")

var aiming := false
var aim_time := 0.0                 # real seconds held (slow-mo doesn't slow this down)
var locked_x := 0.0                 # mid-air: Dad stays at this x while aiming
var aiming_in_air := false
var air_momentum := Vector2.ZERO    # Dad's speed when a mid-air aim started (given back after)
var screen_to_world := Transform2D()   # frozen when aiming starts, so zooming doesn't move the aim
var press_point := Vector2.ZERO        # where the mouse was pressed (world space): the drag is measured from here
var press_screen := Vector2.ZERO       # the same spot on screen (where the press ring is drawn)
var charge_player: AudioStreamPlayer

@onready var thrower: HandThrower = get_parent()
@onready var player: PlayerMovement = thrower.get_parent()
@onready var aim_camera: AimCamera = thrower.get_node("AimCamera")


func _ready() -> void:
	charge_player = AudioStreamPlayer.new()
	charge_player.stream = charge_sound
	charge_player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(charge_player)


func _physics_process(delta: float) -> void:
	if DeathEffect.is_dying(player):
		if aiming:
			stop_aiming()
		return

	if Input.is_action_just_pressed("throw") and thrower.hands_left() > 0 and not player.is_ground_pounding:
		start_aiming()
	if aiming and player.is_ground_pounding:
		stop_aiming()   # a ground pound cancels the throw

	if aiming:
		var real_delta := delta / maxf(Engine.time_scale, 0.001)
		aim_time += real_delta
		hang_in_air(delta)
		hold_still()
		wind_up()
		aim_camera.follow(aim_time, aim_target(), aiming_in_air, real_delta)
		if not Input.is_action_pressed("throw") or aim_time >= max_aim_time:
			release()

	queue_redraw()


func start_aiming() -> void:
	aiming = true
	aim_time = 0.0
	locked_x = player.global_position.x
	aiming_in_air = false
	if not player.is_on_floor():
		start_air_aim()
	Engine.time_scale = slow_motion
	aim_camera.start()
	screen_to_world = get_viewport().get_canvas_transform().affine_inverse()
	press_screen = get_viewport().get_mouse_position()
	press_point = screen_to_world * press_screen
	charge_player.play()
	aim_started.emit()


func stop_aiming() -> void:
	aiming = false
	Engine.time_scale = 1.0
	charge_player.stop()
	for fist in thrower.fists:
		fist.offset = Vector2.ZERO   # undo the wind-up lift
	thrower.lean(0.0)   # and the wind-up lean (a real throw leans again right after, in fling)
	aim_camera.stop()


func release() -> void:
	var target := aim_target()
	var fist := thrower.pick_fist(target)
	var start := thrower.throw_start(fist) if fist else Vector2.ZERO   # measured while the kid is still lifted
	stop_aiming()
	give_back_air_momentum()
	thrower.throw_at(target, start)


# The world point the kid is thrown toward, as the screen looked when aiming started.
# The aim is the drag from where the mouse was pressed (not from Dad), applied to Dad,
# so you can press anywhere. With reverse_aim it's a slingshot: pulling back throws
# the other way (and pulling further throws harder).
func aim_target() -> Vector2:
	var drag := screen_to_world * get_viewport().get_mouse_position() - press_point
	if reverse_aim:
		drag = -drag
	return player.global_position + drag


# Mid-air: almost stop falling (and stop rising) so the throw can be aimed.
# The movement script adds one tick of gravity after this, so subtract it first.
func hang_in_air(delta: float) -> void:
	if player.is_on_floor() or player.is_ground_pounding:
		return
	if player.velocity.y < 0.0:
		player.velocity.y = move_toward(player.velocity.y, 0.0, hang_brake * delta)
	else:
		var next_gravity := player.get_gravity().y * delta
		player.velocity.y = minf(player.velocity.y, hang_fall_speed - next_gravity)


# Mid-air: no sideways movement while aiming (on the ground you can still walk).
func hold_still() -> void:
	if player.is_on_floor():
		locked_x = player.global_position.x
		aiming_in_air = false
		return
	if not aiming_in_air:
		start_air_aim()   # walked off a ledge while aiming
	player.global_position.x = locked_x
	player.velocity.x = 0.0


func start_air_aim() -> void:
	aiming_in_air = true
	air_momentum = player.velocity
	player.velocity.x = 0.0


# After a mid-air throw, Dad keeps the speed he had before aiming.
func give_back_air_momentum() -> void:
	if aiming_in_air and not player.is_on_floor():
		player.velocity = air_momentum
	aiming_in_air = false


# Dad leans back away from the target and lifts the kid he's about to throw.
func wind_up() -> void:
	var target := aim_target()
	var amount := clampf(aim_time / windup_time, 0.0, 1.0)
	var side := 1.0 if target.x >= player.global_position.x else -1.0
	thrower.lean(-side * windup_lean * amount)

	var throwing := thrower.pick_fist(target)
	for fist in thrower.fists:
		if fist == throwing:
			fist.offset = (Vector2(-side, -windup_raise) * amount).round()
		else:
			fist.offset = Vector2.ZERO


# The aim dots. They stop where the kid would first hit something.
func _draw() -> void:
	if not aiming:
		return
	draw_press_ring()
	var target := aim_target()
	var fist := thrower.pick_fist(target)
	if fist == null:
		return   # both kids are out

	var start := thrower.throw_start(fist)
	var velocity := thrower.throw_velocity(start, target)
	var space := player.get_world_2d().direct_space_state
	var last := start
	for i in range(1, dot_count + 1):
		var point := Hand.predicted_position(start, velocity, i * dot_spacing)
		var ray := PhysicsRayQueryParameters2D.create(last, point, HandThrower.WORLD_LAYER, [player.get_rid()])
		if not space.intersect_ray(ray).is_empty():
			break
		last = point
		var color := dot_color
		color.a *= 1.0 - float(i) / (dot_count + 1)   # fade out along the arc
		draw_rect(Rect2(to_local(point).round() - Vector2.ONE, Vector2(2, 2)), color)


# A faint ring where you pressed, so you can see what you're dragging from.
# It stays put on screen (like the drag does) even while the aim camera zooms and slides.
func draw_press_ring() -> void:
	var to_world := get_viewport().get_canvas_transform().affine_inverse()
	var pixel := to_world.get_scale().x   # one screen pixel in world units
	var center := to_local(to_world * press_screen)
	draw_arc(center, press_ring_radius * pixel, 0.0, TAU, 32, press_ring_color, pixel)


# Redraw every frame too (not just every physics tick) so the ring stays steady while the camera moves.
func _process(_delta: float) -> void:
	if aiming:
		queue_redraw()


func _exit_tree() -> void:
	if aiming:
		Engine.time_scale = 1.0   # e.g. the scene reloads mid-aim: don't stay in slow-mo
