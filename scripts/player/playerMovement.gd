class_name PlayerMovement
extends CharacterBody2D
# Dad's movement: running, jumping, wall slides and wall jumps, ground pounds and super jumps.
# The look (squash, fists, afterimages) lives in the Squash, Fists and Afterimages children.

# Other scripts can connect to these, e.g. $Player.jumped.connect($JumpSound.play)
signal jumped
signal landed(impact: float)          # impact: 0.0 = soft landing, 1.0 = big fall
signal sprint_started                 # reached afterimage speed
signal sprint_ended
signal ground_pound_started
signal ground_pound_landed            # landed fires too
signal super_jumped(strength: float)  # jumped right after a ground pound (0.0 = minor, 1.0 = major boost)
signal wall_slide_started
signal wall_slide_ended
signal wall_jumped
signal block_smashed(world_pos: Vector2)  # a ground pound broke a "breakable" tile here

@export var walk_speed := 100.0           # reached almost instantly
@export var max_speed := 170.0           # reached by holding the direction for a while
@export var accel := 2200.0              # 0 -> walk_speed (and turning around)
@export var build_up_accel := 80.0       # walk_speed -> max_speed
@export var friction := 3000.0           # how fast you stop when letting go
@export var jump_velocity := -255.0      # negative = up (255 = just clears 4 tiles)
@export var coyote_duration := 0.1       # can still jump briefly after leaving a ledge
@export var jump_buffer_duration := 0.12 # a press just before landing still counts
@export var sprint_start_speed := 130.0  # sprint pose and faint afterimages begin above this speed
@export var sprint_full_speed := 155.0   # full sprint pose and strongest afterimages
@export var soft_landing_speed := 150.0  # landing slower than this = impact 0 (no squash)
@export var hard_landing_speed := 800.0  # landing this fast or faster = impact 1 (full squash)
@export var step_height := 4.0           # walk up ledges this tall without jumping (4 = half a tile)

@export_group("Ground Pound")
@export var ground_pound_speed := 800.0   # straight-down speed while pounding
@export var pound_jump_window := 0.20      # jump this soon after a pound landing for a super jump
# The super jump grows with how far the pound fell, counted in normal jump heights.
# Measured from where the pound STARTED (not the top of the jump before it), so
# pounding late in a fall, or after a long wall slide, only counts the dive itself.
@export var pound_jump_min_fall := 1.5     # this many or less = minor boost
@export var pound_jump_full_fall := 5.0    # this many or more = major boost
@export var pound_jump_minor := 1.3        # minor boost: jump this many times as high
@export var pound_jump_minor_speed := 1.1  # minor boost: max running speed x this
@export var pound_jump_major_height := 3.0 # major boost: jump this many times as high
@export var pound_jump_major_speed := 1.5  # major boost: max running speed x this
@export var pound_jump_steer_window := 0.03  # super jump with no direction held: press one this soon after for the sideways boost
@export var shockwave_min_fall := 1.0
@export var shockwave_full_fall := 5.0
@export var shockwave_minor_distance := 30
@export var shockwave_major_distance := 150

@export_group("Breakable Blocks")
@export var break_min_fall := 96.0  # pound from at least this high (pixels) to smash "breakable" tiles (96 = 12 metal tiles)
@export var break_hit_stop_time := 0.05   # freeze-frame when blocks smash (seconds, real time)
@export var break_ripple_delay := 0.03   # the rest of the clump breaks outward, one ring of tiles every this many seconds

@export_group("Wall Slide & Jump")
@export var wall_slide_gravity_scale := 0.1  # gravity while sliding (0.3 = 30% of normal)
@export var wall_slide_max_fall := 60.0      # fastest you can slide down a wall
# (2026-12-03, the user: "make the wall jump velocity better": a snappier kick that carries you
# across to the other wall. Measured in a shaft climb, 6 tiles wide: 37 -> 60 tiles in 3 s;
# 8 wide: 16 -> 38. Was -250 / 120 / 0.15.)
@export var wall_jump_velocity := -275.0     # upward kick of a wall jump
@export var wall_jump_push := 165.0          # sideways kick away from the wall
@export var wall_jump_lock_time := 0.10      # seconds you can't steer after a wall jump
@export var wall_coyote_duration := 0.1      # can still wall jump briefly after leaving the wall
@export var neutral_wall_jump_velocity := -250.0  # wall jump with no direction held: higher...
@export var neutral_wall_jump_push := 80.0        # ...with only a small push...
@export var neutral_wall_jump_lock_time := 0.06   # ...and a shorter steering lock



var is_ground_pounding := false
var pound_jump_timer := 0.0      # jump while > 0 for a super jump (slime blocks use this too)
var pound_fall := 0.0            # how far the last ground pound fell, in pixels
var pound_start_y := 0.0         # where the current ground pound started (its fall is measured from here)
var super_jump_steer_timer := 0.0   # > 0: the super jump's sideways boost is still waiting for a direction
var super_jump_speed_mult := 1.0    # ...and this is how big it'll be
var is_wall_sliding := false
var wall_normal_x := 0.0         # +1 = wall on our left (jump pushes right), -1 = wall on our right
var is_sprinting := false

var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var wall_coyote_timer := 0.0
var wall_jump_lock_timer := 0.0
var was_on_floor := false

@onready var squash: PlayerSquash = $Squash
@onready var fists: PlayerFists = $Fists
@onready var afterimages: PlayerAfterimages = $Afterimages
@onready var body_shape: CollisionShape2D = $CollisionShape2D

const SHOCKWAVE_SCENE := preload("res://scenes/shockwave.tscn")
const HitStop := preload("res://scripts/player/hit_stop.gd")
const PlayerSlime := preload("res://scripts/player/player_slime.gd")
const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")
const PLATFORM_SINK := 2.0   # a pound sinks this far into a thin platform to fall through it

func _ready() -> void:
	# Draw the body last so the fists pass behind it when they swing back
	move_child($MainBody, -1)
	add_child(PlayerSounds.new())   # jump, landing and ground pound sounds (player_sounds.gd)
	add_child(PlayerSlime.new())    # the slime trail and splashes he leaves on the tiles (player_slime.gd)


func _physics_process(delta: float) -> void:
	_update_wall_slide(delta)
	_apply_gravity(delta)
	_count_down_timers(delta)

	if Input.is_action_just_pressed("downward") and not is_on_floor() and not is_ground_pounding \
			and not _carried_up():
		_start_ground_pound()

	if is_ground_pounding:
		# No steering: dive straight down. A jump pressed now is still buffered for a super jump.
		velocity = Vector2(0.0, ground_pound_speed)
		_buffer_jump(delta)
	else:
		_buffer_jump(delta)
		_try_jump()
		_cut_jump_short()
		_late_super_jump_boost(delta)
		if wall_jump_lock_timer > 0.0:
			wall_jump_lock_timer -= delta   # right after a wall jump you can't steer
		else:
			_run(delta)

	# move_and_slide() zeroes velocity.y on landing, so remember the fall speed first
	var fall_speed := velocity.y
	var snap := floor_snap_length
	if _try_step_up(delta):
		floor_snap_length = step_height + snap   # settle onto the step's top this move
	move_and_slide()
	floor_snap_length = snap
	if not _pound_through_platform() and not _smash_breakable_floor():
		_check_landing(fall_speed)
	_update_sprint()
	afterimages.update(delta)


# The look is updated every drawn frame, after the movement.
func _process(delta: float) -> void:
	squash.update(delta)
	fists.update(delta)


# 0 below sprint_start_speed, 1 at sprint_full_speed.
func sprint_amount() -> float:
	return clampf(inverse_lerp(sprint_start_speed, sprint_full_speed, absf(velocity.x)), 0.0, 1.0)


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return
	if is_wall_sliding:
		velocity += get_gravity() * wall_slide_gravity_scale * delta
		velocity.y = minf(velocity.y, wall_slide_max_fall)
	else:
		velocity += get_gravity() * delta


func _count_down_timers(delta: float) -> void:
	if is_on_floor():
		coyote_timer = coyote_duration
	else:
		coyote_timer -= delta
	pound_jump_timer -= delta


# Remember a jump press for a moment, so pressing just before landing still jumps.
func _buffer_jump(delta: float) -> void:
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_duration
	else:
		jump_buffer_timer -= delta


func _try_jump() -> void:
	if jump_buffer_timer <= 0.0:
		return
	if coyote_timer > 0.0:
		_jump()
	elif wall_coyote_timer > 0.0:
		_wall_jump()


func _jump() -> void:
	velocity.y = jump_velocity
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	jumped.emit()
	if pound_jump_timer > 0.0:
		_super_jump()


# Let go of jump early for a short hop.
func _cut_jump_short() -> void:
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= 0.5


# Snap up to walk_speed almost instantly, then keep holding to build up to max_speed.
func _run(delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	if dir == 0.0:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		return
	var going_same_way := signf(velocity.x) == signf(dir)
	if not going_same_way or absf(velocity.x) < walk_speed:
		velocity.x = move_toward(velocity.x, dir * walk_speed, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, dir * max_speed, build_up_accel * delta)


# Walking into a ledge no taller than step_height: lift the body up by that much
# so this frame's move carries us over it (move_and_slide then snaps us down onto
# the step). Returns true if we lifted.
func _try_step_up(delta: float) -> bool:
	if not is_on_floor() or is_ground_pounding or velocity.x == 0.0 or velocity.y < 0.0:
		return false
	var ahead := Vector2(signf(velocity.x) * maxf(absf(velocity.x) * delta, 1.0), 0.0)
	if not test_move(global_transform, ahead):
		return false   # nothing in the way
	var up := Vector2(0.0, -step_height)
	if test_move(global_transform, up):
		return false   # no headroom above us
	if test_move(global_transform.translated(up), ahead):
		return false   # still blocked higher up: a wall, not a step
	global_position += up
	return true


func _update_wall_slide(delta: float) -> void:
	# Sliding = in the air, holding into a wall (is_on_wall() is from the last move), not going up
	var dir := Input.get_axis("move_left", "move_right")
	var sliding_now := false
	if not is_on_floor() and is_on_wall() and not is_ground_pounding and velocity.y >= 0.0:
		var normal_x := signf(get_wall_normal().x)   # points away from the wall
		if dir != 0.0 and signf(dir) == -normal_x:
			sliding_now = true
			wall_normal_x = normal_x

	# Wall jumps work whenever a wall is right next to us, even without holding into it.
	# is_on_wall() only notices walls we push into, so check 1 pixel to each side.
	var touching := 0.0
	if not is_on_floor() and not is_ground_pounding:
		if test_move(global_transform, Vector2(-1, 0)):
			touching = 1.0
		elif test_move(global_transform, Vector2(1, 0)):
			touching = -1.0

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
		# No direction held: mostly straight up, small push off the wall
		velocity = Vector2(wall_normal_x * neutral_wall_jump_push, neutral_wall_jump_velocity)
		wall_jump_lock_timer = neutral_wall_jump_lock_time
	else:
		velocity = Vector2(wall_normal_x * wall_jump_push, wall_jump_velocity)
		wall_jump_lock_timer = wall_jump_lock_time
	jump_buffer_timer = 0.0
	wall_coyote_timer = 0.0
	if is_wall_sliding:
		is_wall_sliding = false
		wall_slide_ended.emit()
	wall_jumped.emit()


# Jumping right after a ground pound: the higher the pound started, the bigger the jump.
func _super_jump() -> void:
	pound_jump_timer = 0.0
	# Jump height = v^2 / 2g
	var normal_jump_height := jump_velocity * jump_velocity / (2.0 * get_gravity().y)
	var falls := pound_fall / normal_jump_height
	var t := clampf(inverse_lerp(pound_jump_min_fall, pound_jump_full_fall, falls), 0.0, 1.0)
	var height_mult := lerpf(pound_jump_minor, pound_jump_major_height, t)
	var speed_mult := lerpf(pound_jump_minor_speed, pound_jump_major_speed, t)
	# N times the height needs sqrt(N) times the launch speed
	velocity.y = jump_velocity * sqrt(height_mult)
	super_jump_speed_mult = speed_mult
	var dir := _boost_direction()
	if dir != 0.0:
		_super_jump_sideways(dir)
	else:
		# No direction yet (e.g. a jump buffered during the pound fires the moment
		# we land, before the stick is pushed): the sideways boost waits a moment.
		super_jump_steer_timer = pound_jump_steer_window
	super_jumped.emit(t)


func _super_jump_sideways(dir: float) -> void:
	super_jump_steer_timer = 0.0
	velocity.x = dir * maxf(absf(velocity.x), max_speed) * super_jump_speed_mult


# The first direction pressed shortly after a super jump without one still gets its boost.
func _late_super_jump_boost(delta: float) -> void:
	if super_jump_steer_timer <= 0.0:
		return
	super_jump_steer_timer -= delta
	var dir := signf(Input.get_axis("move_left", "move_right"))
	if dir != 0.0:
		_super_jump_sideways(dir)


# The direction being held, or the direction we're already moving. 0 if neither.
func _boost_direction() -> float:
	var dir := signf(Input.get_axis("move_left", "move_right"))
	if dir == 0.0:
		dir = signf(velocity.x)
	return dir


# The exit lift (scripts/roomSystem/exit_lift.gd) is carrying him up through a hatch, or has just
# let go while the hatch under him slams shut. No ground pound then: it would dive him straight
# back down the hatch he's coming up through (2026-12-04, soft locks).
func _carried_up() -> bool:
	var lift := get_tree().get_first_node_in_group("exit_lift")
	return lift != null and (lift.lifting or lift.settle > 0.0)


func _start_ground_pound() -> void:
	is_ground_pounding = true
	pound_start_y = global_position.y
	super_jump_steer_timer = 0.0
	velocity = Vector2(0.0, ground_pound_speed)
	ground_pound_started.emit()

# A ground pound doesn't stop on thin one-way platforms: it drops straight through.
# Only when every floor tile under Dad is a platform (half on solid ground = land).
# Returns true if it dropped through (so this frame doesn't count as a landing).
func _pound_through_platform() -> bool:
	if not is_ground_pounding or not is_on_floor():
		return false
	var on_platform := false
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y > -0.7:
			continue   # a wall, not the floor
		var layer := hit.get_collider() as TileMapLayer
		if layer == null:
			return false   # a door, a slime block, a guard...: land on it
		# Check under both feet, like the breakable-floor smash. This looks at the
		# real collision shapes there, not just the tile in the cell under each
		# foot: a prop (a desk, a computer) is stored in one cell, but its top
		# reaches over the cells next to it.
		for foot_x in [-5.0, 5.0]:
			var kind := LevelRay.tile_kind(layer, global_position + Vector2(foot_x, 7.0), collision_mask)
			if kind == LevelRay.Kind.SOLID:
				return false
			if kind == LevelRay.Kind.PLATFORM:
				on_platform = true
	if not on_platform:
		return false
	# One-way shapes ignore a body that's already inside them, so sinking in a
	# little lets the pound carry on down through it next frame.
	global_position.y += PLATFORM_SINK
	velocity = Vector2(0.0, ground_pound_speed)   # move_and_slide zeroed it; keep diving
	return true


# Pounding onto "breakable" tiles from high enough smashes them and you keep diving.
# The rest of that clump of breakable tiles then crumbles outward in every direction.
# The pound always falls at ground_pound_speed, so "hard enough" is measured by fall height.
# Returns true if anything broke (so this frame doesn't count as a landing).
func _smash_breakable_floor() -> bool:
	if not is_ground_pounding or not is_on_floor():
		return false
	if _pound_height() < break_min_fall:
		return false   # not high enough: land normally

	var smashed := false
	for i in get_slide_collision_count():
		var layer := get_slide_collision(i).get_collider() as TileMapLayer
		if layer == null or layer.tile_set == null:
			continue
		if layer.tile_set.get_custom_data_layer_by_name("breakable") < 0:
			continue   # this tileset has no "breakable" data
		# Every tile Dad is standing on breaks at once, edge to edge. If one he only
		# touches with his edge were left for the ripple, he'd land on it during the
		# hit-stop and the pound would end there. In a thick clump he falls faster than
		# the ripple spreads, so he lands on each row below in turn and smashes it too:
		# one hit-stop per row.
		var broken: Array[Vector2i] = []
		for cell in _cells_under_body(layer):
			if _is_breakable(layer, cell):
				_break_cell(layer, cell)
				broken.append(cell)
		if not broken.is_empty():
			_ripple_break(layer, broken)
			smashed = true

	if smashed:
		velocity = Vector2(0.0, ground_pound_speed)   # move_and_slide zeroed it; keep falling
		HitStop.start(get_tree(), break_hit_stop_time)
	return smashed


# The row of tiles just under Dad, from his left edge to his right edge. The edges
# reach a pixel further out: the collision margin lets him stand on a tile that his
# edge only touches (e.g. his side lined up exactly with a tile's side).
func _cells_under_body(layer: TileMapLayer) -> Array[Vector2i]:
	var box: Rect2 = body_shape.shape.get_rect()
	var left := global_position + body_shape.position + Vector2(box.position.x - 1.0, 7.0)
	var right := global_position + body_shape.position + Vector2(box.end.x + 1.0, 7.0)
	var first := layer.local_to_map(layer.to_local(left))
	var last := layer.local_to_map(layer.to_local(right))
	var cells: Array[Vector2i] = []
	for x in range(first.x, last.x + 1):
		cells.append(Vector2i(x, first.y))
	return cells


func _is_breakable(layer: TileMapLayer, cell: Vector2i) -> bool:
	var data := layer.get_cell_tile_data(cell)
	return data != null and data.get_custom_data("breakable")


func _break_cell(layer: TileMapLayer, cell: Vector2i) -> void:
	layer.erase_cell(cell)
	block_smashed.emit(layer.to_global(layer.map_to_local(cell)))


# Breaks the rest of the clump of breakable tiles joined to `cells` (side by side or
# stacked; tiles that only touch at a corner aren't joined). It spreads out from them
# one ring at a time (a breadth-first flood fill), every break_ripple_delay seconds,
# until the whole clump is gone. A broken tile is erased, so the map itself remembers
# which tiles are done. Runs on game time, so it waits out the hit stop first.
# A room with respawn_breakables puts the clump back when Dad dies; the ripple
# then has no broken tiles left to spread from, so it ends.
func _ripple_break(layer: TileMapLayer, cells: Array[Vector2i]) -> void:
	var ring := cells
	while not ring.is_empty():
		await get_tree().create_timer(break_ripple_delay, false).timeout
		if not is_instance_valid(layer) or not is_inside_tree():
			return
		var next: Array[Vector2i] = []
		for cell in ring:
			if layer.get_cell_source_id(cell) != -1:
				continue   # put back meanwhile (Dad died in a room that respawns them): stop here
			for side in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor: Vector2i = cell + side
				if _is_breakable(layer, neighbor):
					_break_cell(layer, neighbor)
					next.append(neighbor)
		ring = next


func _check_landing(fall_speed: float) -> void:
	if is_on_floor() and not was_on_floor:
		_on_landed(fall_speed)
	was_on_floor = is_on_floor()

func _spawn_shockwaves(fall_distance: float) -> void:
	for dir in [-1.0, 1.0]:
		var wave: Shockwave = SHOCKWAVE_SCENE.instantiate()
		wave.direction = dir
		wave.global_position = global_position + Vector2(0, 6);
		
		var normal_jump_height := jump_velocity * jump_velocity / (2.0 * get_gravity().y)
		var falls := fall_distance / normal_jump_height
		var t := clampf(inverse_lerp(shockwave_min_fall, shockwave_full_fall, falls), 0.0, 1.0)
		wave.max_distance = lerpf(shockwave_minor_distance, shockwave_major_distance, t);
		wave.scale.y = lerpf(1.0, 2.0, t);
		
		get_parent().add_child(wave)

func _on_landed(fall_speed: float) -> void:
	# The impact (for squash and sounds) uses landing speed
	var impact := clampf(inverse_lerp(soft_landing_speed, hard_landing_speed, fall_speed), 0.0, 1.0)
	landed.emit(impact)
	if is_ground_pounding:
		# Everything a pound earns uses how far the pound itself fell, so a pound
		# from a tiny hop (or started just above the floor) earns only a little
		var pound_height := _pound_height()
		is_ground_pounding = false
		pound_jump_timer = pound_jump_window
		pound_fall = pound_height
		_spawn_shockwaves(pound_height)
		ground_pound_landed.emit()


# How far the current ground pound has fallen since it started, in pixels.
# Dropping through platforms and smashing blocks doesn't restart it.
func _pound_height() -> float:
	return maxf(global_position.y - pound_start_y, 0.0)


func _update_sprint() -> void:
	var sprinting_now := sprint_amount() > 0.0
	if sprinting_now == is_sprinting:
		return
	is_sprinting = sprinting_now
	if is_sprinting:
		sprint_started.emit()
	else:
		sprint_ended.emit()
