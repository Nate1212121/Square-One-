class_name HandAim
extends Node2D
# Hold left click to aim a kid, let go to throw it at the mouse.
# While aiming: the whole game goes slow-mo (Dad included: he keeps running, jumping and
# falling, just slower), Dad winds up, and dots show exactly where the kid will fly.

signal aim_started

@export var reverse_aim := true        # slingshot: pull back to throw the opposite way
@export var max_aim_time := 6.0       # real seconds before the kid throws itself
@export var slow_motion := 0.15        # game speed while aiming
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
var aiming_in_air := false          # the aim camera steadies its shake while this is true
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
	aiming_in_air = false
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


# The aim dots. They stop where the kid would first hit something. One-way platforms only
# stop them where the kid would come down onto one: kids fly up through platforms (like Dad
# jumps through them), so the dots carry on through too.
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
	var world := player.get_world_2d()
	var last := start
	for i in range(1, dot_count + 1):
		var point := Hand.predicted_position(start, velocity, i * dot_spacing)
		if not Hand.path_hit(world, last, point, [player.get_rid()]).is_empty():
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
