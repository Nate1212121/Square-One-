class_name HandAim
extends Node2D

@export var reverse_aim := true
@export var max_aim_time := 6.0
@export var slow_motion := 0.15
@export var windup_time := 0.25
@export var windup_lean := 0.15
@export var windup_raise := 6.0
@export var dot_count := 16
@export var dot_spacing := 0.05
@export var dot_color := Color(1, 1, 1, 0.8)
@export var press_ring_radius := 6.0
@export var press_ring_color := Color(1, 1, 1, 0.35)
@export var charge_sound: AudioStream = preload("res://assets/sound effects/dashcharge.wav")

var aiming := false
var aim_time := 0.0
var aiming_in_air := false
var screen_to_world := Transform2D()
var press_point := Vector2.ZERO
var press_screen := Vector2.ZERO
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
		stop_aiming()

	if aiming:
		var real_delta := delta / maxf(Engine.time_scale, 0.001)
		aim_time += real_delta
		aiming_in_air = not player.is_on_floor()
		wind_up()
		aim_camera.follow(aim_time, aim_target(), aiming_in_air, real_delta)
		if not Input.is_action_pressed("throw") or aim_time >= max_aim_time:
			release()

	queue_redraw()


func start_aiming() -> void:
	aiming = true
	aim_time = 0.0
	aiming_in_air = not player.is_on_floor()
	Engine.time_scale = slow_motion
	aim_camera.start()
	screen_to_world = get_viewport().get_canvas_transform().affine_inverse()
	press_screen = get_viewport().get_mouse_position()
	press_point = screen_to_world * press_screen
	charge_player.play()


func stop_aiming() -> void:
	aiming = false
	Engine.time_scale = 1.0
	charge_player.stop()
	for fist in thrower.fists:
		fist.offset = Vector2.ZERO
	thrower.lean(0.0)
	aim_camera.stop()


func release() -> void:
	var target := aim_target()
	var fist := thrower.pick_fist(target)
	var start := thrower.throw_start(fist) if fist else Vector2.ZERO
	stop_aiming()
	aiming_in_air = false
	thrower.throw_at(target, start)


func aim_target() -> Vector2:
	var drag := screen_to_world * get_viewport().get_mouse_position() - press_point
	if reverse_aim:
		drag = -drag
	return player.global_position + drag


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


func _draw() -> void:
	if not aiming:
		return
	draw_press_ring()
	var target := aim_target()
	var fist := thrower.pick_fist(target)
	if fist == null:
		return

	var start := thrower.throw_start(fist)
	var velocity := thrower.throw_velocity(start, target)
	var world := player.get_world_2d()
	var last := start
	for i in range(1, dot_count + 1):
		var point := Hand.predicted_position(start, velocity, i * dot_spacing)
		if not Hand.path_hit(world, last, point, [player.get_rid()]).is_empty():
			break
		last = point
		var color := dot_color
		color.a *= 1.0 - float(i) / (dot_count + 1)
		draw_rect(Rect2(to_local(point).round() - Vector2.ONE, Vector2(2, 2)), color)


func draw_press_ring() -> void:
	var to_world := get_viewport().get_canvas_transform().affine_inverse()
	var pixel := to_world.get_scale().x
	var center := to_local(to_world * press_screen)
	draw_arc(center, press_ring_radius * pixel, 0.0, TAU, 32, press_ring_color, pixel)


func _process(_delta: float) -> void:
	if aiming:
		queue_redraw()


func _exit_tree() -> void:
	if aiming:
		Engine.time_scale = 1.0
