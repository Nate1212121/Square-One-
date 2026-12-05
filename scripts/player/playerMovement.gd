class_name PlayerMovement
extends CharacterBody2D

signal jumped
signal landed(impact: float)
signal ground_pound_started
signal ground_pound_landed
signal super_jumped(strength: float)
signal wall_jumped
signal block_smashed(world_pos: Vector2)

@export var walk_speed := 100.0
@export var max_speed := 170.0
@export var accel := 2200.0
@export var build_up_accel := 80.0
@export var friction := 3000.0
@export var jump_velocity := -255.0
@export var coyote_duration := 0.1
@export var jump_buffer_duration := 0.12
@export var sprint_start_speed := 130.0
@export var sprint_full_speed := 155.0
@export var soft_landing_speed := 150.0
@export var hard_landing_speed := 800.0
@export var step_height := 4.0

@export_group("Ground Pound")
@export var ground_pound_speed := 800.0
@export var pound_jump_window := 0.20
@export var pound_jump_min_fall := 1.5
@export var pound_jump_full_fall := 5.0
@export var pound_jump_minor := 1.3
@export var pound_jump_minor_speed := 1.1
@export var pound_jump_major_height := 3.0
@export var pound_jump_major_speed := 1.5
@export var pound_jump_steer_window := 0.03
@export var shockwave_min_fall := 1.0
@export var shockwave_full_fall := 5.0
@export var shockwave_minor_distance := 30
@export var shockwave_major_distance := 150

@export_group("Breakable Blocks")
@export var break_min_fall := 96.0
@export var break_hit_stop_time := 0.05
@export var break_ripple_delay := 0.03

@export_group("Wall Slide & Jump")
@export var wall_slide_gravity_scale := 0.1
@export var wall_slide_max_fall := 60.0
@export var wall_jump_velocity := -275.0
@export var wall_jump_push := 165.0
@export var wall_jump_lock_time := 0.10
@export var wall_coyote_duration := 0.1
@export var neutral_wall_jump_velocity := -250.0
@export var neutral_wall_jump_push := 80.0
@export var neutral_wall_jump_lock_time := 0.06


var is_ground_pounding := false
var pound_jump_timer := 0.0
var pound_fall := 0.0
var pound_start_y := 0.0
var super_jump_steer_timer := 0.0
var super_jump_speed_mult := 1.0
var is_wall_sliding := false
var wall_normal_x := 0.0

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
const PLATFORM_SINK := 2.0

func _ready() -> void:
	move_child($MainBody, -1)
	add_child(PlayerSounds.new())
	add_child(PlayerSlime.new())


func _physics_process(delta: float) -> void:
	_update_wall_slide(delta)
	_apply_gravity(delta)
	_count_down_timers(delta)

	if Input.is_action_just_pressed("downward") and not is_on_floor() and not is_ground_pounding \
			and not _carried_up():
		_start_ground_pound()

	if is_ground_pounding:
		velocity = Vector2(0.0, ground_pound_speed)
		_buffer_jump(delta)
	else:
		_buffer_jump(delta)
		_try_jump()
		_cut_jump_short()
		_late_super_jump_boost(delta)
		if wall_jump_lock_timer > 0.0:
			wall_jump_lock_timer -= delta
		else:
			_run(delta)

	var fall_speed := velocity.y
	var snap := floor_snap_length
	if _try_step_up(delta):
		floor_snap_length = step_height + snap
	move_and_slide()
	floor_snap_length = snap
	if not _pound_through_platform() and not _smash_breakable_floor():
		_check_landing(fall_speed)
	afterimages.update(delta)


func _process(delta: float) -> void:
	squash.update(delta)
	fists.update(delta)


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


func _cut_jump_short() -> void:
	if Input.is_action_just_released("jump") and velocity.y < 0.0:
		velocity.y *= 0.5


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


func _try_step_up(delta: float) -> bool:
	if not is_on_floor() or is_ground_pounding or velocity.x == 0.0 or velocity.y < 0.0:
		return false
	var ahead := Vector2(signf(velocity.x) * maxf(absf(velocity.x) * delta, 1.0), 0.0)
	if not test_move(global_transform, ahead):
		return false
	var up := Vector2(0.0, -step_height)
	if test_move(global_transform, up):
		return false
	if test_move(global_transform.translated(up), ahead):
		return false
	global_position += up
	return true


func _update_wall_slide(delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	var sliding_now := false
	if not is_on_floor() and is_on_wall() and not is_ground_pounding and velocity.y >= 0.0:
		var normal_x := signf(get_wall_normal().x)
		if dir != 0.0 and signf(dir) == -normal_x:
			sliding_now = true
			wall_normal_x = normal_x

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


func _wall_jump() -> void:
	if Input.get_axis("move_left", "move_right") == 0.0:
		velocity = Vector2(wall_normal_x * neutral_wall_jump_push, neutral_wall_jump_velocity)
		wall_jump_lock_timer = neutral_wall_jump_lock_time
	else:
		velocity = Vector2(wall_normal_x * wall_jump_push, wall_jump_velocity)
		wall_jump_lock_timer = wall_jump_lock_time
	jump_buffer_timer = 0.0
	wall_coyote_timer = 0.0
	if is_wall_sliding:
		is_wall_sliding = false
	wall_jumped.emit()


func _super_jump() -> void:
	pound_jump_timer = 0.0
	var normal_jump_height := jump_velocity * jump_velocity / (2.0 * get_gravity().y)
	var falls := pound_fall / normal_jump_height
	var t := clampf(inverse_lerp(pound_jump_min_fall, pound_jump_full_fall, falls), 0.0, 1.0)
	var height_mult := lerpf(pound_jump_minor, pound_jump_major_height, t)
	var speed_mult := lerpf(pound_jump_minor_speed, pound_jump_major_speed, t)
	velocity.y = jump_velocity * sqrt(height_mult)
	super_jump_speed_mult = speed_mult
	var dir := _boost_direction()
	if dir != 0.0:
		_super_jump_sideways(dir)
	else:
		super_jump_steer_timer = pound_jump_steer_window
	super_jumped.emit(t)


func _super_jump_sideways(dir: float) -> void:
	super_jump_steer_timer = 0.0
	velocity.x = dir * maxf(absf(velocity.x), max_speed) * super_jump_speed_mult


func _late_super_jump_boost(delta: float) -> void:
	if super_jump_steer_timer <= 0.0:
		return
	super_jump_steer_timer -= delta
	var dir := signf(Input.get_axis("move_left", "move_right"))
	if dir != 0.0:
		_super_jump_sideways(dir)


func _boost_direction() -> float:
	var dir := signf(Input.get_axis("move_left", "move_right"))
	if dir == 0.0:
		dir = signf(velocity.x)
	return dir


func _carried_up() -> bool:
	var lift := get_tree().get_first_node_in_group("exit_lift")
	return lift != null and (lift.lifting or lift.settle > 0.0)


func _start_ground_pound() -> void:
	is_ground_pounding = true
	pound_start_y = global_position.y
	super_jump_steer_timer = 0.0
	velocity = Vector2(0.0, ground_pound_speed)
	ground_pound_started.emit()

func _pound_through_platform() -> bool:
	if not is_ground_pounding or not is_on_floor():
		return false
	var on_platform := false
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y > -0.7:
			continue
		var layer := hit.get_collider() as TileMapLayer
		if layer == null:
			return false
		for foot_x in [-5.0, 5.0]:
			var kind := LevelRay.tile_kind(layer, global_position + Vector2(foot_x, 7.0), collision_mask)
			if kind == LevelRay.Kind.SOLID:
				return false
			if kind == LevelRay.Kind.PLATFORM:
				on_platform = true
	if not on_platform:
		return false
	global_position.y += PLATFORM_SINK
	velocity = Vector2(0.0, ground_pound_speed)
	return true


func _smash_breakable_floor() -> bool:
	if not is_ground_pounding or not is_on_floor():
		return false
	if _pound_height() < break_min_fall:
		return false

	var smashed := false
	for i in get_slide_collision_count():
		var layer := get_slide_collision(i).get_collider() as TileMapLayer
		if layer == null or layer.tile_set == null:
			continue
		if layer.tile_set.get_custom_data_layer_by_name("breakable") < 0:
			continue
		var broken: Array[Vector2i] = []
		for cell in _cells_under_body(layer):
			if _is_breakable(layer, cell):
				_break_cell(layer, cell)
				broken.append(cell)
		if not broken.is_empty():
			_ripple_break(layer, broken)
			smashed = true

	if smashed:
		velocity = Vector2(0.0, ground_pound_speed)
		HitStop.start(get_tree(), break_hit_stop_time)
	return smashed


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


func _ripple_break(layer: TileMapLayer, cells: Array[Vector2i]) -> void:
	var ring := cells
	while not ring.is_empty():
		await get_tree().create_timer(break_ripple_delay, false).timeout
		if not is_instance_valid(layer) or not is_inside_tree():
			return
		var next: Array[Vector2i] = []
		for cell in ring:
			if layer.get_cell_source_id(cell) != -1:
				continue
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
	var impact := clampf(inverse_lerp(soft_landing_speed, hard_landing_speed, fall_speed), 0.0, 1.0)
	landed.emit(impact)
	if is_ground_pounding:
		var pound_height := _pound_height()
		is_ground_pounding = false
		pound_jump_timer = pound_jump_window
		pound_fall = pound_height
		_spawn_shockwaves(pound_height)
		ground_pound_landed.emit()


func _pound_height() -> float:
	return maxf(global_position.y - pound_start_y, 0.0)
