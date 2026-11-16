extends CharacterBody2D

# Signals: other scripts can listen for these (e.g. to play sound effects)
# without touching the movement code. See the example at the bottom of this file.
signal jumped                  ## Left the ground with a jump.
signal landed(impact: float)   ## Touched the ground. impact: 0.0 = soft landing, 1.0 = big fall.
signal sprint_started          ## Reached afterimage speed (fists swing back).
signal sprint_ended            ## Dropped back below afterimage speed.
signal ground_pound_started    ## Down pressed in the air: fists up, diving.
signal ground_pound_landed     ## Hit the ground at the end of a ground pound (landed fires too).
signal landing_boost(amount: float)  ## Jumped right after landing and got a speed boost. amount: 0.0 to 1.0.
signal wall_slide_started      ## Started sliding down a wall (holding into it while falling).
signal wall_slide_ended        ## Stopped sliding (let go, landed, jumped off, or slid past the wall).
signal wall_jumped             ## Jumped off a wall.

@export var walk_speed := 100.0          # reached almost instantly
@export var max_speed := 175.0           # reached by holding the direction for a while
@export var accel := 2200.0              # 0 -> walk_speed (and turning around)
@export var build_up_accel := 80.0       # walk_speed -> max_speed; 100 means afterimages at 0.5 s, max at 0.75 s
@export var friction := 2200.0           # how fast you stop when letting go
@export var jump_velocity := -280.0       # negative = up
@export var coyote_duration := 0.1        # can still jump briefly after leaving a ledge
@export var jump_buffer_duration := 0.12  # a press just before landing still counts

@export_group("Ground Pound")
@export var ground_pound_speed := 1000.0   # straight-down speed while pounding (pixels/second)
@export var pound_fist_height := -14.0     # fists raised above the head
@export var pound_fist_spread := 4.0       # how far apart the raised fists are
@export var pound_jump_window := 0.25      # seconds after a pound landing where a jump becomes a super jump
## The super jump grows with how far the pound fell, measured in normal jump heights:
## at or below pound_jump_min_fall you get the minor boost, at pound_jump_full_fall
## or higher the major boost, and in between it blends smoothly.
@export var pound_jump_min_fall := 2.0     # falls this many jump heights (or less) = minor boost
@export var pound_jump_full_fall := 5.0    # falls this many jump heights (or more) = major boost
@export var pound_jump_minor := 1.5        # minor boost: jump this many times as high (1.5 = +50%)
@export var pound_jump_minor_speed := 1.1  # minor boost: max running speed x this
@export var pound_jump_major_height := 4.0 # major boost: jump this many times as high
@export var pound_jump_major_speed := 1.5  # major boost: 2x max running speed

@export_group("Wall Slide & Jump")
@export var wall_slide_gravity_scale := 0.3  # gravity while sliding (0.3 = 30% of normal)
@export var wall_slide_max_fall := 60.0      # fastest you can slide down a wall (pixels/second)
@export var wall_jump_velocity := -240.0     # upward kick of a wall jump
@export var wall_jump_push := 150.0          # sideways kick away from the wall
@export var wall_jump_lock_time := 0.15      # seconds you can't steer after a wall jump (stops you re-sticking)
@export var wall_coyote_duration := 0.1      # can still wall jump briefly after leaving the wall
@export var neutral_wall_jump_velocity := -290.0  # wall jump with no direction held: higher...
@export var neutral_wall_jump_push := 75.0        # ...and only a small push away from the wall
@export var neutral_wall_jump_lock_time := 0.08   # shorter steering lock, so you can drift back to the wall

@export_group("Landing Boost")
@export var landing_boost_window := 0.2     # seconds after landing where a jump gets boosted (0.1 = 6 frames)
@export var landing_boost_max := 100.0      # extra running speed from the biggest fall
@export var landing_boost_min_fall := 16.0  # falls shorter than this (pixels, 16 = 1 tile) give no boost
@export var landing_boost_max_fall := 136.0 # falls this tall or taller give the full boost (136 = half a screen)

@export_group("Squash & Stretch")
@export var stretch_amount := 0.35        # in the air: up to 35% taller (and thinner)
@export var stretch_full_speed := 500.0   # vertical speed that gives the full stretch
@export var squash_amount := 0.4          # landing: up to 40% shorter (and wider)
@export var squash_min_fall := 150.0      # landing slower than this = no squash
@export var squash_max_fall := 800.0      # landing this fast or faster = full squash
@export var squash_recover_time := 0.22   # seconds to spring back to normal

@export_group("Afterimages")
@export var afterimage_start_speed := 150.0  # faint afterimages begin above this speed
@export var afterimage_full_speed := 175.0   # strongest afterimages at this speed
@export var afterimage_interval := 0.04      # seconds between afterimages
@export var afterimage_lifetime := 0.25      # seconds for one to fade out
@export var afterimage_max_alpha := 0.5      # opacity of the strongest afterimage

@export_group("Fists")
@export var fist_bob_height := 1.0     # pixels up/down while floating
@export var fist_bob_speed := 5.0      # how fast they bob
@export var fist_trail := 0.025        # how much they lag behind when moving
@export var fist_max_trail := 4.0      # never lag more than this many pixels
@export var fist_follow := 18.0        # how quickly they catch up (higher = snappier)
@export var sprint_fist_back := 11.0   # sprinting: how far behind the body the fists go
@export var sprint_fist_top := -1.0    # sprinting: height of the upper fist
@export var sprint_fist_bottom := 4.0  # sprinting: height of the lower fist

@onready var body: Polygon2D = $MainBody
@onready var left_fist: Polygon2D = $LeftFist
@onready var right_fist: Polygon2D = $RightFist
var left_fist_home := Vector2.ZERO    # resting spots, as placed in the editor (set in _ready)
var right_fist_home := Vector2.ZERO
var fist_smooth := {}     # fist -> smooth (unsnapped) position; fist.position is this snapped to pixels
var fist_half_size := {}  # fist -> half its width/height in pixels

var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var afterimage_timer := 0.0
var bob_time := 0.0
var sprint_amount := 0.0    # 0 = normal, 1 = full sprint (same scale as afterimage strength)
var body_bottom := 0.0      # y of the cube's bottom edge, so squash/stretch keeps its feet planted
var body_half_width := 0.0  # half the cube's width in pixels, for pixel-snapped squash
var body_shape := Vector2.ONE  # smooth squash/stretch scale (body.scale is this, snapped to pixels)
var was_on_floor := false
var landing_squash := 0.0   # 1 = fully squashed, tweened back to 0 after landing
var squash_tween: Tween
var is_sprinting := false
var is_ground_pounding := false
var landing_boost_timer := 0.0   # counts down after landing; jump while > 0 for a boost
var landing_boost_amount := 0.0  # how big a boost the last landing earned (0 to 1)
var pound_jump_timer := 0.0      # counts down after a ground pound landing; jump while > 0 for a super jump
var pound_fall := 0.0            # how far the last ground pound fell, in pixels
var peak_y := 0.0                # highest point (smallest y) since we left the ground
var is_wall_sliding := false
var wall_normal_x := 0.0         # +1 = wall is on our left (push right), -1 = wall on our right
var wall_coyote_timer := 0.0
var wall_jump_lock_timer := 0.0


func _ready() -> void:
	# Draw the body last so the fists pass BEHIND it when they swing back
	move_child(body, -1)
	# The fists may be placed with "offset" instead of "position" in the editor.
	# Fold offset into position: the poses and afterimages work in positions.
	for part: Polygon2D in [left_fist, right_fist]:
		part.position += part.offset
		part.offset = Vector2.ZERO
		var half := Vector2.ZERO
		for point in part.polygon:
			half = half.max(point.abs())
		fist_half_size[part] = half
	left_fist_home = left_fist.position
	right_fist_home = right_fist.position
	for point in body.polygon:
		body_bottom = maxf(body_bottom, point.y)
		body_half_width = maxf(body_half_width, absf(point.x))
	peak_y = global_position.y


func _physics_process(delta: float) -> void:
	_update_wall_slide(delta)

	# Gravity (uses the project's default gravity), weaker and capped while wall sliding
	if not is_on_floor():
		if is_wall_sliding:
			velocity += get_gravity() * wall_slide_gravity_scale * delta
			velocity.y = minf(velocity.y, wall_slide_max_fall)
		else:
			velocity += get_gravity() * delta

	# Coyote time: full while grounded, drains in the air
	if is_on_floor():
		coyote_timer = coyote_duration
	else:
		coyote_timer -= delta

	# Ground pound: press down while in the air
	landing_boost_timer -= delta
	pound_jump_timer -= delta

	if Input.is_action_just_pressed("downward") and not is_on_floor() and not is_ground_pounding:
		_start_ground_pound()

	if is_ground_pounding:
		# Controls are locked: no steering. Just dive straight down until we land.
		velocity = Vector2(0.0, ground_pound_speed)
		# A jump pressed just before hitting the ground is remembered (jump buffer),
		# so pound -> jump can be timed early and still become a super jump.
		if Input.is_action_just_pressed("jump"):
			jump_buffer_timer = jump_buffer_duration
		else:
			jump_buffer_timer -= delta
	else:
		_handle_controls(delta)

	# move_and_slide() sets velocity.y to 0 when we hit the floor,
	# so remember how fast we were falling just before that.
	var fall_speed := velocity.y
	move_and_slide()

	if is_on_floor() and not was_on_floor:
		# Remember: y grows downward, so (landing y - peak y) = how far we fell
		_on_landed(fall_speed, global_position.y - peak_y)
	was_on_floor = is_on_floor()

	# Track the highest point of each jump/fall (reset to where we stand while grounded)
	if is_on_floor():
		peak_y = global_position.y
	else:
		peak_y = minf(peak_y, global_position.y)

	_update_afterimages(delta)


func _handle_controls(delta: float) -> void:
	# Jump buffer: remember a press for a short moment
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_duration
	else:
		jump_buffer_timer -= delta

	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		jumped.emit()
		if pound_jump_timer > 0.0:
			_apply_pound_jump()
		elif landing_boost_timer > 0.0:
			_apply_landing_boost()
	elif jump_buffer_timer > 0.0 and wall_coyote_timer > 0.0:
		_wall_jump()

	# Variable jump height: let go early for a short hop
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= 0.5

	# Right after a wall jump, steering is ignored for a moment so the kick
	# carries you away from the wall instead of straight back into it.
	if wall_jump_lock_timer > 0.0:
		wall_jump_lock_timer -= delta
		return

	# Horizontal movement in two stages:
	#   1. snap up to walk_speed almost instantly
	#   2. keep holding to slowly build up to max_speed
	var dir := Input.get_axis("move_left", "move_right")
	if dir == 0.0:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	else:
		var going_same_way := signf(velocity.x) == signf(dir)
		if not going_same_way or absf(velocity.x) < walk_speed:
			# starting, or turning around: get to walk speed fast
			velocity.x = move_toward(velocity.x, dir * walk_speed, accel * delta)
		else:
			# already at walk speed: build momentum toward max speed
			velocity.x = move_toward(velocity.x, dir * max_speed, build_up_accel * delta)


func _update_wall_slide(delta: float) -> void:
	# is_on_wall() and get_wall_normal() describe what the LAST move_and_slide() bumped into.
	# We're sliding if: in the air, touching a wall, holding toward it, and not going up.
	var dir := Input.get_axis("move_left", "move_right")
	var sliding_now := false
	if not is_on_floor() and is_on_wall() and not is_ground_pounding and velocity.y >= 0.0:
		var normal_x := signf(get_wall_normal().x)   # points AWAY from the wall
		if dir != 0.0 and signf(dir) == -normal_x:     # holding INTO the wall
			sliding_now = true
			wall_normal_x = normal_x

	# Wall jumps work whenever we're right next to a wall in the air, not only while
	# sliding (so letting go of the direction and jumping = a neutral wall jump).
	# is_on_wall() only notices walls we push into, so probe 1 pixel to each side.
	var touching := 0.0
	if not is_on_floor() and not is_ground_pounding:
		if test_move(global_transform, Vector2(-1, 0)):
			touching = 1.0    # wall on our left: jump pushes right
		elif test_move(global_transform, Vector2(1, 0)):
			touching = -1.0   # wall on our right: jump pushes left

	if sliding_now:
		wall_coyote_timer = wall_coyote_duration
	elif touching != 0.0:
		wall_normal_x = touching
		wall_coyote_timer = wall_coyote_duration
	else:
		wall_coyote_timer -= delta

	if sliding_now != is_wall_sliding:
		is_wall_sliding = sliding_now
		if is_wall_sliding:
			wall_slide_started.emit()
		else:
			wall_slide_ended.emit()


func _wall_jump() -> void:
	if Input.get_axis("move_left", "move_right") == 0.0:
		# Neutral (no direction held): mostly straight up, small push off the wall
		velocity = Vector2(wall_normal_x * neutral_wall_jump_push, neutral_wall_jump_velocity)
		wall_jump_lock_timer = neutral_wall_jump_lock_time
	else:
		# Holding a direction: the normal far kick away from the wall
		velocity = Vector2(wall_normal_x * wall_jump_push, wall_jump_velocity)
		wall_jump_lock_timer = wall_jump_lock_time
	jump_buffer_timer = 0.0
	wall_coyote_timer = 0.0
	if is_wall_sliding:
		is_wall_sliding = false
		wall_slide_ended.emit()
	wall_jumped.emit()


func _apply_landing_boost() -> void:
	landing_boost_timer = 0.0   # one boost per landing
	if landing_boost_amount <= 0.0:
		return
	# Boost toward the direction you're holding (or already moving, if you're holding nothing)
	var dir := signf(Input.get_axis("move_left", "move_right"))
	if dir == 0.0:
		dir = signf(velocity.x)
	if dir == 0.0:
		return   # standing still and holding nothing: nowhere to boost
	var boost := landing_boost_max * landing_boost_amount
	# Start from at least walk speed in that direction, then add the boost on top.
	# Going above max_speed is allowed: the build-up code eases you back down to max_speed.
	var base := maxf(velocity.x * dir, walk_speed)
	velocity.x = dir * (base + boost)
	landing_boost.emit(landing_boost_amount)


## Super jump right after a ground pound landing. Scales with how high the pound
## started: minor (+30%) from 1.5 jump heights or less, major from 4 or more.
func _apply_pound_jump() -> void:
	pound_jump_timer = 0.0
	landing_boost_timer = 0.0
	# How high was the pound, in normal jump heights? (jump height = v^2 / 2g)
	var normal_jump_height := jump_velocity * jump_velocity / (2.0 * get_gravity().y)
	var falls := pound_fall / normal_jump_height
	var t := clampf(inverse_lerp(pound_jump_min_fall, pound_jump_full_fall, falls), 0.0, 1.0)
	var height_mult := lerpf(pound_jump_minor, pound_jump_major_height, t)
	var speed_mult := lerpf(pound_jump_minor_speed, pound_jump_major_speed, t)
	# Jump height grows with launch speed squared, so N x height needs sqrt(N) x speed.
	velocity.y = jump_velocity * sqrt(height_mult)
	var dir := signf(Input.get_axis("move_left", "move_right"))
	if dir == 0.0:
		dir = signf(velocity.x)
	if dir != 0.0:
		# The pound stops sideways motion, so boost from full running speed.
		# Above max_speed is fine: the build-up code eases back down to max_speed.
		velocity.x = dir * maxf(absf(velocity.x), max_speed) * speed_mult
	landing_boost.emit(t)


func _start_ground_pound() -> void:
	is_ground_pounding = true
	velocity = Vector2(0.0, ground_pound_speed)   # instantly full speed, straight down
	ground_pound_started.emit()


func _on_landed(fall_speed: float, fall_distance: float) -> void:
	# Squash/sound strength uses landing SPEED: 0 for a gentle landing, 1 for a hard one
	var amount := clampf(inverse_lerp(squash_min_fall, squash_max_fall, fall_speed), 0.0, 1.0)
	landed.emit(amount)
	# The landing boost uses fall DISTANCE instead, so a ground pound from a tiny hop
	# (fast, but short) only earns a tiny boost. Jump within the window to cash it in.
	landing_boost_amount = clampf(inverse_lerp(landing_boost_min_fall, landing_boost_max_fall, fall_distance), 0.0, 1.0)
	landing_boost_timer = landing_boost_window
	if is_ground_pounding:
		is_ground_pounding = false   # controls unlocked
		pound_jump_timer = pound_jump_window   # jump now for a super jump
		pound_fall = fall_distance
		ground_pound_landed.emit()
	if amount <= 0.0:
		return
	if squash_tween:
		squash_tween.kill()
	landing_squash = amount
	# Spring back. TRANS_BACK overshoots a little, so the cube briefly pops taller: bouncy!
	squash_tween = create_tween()
	squash_tween.tween_property(self, "landing_squash", 0.0, squash_recover_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Visual-only stuff goes in _process (every frame) instead of _physics_process.
func _process(delta: float) -> void:
	_update_body_shape(delta)
	_update_fists(delta)


func _update_body_shape(delta: float) -> void:
	if is_on_floor():
		# Landing squash: shorter and wider
		var height := 1.0 - landing_squash * squash_amount
		body_shape = Vector2(1.0 / height, height)
	else:
		# In the air: the faster we move up or down, the taller and thinner
		var t := clampf(absf(velocity.y) / stretch_full_speed, 0.0, 1.0)
		var height := 1.0 + t * stretch_amount
		body_shape = body_shape.lerp(Vector2(1.0 / height, height), 1.0 - exp(-25.0 * delta))
	# Pixel-perfect width: grow/shrink by whole pixels on BOTH sides at once.
	# (A smoothly changing width gets rounded per edge, so one side moved first.)
	# body_shape stays smooth; only what's drawn is snapped.
	body.scale = body_shape
	if body_half_width > 0.0:
		body.scale.x = maxf(round(body_half_width * body_shape.x), 1.0) / body_half_width
	# Width * height stays about the same, so the cube looks squishy rather than resized.
	# Scaling happens around the middle, so shift the body to keep its bottom edge in place.
	body.position.y = body_bottom * (1.0 - body.scale.y)


func _update_fists(delta: float) -> void:
	bob_time += delta * fist_bob_speed
	var bob := Vector2(0, sin(bob_time) * fist_bob_height)   # same bob for both fists = in sync

	# Normal: fists at their sides (pushed out when the body is wide),
	# drifting opposite to our movement
	var trail := (-velocity * fist_trail).limit_length(fist_max_trail)
	var left_target := Vector2(left_fist_home.x * body.scale.x, left_fist_home.y) + trail
	var right_target := Vector2(right_fist_home.x * body.scale.x, right_fist_home.y) + trail
	var follow := fist_follow

	# Sprinting (afterimage speed): both fists swing straight back, ninja-run style.
	# sprint_amount blends from the normal pose (0) to the sprint pose (1).
	sprint_amount = clampf(inverse_lerp(afterimage_start_speed, afterimage_full_speed, absf(velocity.x)), 0.0, 1.0)
	if sprint_amount > 0.0:
		var back := -signf(velocity.x) * sprint_fist_back
		left_target = left_target.lerp(Vector2(back, sprint_fist_top), sprint_amount)
		right_target = right_target.lerp(Vector2(back, sprint_fist_bottom), sprint_amount)

	# Wall slide: the fist on the wall side reaches up and grabs the wall
	# (just above the head, so it isn't hidden behind the body or inside the wall)
	if is_wall_sliding:
		var grab := Vector2(-wall_normal_x * 4.0, -9.0)
		if wall_normal_x > 0.0:
			left_target = grab    # wall is on our left
		else:
			right_target = grab   # wall is on our right

	# Ground pound: both fists thrown straight up above the head, and fast
	if is_ground_pounding:
		left_target = Vector2(-pound_fist_spread, pound_fist_height)
		right_target = Vector2(pound_fist_spread, pound_fist_height)
		follow = fist_follow * 2.5

	_move_fist(left_fist, left_target + bob, delta, follow)
	_move_fist(right_fist, right_target + bob, delta, follow)


func _move_fist(fist: Polygon2D, target: Vector2, delta: float, follow: float) -> void:
	# Smoothly slide toward the target. This lerp form behaves the same at any frame rate.
	var smooth: Vector2 = fist_smooth.get(fist, fist.position)
	smooth = smooth.lerp(target, 1.0 - exp(-follow * delta))
	fist_smooth[fist] = smooth
	# Pixel-perfect drawing: put the fist's edges on whole pixels. The fists are an
	# odd number of pixels wide, so their centers sit on half pixels; rounding the
	# edge (half away from zero) keeps the left and right fists mirror images.
	var half: Vector2 = fist_half_size.get(fist, Vector2.ZERO)
	fist.position = Vector2(round(smooth.x - half.x) + half.x, round(smooth.y - half.y) + half.y)


func _update_afterimages(delta: float) -> void:
	# 0 at afterimage_start_speed, 1 at afterimage_full_speed
	var sprint_strength := clampf(inverse_lerp(afterimage_start_speed, afterimage_full_speed, absf(velocity.x)), 0.0, 1.0)

	# Tell listeners when we start/stop sprinting (only on the change, not every frame)
	var sprinting_now := sprint_strength > 0.0
	if sprinting_now != is_sprinting:
		is_sprinting = sprinting_now
		if is_sprinting:
			sprint_started.emit()
		else:
			sprint_ended.emit()

	# A ground pound always leaves full-strength afterimages
	var strength := 1.0 if is_ground_pounding else sprint_strength
	if strength <= 0.0:
		afterimage_timer = 0.0   # so one appears right away next time
		return

	afterimage_timer -= delta
	if afterimage_timer <= 0.0:
		afterimage_timer = afterimage_interval
		_spawn_afterimage(strength)


func _spawn_afterimage(strength: float) -> void:
	for part in [body, left_fist, right_fist]:
		_spawn_ghost_of(part, strength)


func _spawn_ghost_of(part: Polygon2D, strength: float) -> void:
	# A copy of the shape, left behind in the world (not a child of the player,
	# otherwise it would move along with us).
	var ghost := Polygon2D.new()
	ghost.polygon = part.polygon
	ghost.color = part.color
	ghost.modulate.a = afterimage_max_alpha * strength

	var level := get_parent()
	level.add_child(ghost)
	level.move_child(ghost, get_index())   # draw it just behind the player
	ghost.global_transform = part.global_transform

	# Fade out, then delete itself
	var fade := ghost.create_tween()
	fade.tween_property(ghost, "modulate:a", 0.0, afterimage_lifetime)
	fade.tween_callback(ghost.queue_free)


# --- How to use the signals (example for sound effects) -------------------
# In the Game scene, add AudioStreamPlayer nodes (e.g. JumpSound, LandSound),
# give each one a sound file in the Inspector, then in the Game's script:
#
# func _ready() -> void:
# 	$Player.jumped.connect($JumpSound.play)
# 	$Player.sprint_started.connect($WhooshSound.play)
# 	$Player.ground_pound_started.connect($PoundWindupSound.play)
# 	$Player.ground_pound_landed.connect($PoundImpactSound.play)
# 	$Player.wall_slide_started.connect($SlideLoopSound.play)   # a looping scrape sound
# 	$Player.wall_slide_ended.connect($SlideLoopSound.stop)
# 	$Player.wall_jumped.connect($WallJumpSound.play)
# 	$Player.landed.connect(_on_player_landed)
#
# func _on_player_landed(impact: float) -> void:
# 	$LandSound.volume_db = linear_to_db(lerpf(0.3, 1.0, impact))   # louder for bigger falls
# 	$LandSound.pitch_scale = lerpf(1.2, 0.8, impact)                # deeper for bigger falls
# 	$LandSound.play()
#
# Or without code: select the Player, open the Node tab (next to the Inspector),
# double-click a signal, and connect it to a function on another node.
