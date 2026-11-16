extends Node2D
## Throw and recall the player's hands (the baby slimes).
##
## Setup: add a Node2D as a child of the Player, name it HandThrower, attach this script.
## Controls: hold "throw" (left mouse) to aim, release to throw toward the mouse.
##           press "recall" (right mouse) to call every thrown hand back.
## While aiming: a charge sound plays, the whole game slows down (enemies too), and in
## mid-air you can't move sideways and almost stop falling, so you can aim carefully.
## The slime leans back and lifts the hand, then flings forward on release. The screen
## edges darken and the camera slowly zooms in the longer you hold.
## Hold too long (aim_max_time, real seconds) and the hand throws itself.
## Thrown hands are real physics bodies: they arc, bounce off walls, land, roll and
## stay where they stop until you recall them.
##
## The movement script keeps moving the fists as usual. While a hand is out, its fist
## on the body is just hidden, so this script never has to touch playerMovement.gd.

signal aim_started    ## Started holding throw (with a hand available).
signal hand_thrown    ## A hand left the player.
signal hand_returned  ## A recalled hand got back to the player.

const DEFAULT_CHARGE_SOUND := "res://assets/sound effects/dashcharge.wav"
const DEFAULT_THROW_SOUND := "res://assets/sound effects/throw.wav"

@export var left_fist_path := NodePath("../LeftFist")
@export var right_fist_path := NodePath("../RightFist")

@export_group("Throw")
@export var aim_strength := 3.0        # throw speed per pixel of mouse distance (cursor farther away = harder throw)
@export var min_throw_speed := 80.0    # pixels/second
@export var max_throw_speed := 480.0   # pixels/second
@export var spin := 18.0               # radians/second of spin on release, so the hand tumbles and rolls

@export_group("Aiming")
@export var aim_max_time := 6.0          # real seconds you can hold the aim before the hand throws itself
@export var aim_time_scale := 0.3        # game speed while aiming (1 = normal, 0.3 = slow motion for everything)
@export var aim_hang_fall_speed := 6.0   # aiming in mid-air: fall this slowly (pixels/second; 0 = freeze in place)
@export var aim_hang_brake := 900.0      # aiming while rising: upward speed is cancelled this fast (pixels/second^2)
@export var air_shake_scale := 0.2       # charging in mid-air: screen shake is this strong (0.2 = 80% less)

@export_group("Throw Animation")
@export var windup_time := 0.25          # real seconds to fully wind up after you start aiming
@export var windup_lean := 0.15          # how far the body leans back while winding up (radians of slant)
@export var windup_raise := 6.0          # how high the throwing hand lifts over the shoulder while winding up (pixels)
@export var fling_lean := 0.25           # how far the body leans into the throw on release
@export var fling_hold := 0.08           # seconds the body holds the fling pose
@export var fling_time := 0.35           # then seconds to wobble back to straight

@export_group("Sounds")
@export var charge_sound: AudioStream    # plays while aiming (left empty = assets/sound effects/dashcharge.wav)
@export var throw_sound: AudioStream     # plays on release (left empty = assets/sound effects/throw.wav)

@export_group("Hand Physics")
@export var hand_radius := 0.0         # collision circle in pixels; 0 = match the fist's size
@export var bounce := 0.4              # 0 = splat, 1 = super bouncy
@export var friction := 1.0            # grip on the floor; rolling needs some grip
@export var roll_damp := 3.0           # how fast spinning slows down (higher = stops sooner)
@export var landing_keep_speed := 0.5  # touching the floor keeps this much sideways speed (slime splat; 1 = no splat)
@export var roll_friction := 400.0     # how fast a hand rolling on the floor slows down (pixels/second^2)
@export var settle_speed := 6.0        # slower than this on the floor = stop completely and stay put
@export_flags_2d_physics var hand_layer := 4  # layer 3: hands live here (buttons can look for this layer later)
@export_flags_2d_physics var hand_mask := 1   # layer 1: hands bump into the level

@export_group("Recall")
@export var recall_start_speed := 150.0  # pixels/second when recall starts
@export var recall_accel := 1500.0       # then speeds up by this much per second

@export_group("Cinematic")
@export var aim_zoom := 1.25             # camera zoom reached while holding (1 = no zoom)
@export var aim_zoom_time := 2.0         # real seconds of holding to reach full zoom
@export var vignette_strength := 0.95    # how dark the screen edges get while aiming (0 = off)
@export var vignette_fade := 0.15        # real seconds for the dark edges to fade in
@export var cinematic_out_time := 0.3    # seconds for zoom, slide and edges to go back to normal after the throw
@export var aim_view_margin := 16.0      # keep the player and the aim point at least this far inside the screen
@export var aim_pan_speed := 6.0         # how quickly the camera slides to show the aim point

@export_group("Aim Preview")
@export var preview_dots := 16
@export var preview_step := 0.05       # seconds of flight between dots
@export var preview_color := Color(1, 1, 1, 0.8)

@onready var player: CharacterBody2D = get_parent()
@onready var fists: Array[Node2D] = [get_node(left_fist_path), get_node(right_fist_path)]
@onready var body: Node2D = player.get_node_or_null("MainBody")

var thrown := {}          # fist -> its RigidBody2D out in the level
var returning := {}       # fist -> current recall speed, for hands flying home
var hidden_polygon := {}  # fist -> its shape while it's hidden (see _show_fist)
var on_floor := {}        # hand -> was it touching the floor last frame
var aiming := false
var aim_time := 0.0       # real seconds the current aim has been held
var locked_x := 0.0       # where the player stands while aiming (no sideways movement)
var lean_tween: Tween
var charge_player: AudioStreamPlayer
var throw_player: AudioStreamPlayer
var camera: Camera2D      # the camera being zoomed (whichever is active when aiming starts)
var base_zoom := Vector2.ONE
var vignette: TextureRect
var cinematic_tween: Tween
var air_momentum := Vector2.ZERO   # the player's speed when a mid-air charge began
var air_charge := false            # is the current charge happening in mid-air
var aim_inverse := Transform2D()   # screen -> world, frozen when the charge starts
var pan := Vector2.ZERO            # how far we slide the camera to show the aim point
var applied_offset := Vector2.ZERO # the camera offset we set last frame
var _watched_generator := false    # hooked up to the level generator's room_entered yet?


func _ready() -> void:
	process_priority = 100   # run _process after the camera, so shake damping wins
	_add_mouse_action("throw", MOUSE_BUTTON_LEFT)
	_add_mouse_action("recall", MOUSE_BUTTON_RIGHT)
	vignette = _make_vignette()
	charge_player = _make_sound_player(charge_sound, DEFAULT_CHARGE_SOUND)
	throw_player = _make_sound_player(throw_sound, DEFAULT_THROW_SOUND)


func _physics_process(delta: float) -> void:
	if player.has_meta("dying"):   # set by death_effect.gd while the player dies
		if aiming:
			_end_aim()
		_bring_all_home()          # you respawn with both hands
		return
	if Input.is_action_just_pressed("throw") and hands_left() > 0 and not player.get("is_ground_pounding"):
		_start_aim()
	if aiming and player.get("is_ground_pounding"):
		_end_aim()   # started a ground pound mid-charge: the charge is cancelled, nothing is thrown
	if aiming:
		aim_time += delta / maxf(Engine.time_scale, 0.001)   # count real seconds, not slow-motion ones
		_hang_in_air(delta)
		_hold_still()
		_wind_up()
		_cinematic(delta / maxf(Engine.time_scale, 0.001))
		if not Input.is_action_pressed("throw") or aim_time >= aim_max_time:
			var target := aim_target()
			var fist := _pick_fist(target)
			var start := _throw_start(fist) if fist else Vector2.ZERO
			_end_aim()   # released, or held too long: throw it now
			_restore_air_momentum()
			throw_at(target, start)
	if Input.is_action_just_pressed("recall"):
		recall_one()   # right click: the hand you threw first comes back
	_keep_hands_with_us()
	_roll(delta)
	_fly_home(delta)
	queue_redraw()   # keeps the aim preview following the mouse


## Throw a hand toward a point in the world (the hand on that side goes first).
## Returns false if both hands are already out.
func throw_at(target: Vector2, from := Vector2.INF) -> bool:
	var fist := _pick_fist(target)
	if fist == null:
		return false
	if from == Vector2.INF:
		from = _throw_start(fist)
	var hand := _make_hand(fist, from)
	hand.linear_velocity = _throw_velocity(from, target)
	hand.angular_velocity = spin * signf(hand.linear_velocity.x)
	thrown[fist] = hand
	_show_fist(fist, false)
	if throw_player.stream:
		throw_player.play()
	_fling(target)
	hand_thrown.emit()
	return true


## Call every thrown hand back. They fly straight home, through walls.
func recall() -> void:
	for fist in thrown:
		if not returning.has(fist):
			_send_home(fist)


## Call back just the hand that was thrown first (of the ones still out).
func recall_one() -> void:
	for fist in thrown:   # thrown keeps the order they were thrown in
		if not returning.has(fist):
			_send_home(fist)
			return


func _send_home(fist: Node2D) -> void:
	var hand: RigidBody2D = thrown[fist]
	if not is_instance_valid(hand):
		return
	hand.freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	hand.freeze = true        # physics off: we move it by hand now
	hand.collision_layer = 0
	hand.collision_mask = 0
	returning[fist] = recall_start_speed


## Hands never get left behind: climbing to a new floor calls them back (the room they
## were in gets deleted soon after), and so does a hand that fell far below us.
func _keep_hands_with_us() -> void:
	if not _watched_generator:
		_watched_generator = true
		var gen := get_tree().root.find_child("LevelGenerator", true, false)
		if gen and gen.has_signal("room_entered"):
			gen.room_entered.connect(func(_index: int, _room: Node2D) -> void: recall())
	for fist in thrown:
		var hand = thrown[fist]
		if not returning.has(fist) and is_instance_valid(hand) and hand.global_position.y > player.global_position.y + 400.0:
			recall()
			return


## How many hands are still on the player (0, 1 or 2).
func hands_left() -> int:
	return fists.size() - thrown.size()


func _start_aim() -> void:
	aiming = true
	aim_time = 0.0
	locked_x = player.global_position.x
	air_charge = false
	if not player.is_on_floor():
		_begin_air_charge()
	Engine.time_scale = aim_time_scale   # slow motion for the whole game
	if cinematic_tween and cinematic_tween.is_running():
		cinematic_tween.kill()             # still easing back from the last throw: keep the old base zoom
	else:
		camera = get_viewport().get_camera_2d()
		if camera:
			base_zoom = camera.zoom
	if camera:
		pan = camera.offset
		applied_offset = camera.offset
	# Freeze how the mouse maps onto the world, so zooming/panning doesn't move the aim
	aim_inverse = get_viewport().get_canvas_transform().affine_inverse()
	if charge_player.stream:
		charge_player.play()
	aim_started.emit()


func _end_aim() -> void:
	aiming = false
	Engine.time_scale = 1.0
	charge_player.stop()
	for fist in fists:
		if fist is Polygon2D:
			(fist as Polygon2D).offset = Vector2.ZERO   # undo the wind-up raise
	# Zoom, camera slide and dark edges ease back to normal
	pan = Vector2.ZERO
	cinematic_tween = create_tween().set_parallel()
	cinematic_tween.tween_property(vignette, "modulate:a", 0.0, cinematic_out_time)
	if camera:
		cinematic_tween.tween_property(camera, "zoom", base_zoom, cinematic_out_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		cinematic_tween.tween_property(camera, "offset", Vector2.ZERO, cinematic_out_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Where the throw goes: the world point under the mouse, measured the way the screen looked
## when the charge started. Zooming or the camera sliding doesn't move the aim; only the mouse does.
func aim_target() -> Vector2:
	if aiming:
		return aim_inverse * get_viewport().get_mouse_position()
	return get_global_mouse_position()


## Cinematic charge: dark edges fade in, the camera slowly zooms in the longer you hold,
## and it slides just enough to keep both the player and the aim point on screen.
## (The room camera keeps the player framed and inside the room at any zoom.)
func _cinematic(real_delta: float) -> void:
	vignette.modulate.a = clampf(aim_time / vignette_fade, 0.0, 1.0) * vignette_strength
	if camera:
		var t := clampf(aim_time / aim_zoom_time, 0.0, 1.0)
		t = t * t * (3.0 - 2.0 * t)   # ease in and out
		camera.zoom = base_zoom * lerpf(1.0, aim_zoom, t)
		pan = pan.lerp(_wanted_pan(aim_target()), 1.0 - exp(-aim_pan_speed * real_delta))


## The camera offset that shows both the player and `target` (with a margin), moving as little
## as possible, never showing outside the room, and never losing the player.
func _wanted_pan(target: Vector2) -> Vector2:
	var half := get_viewport_rect().size / camera.zoom / 2.0
	var center := camera.global_position   # where the room camera put us (without our slide)
	var p := player.global_position
	var want := center
	for axis in 2:
		var player_lo := p[axis] - half[axis] + aim_view_margin   # the player must stay on screen
		var player_hi := p[axis] + half[axis] - aim_view_margin
		var lo := maxf(player_lo, target[axis] - half[axis] + aim_view_margin)
		var hi := minf(player_hi, target[axis] + half[axis] - aim_view_margin)
		if lo <= hi:
			want[axis] = clampf(center[axis], lo, hi)   # both fit: move only as much as needed
		else:
			want[axis] = clampf((p[axis] + target[axis]) / 2.0, player_lo, player_hi)   # too far apart: lean toward the aim
	if camera.get("has_room"):   # friend's room camera: don't show outside the room
		var room: Rect2 = camera.get("current_room")
		for axis in 2:
			var a := room.position[axis] + half[axis]
			var b := room.end[axis] - half[axis]
			want[axis] = room.get_center()[axis] if a > b else clampf(want[axis], a, b)
	return want - center


## Full-screen dark edges (clear in the middle), drawn above the game. Hidden until aiming.
func _make_vignette() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 1)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)   # clear center...
	texture.fill_to = Vector2(1.0, 1.0)     # ...to dark corners
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate.a = 0.0
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	layer.add_child(rect)
	return rect


func _exit_tree() -> void:
	if aiming:
		Engine.time_scale = 1.0   # e.g. the room reloads while aiming: don't stay in slow motion
		if is_instance_valid(camera):
			camera.zoom = base_zoom


## Charging in mid-air: no sideways movement (on the ground you can still walk).
## The movement script still reacts to left/right each frame, so put the player back
## where they were and drop the sideways speed.
func _hold_still() -> void:
	if player.is_on_floor():
		locked_x = player.global_position.x   # walking is fine; remember where we are
		air_charge = false                    # landed: no mid-air momentum to give back
		return
	if not air_charge:
		_begin_air_charge()   # walked off a ledge while charging
	player.global_position.x = locked_x
	player.velocity.x = 0.0


## Charge goes mid-air: remember the player's speed (given back after the throw) and stop sideways drift.
func _begin_air_charge() -> void:
	air_charge = true
	air_momentum = player.velocity
	player.velocity.x = 0.0


## After a mid-air charge, the player keeps the momentum they had before charging.
func _restore_air_momentum() -> void:
	if air_charge and not player.is_on_floor():
		player.velocity = air_momentum
	air_charge = false


## Dying: every thrown hand is back on the player instantly.
func _bring_all_home() -> void:
	for fist: Node2D in thrown.keys():
		var hand: RigidBody2D = thrown[fist]
		on_floor.erase(hand)
		hand.queue_free()
		thrown.erase(fist)
		returning.erase(fist)
		_show_fist(fist, true)


## While aiming, the camera offset = our slide + any screen shake. In mid-air the shake
## part is turned way down so aiming stays steady. (Works with any shake that moves the
## camera's offset, which is how shakes are usually done.)
func _process(_delta: float) -> void:
	if not aiming or camera == null:
		return
	var shake := camera.offset - applied_offset   # whatever else moved the camera this frame
	if air_charge:
		shake *= air_shake_scale
	camera.offset = pan + shake
	applied_offset = camera.offset


## Wind-up while charging: the body leans back, away from the target, and the hand
## that will be thrown lifts up over the shoulder. (The movement script owns the body's
## scale and the fists' positions, so this uses skew and offset instead.)
func _wind_up() -> void:
	var target := aim_target()
	var t := clampf(aim_time / windup_time, 0.0, 1.0)
	var side := 1.0 if target.x >= player.global_position.x else -1.0
	if body:
		if lean_tween:
			lean_tween.kill()
		body.skew = -side * windup_lean * t
	var throwing := _pick_fist(target)
	for fist in fists:
		if fist is Polygon2D:
			var raise := Vector2.ZERO
			if fist == throwing:
				raise = (Vector2(-side, -windup_raise) * t).round()   # up, and a pixel back
			(fist as Polygon2D).offset = raise


## Release: the body flings forward into the throw, then wobbles back to straight.
func _fling(target: Vector2) -> void:
	if body == null:
		return
	var side := 1.0 if target.x >= player.global_position.x else -1.0
	if lean_tween:
		lean_tween.kill()
	body.skew = side * fling_lean
	lean_tween = create_tween()
	lean_tween.tween_interval(fling_hold)   # hold the fling pose for a moment so it reads
	lean_tween.tween_property(body, "skew", 0.0, fling_time) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Aiming in mid-air: nearly stop falling (and stop rising) so the throw can be aimed.
## The movement script adds one frame of gravity before it moves the player, so the cap is
## set that much lower: after the movement script adds gravity, the speed is aim_hang_fall_speed.
func _hang_in_air(delta: float) -> void:
	if player.is_on_floor() or player.get("is_ground_pounding"):
		return   # a ground pound always goes straight down
	if player.velocity.y < 0.0:
		player.velocity.y = move_toward(player.velocity.y, 0.0, aim_hang_brake * delta)
	else:
		var next_gravity := player.get_gravity().y * delta
		player.velocity.y = minf(player.velocity.y, aim_hang_fall_speed - next_gravity)


## Floor behavior for hands that are out (not flying home): a splat when they land,
## then rolling that slows down until they stop and stay where they are.
func _roll(delta: float) -> void:
	for fist: Node2D in thrown:
		if returning.has(fist):
			continue
		var hand: RigidBody2D = thrown[fist]
		var state := PhysicsServer2D.body_get_direct_state(hand.get_rid())
		var touching_floor := false
		for i in state.get_contact_count():
			if state.get_contact_local_normal(i).y < -0.7:   # pushing up on us = a floor, not a wall
				touching_floor = true
		if touching_floor:
			if not on_floor.get(hand, false):
				hand.linear_velocity.x *= landing_keep_speed    # just landed: splat
			hand.linear_velocity.x = move_toward(hand.linear_velocity.x, 0.0, roll_friction * delta)
			if hand.linear_velocity.length() < settle_speed:
				hand.linear_velocity = Vector2.ZERO
				hand.angular_velocity = 0.0
		on_floor[hand] = touching_floor


func _fly_home(delta: float) -> void:
	for fist: Node2D in returning.keys():
		var hand: RigidBody2D = thrown[fist]
		var speed: float = returning[fist] + recall_accel * delta
		returning[fist] = speed
		var home := fist.global_position   # the movement script keeps this spot up to date
		hand.global_position = hand.global_position.move_toward(home, speed * delta)
		hand.rotation = lerp_angle(hand.rotation, 0.0, 1.0 - exp(-12.0 * delta))
		if hand.global_position.distance_to(home) < 2.0:
			hand.queue_free()
			thrown.erase(fist)
			returning.erase(fist)
			on_floor.erase(hand)
			_show_fist(fist, true)
			hand_returned.emit()


func _pick_fist(target: Vector2) -> Node2D:
	var order := fists.duplicate()       # left, right
	if target.x >= player.global_position.x:
		order.reverse()                    # aiming right: right hand first
	for fist in order:
		if not thrown.has(fist):
			return fist
	return null


## Where a throw leaves from: the fist as it's drawn (raised while winding up), nudged
## toward the body if that spot is touching a wall or the floor, so the hand never starts
## out stuck in something (which would knock it off its path on the first frame).
func _throw_start(fist: Node2D) -> Vector2:
	var start := fist.global_position
	if fist is Polygon2D:
		start = fist.to_global((fist as Polygon2D).offset)
	var circle := CircleShape2D.new()
	circle.radius = (hand_radius if hand_radius > 0.0 else _fist_radius(fist)) + 0.5
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.collision_mask = hand_mask
	query.exclude = [player.get_rid()]
	var space := player.get_world_2d().direct_space_state
	var center := player.global_position + Vector2(0, -2)
	for i in 12:
		query.transform = Transform2D(0.0, start)
		if space.intersect_shape(query, 1).is_empty():
			break
		start = start.move_toward(center, 1.0)
	return start


## Where the hand will be `t` seconds after it's thrown, stepped exactly the way the
## physics engine moves it (whole physics ticks), so the preview and the real flight match.
func _preview_point(start: Vector2, velocity: Vector2, t: float) -> Vector2:
	var step := 1.0 / Engine.physics_ticks_per_second
	var n := roundf(t / step)
	var gravity: Vector2 = ProjectSettings.get_setting("physics/2d/default_gravity") \
		* ProjectSettings.get_setting("physics/2d/default_gravity_vector")
	return start + velocity * (n * step) + gravity * (step * step * n * (n + 1.0) / 2.0)


func _throw_velocity(from: Vector2, target: Vector2) -> Vector2:
	var aim := target - from
	if aim.length() < 0.001:
		aim = Vector2.UP
	var speed := clampf(aim.length() * aim_strength, min_throw_speed, max_throw_speed)
	return aim.normalized() * speed


func _make_hand(fist: Node2D, at: Vector2) -> RigidBody2D:
	var hand := RigidBody2D.new()
	hand.name = "Thrown" + fist.name
	hand.collision_layer = hand_layer
	hand.collision_mask = hand_mask
	hand.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE  # small and fast: don't tunnel through thin platforms
	hand.contact_monitor = true      # lets _roll() see what the hand is touching
	hand.max_contacts_reported = 4
	hand.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	hand.linear_damp = 0.0        # no air drag, so the flight matches the aim preview
	hand.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	hand.angular_damp = roll_damp
	var material := PhysicsMaterial.new()
	material.bounce = bounce
	material.friction = friction
	hand.physics_material_override = material

	# A circle collider is what makes it roll along the floor
	var circle := CircleShape2D.new()
	circle.radius = hand_radius if hand_radius > 0.0 else _fist_radius(fist)
	var shape := CollisionShape2D.new()
	shape.shape = circle
	hand.add_child(shape)

	# The thrown hand is a copy of the fist, so new fist art shows up on thrown hands too
	var look := fist.duplicate() as Node2D
	look.position = Vector2.ZERO
	look.rotation = 0.0
	look.scale = Vector2.ONE
	hand.add_child(look)

	player.get_parent().add_child(hand)   # lives in the level, not on the player
	hand.global_position = at
	hand.add_collision_exception_with(player)   # never bump into our own body
	return hand


func _fist_radius(fist: Node2D) -> float:
	if fist is Polygon2D:
		var half := 0.0
		for point in (fist as Polygon2D).polygon:
			half = maxf(half, maxf(absf(point.x), absf(point.y)))
		if half > 0.0:
			return half
	return 2.0


## Hide or show a fist on the player's body while its hand is away.
## A Polygon2D fist gets an empty shape instead of visible = false, because the movement
## script's afterimages copy the fist's shape: an empty shape means no ghost fist either.
func _show_fist(fist: Node2D, shown: bool) -> void:
	if fist is Polygon2D:
		var poly := fist as Polygon2D
		if shown:
			poly.polygon = hidden_polygon.get(fist, poly.polygon)
			hidden_polygon.erase(fist)
		else:
			hidden_polygon[fist] = poly.polygon
			poly.polygon = PackedVector2Array()
	else:
		fist.visible = shown


func _draw() -> void:
	if not aiming:
		return
	var target := aim_target()
	var fist := _pick_fist(target)
	if fist == null:
		return   # both hands are out: nothing to aim
	var start := _throw_start(fist)
	var velocity := _throw_velocity(start, target)
	var space := player.get_world_2d().direct_space_state
	var last := start
	for i in range(1, preview_dots + 1):
		var t := i * preview_step
		var point := _preview_point(start, velocity, t)
		var ray := PhysicsRayQueryParameters2D.create(last, point, hand_mask, [player.get_rid()])
		if not space.intersect_ray(ray).is_empty():
			break   # the hand hits something here: the dots stop
		last = point
		var color := preview_color
		color.a *= 1.0 - float(i) / (preview_dots + 1)   # fades out along the arc
		draw_rect(Rect2(to_local(point).round() - Vector2.ONE, Vector2(2, 2)), color)


func _make_sound_player(stream: AudioStream, fallback_path: String) -> AudioStreamPlayer:
	if stream == null and ResourceLoader.exists(fallback_path):
		stream = load(fallback_path)
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	add_child(sound)
	return sound


func _add_mouse_action(action: StringName, button: MouseButton) -> void:
	# Lets this work before anyone touches the Input Map. If the action already
	# exists in Project Settings > Input Map, that setup is used instead.
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
