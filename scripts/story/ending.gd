class_name Ending
extends Node2D
# The ending on the tower top (Ending node in tower_top.tscn): fall down the gap, bounce
# off slime blocks to the far side, the guards can't reach you, then "the end.".

const SLIME_BLOCK := preload("res://assets/TEMP/sprites/slime_block.png")
const TILES := preload("res://assets/TEMP/tile sets/dungeon_tileset.tres")
const CAPTION_SCREEN := preload("res://scenes/story/caption_screen.tscn")
const TITLE_SCENE := "res://scenes/ui/title.tscn"

# Columns and rows are tiles (16 px) in the room's own coordinates (25 x 14 tiles)
const GAP_FIRST_COL := 13
const GAP_LAST_COL := 19
const LEDGE_ROW := 9                # the far side's surface row (higher than any jump from the roof)
const LANDING_COL := 22             # where you land on the far side
const ROOF_ROW := 13                # the roof you walk on
const GROUND_Y := 224.0             # world y of the ground at the foot of the tower
const EXTRA_DROP := 3000.0          # the gap goes this much deeper than the foot of the tower
const FALL_SPEED := 500.0           # top falling speed (px/s)
const FALL_SPEEDUP_TIME := 0.5      # seconds to reach that speed after going over the edge
const LAUNCH_TIME := 2.0            # seconds to bounce back up
const GUARD_COUNT := 6

const BOUNCE_SOUND := preload("res://assets/sound effects/spring.wav")
const CRASH_SOUND := preload("res://assets/sound effects/crash.wav")
const HOP_SOUND := preload("res://assets/sound effects/jump.wav")

enum { WAITING, ON_TOP, FALLING, CUTSCENE }

var state := WAITING
var room: Node2D            # the tower top (our parent)
var player: CharacterBody2D
var cam: Camera2D
var ground_row := 0         # tile row of the ground, in our coordinates
var blocks: Array[Sprite2D] = []


func _ready() -> void:
	room = get_parent()


func _physics_process(_delta: float) -> void:
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		return
	match state:
		WAITING:
			if room.get_world_rect().has_point(player.global_position):
				_arrive()
		ON_TOP:
			if _is_over_gap(player.global_position - global_position):
				_fall()
			elif _off_the_roof():
				_back_onto_the_roof()


func _process(_delta: float) -> void:
	# We drive the camera during the fall
	if state == FALLING and cam:
		cam.global_position = player.global_position.round()


# Out over the gap, and lower than the far ledge (so no jump makes it).
func _is_over_gap(local: Vector2) -> bool:
	var past_left_edge := local.x > GAP_FIRST_COL * 16.0 + 6.0
	var before_right_edge := local.x < (GAP_LAST_COL + 1) * 16.0 - 6.0
	return past_left_edge and before_right_edge and local.y > LEDGE_ROW * 16.0


# Off the roof some other way than the gap: over the low wall at its left end, or back down
# the hatch (the rooms under it are gone by now). R and the pause menu are off up here, so
# nothing else would ever stop his fall (2026-12-04, soft locks).
func _off_the_roof() -> bool:
	var rect: Rect2 = room.get_world_rect()
	var at := player.global_position
	return at.x < rect.position.x or at.x > rect.end.x or at.y > rect.end.y


# Back onto the roof, where he came up.
func _back_onto_the_roof() -> void:
	var start := room.get_node_or_null("PlayerStart") as Node2D
	player.global_position = start.global_position if start else room.get_world_rect().get_center()
	player.velocity = Vector2.ZERO
	if "is_ground_pounding" in player:
		player.is_ground_pounding = false
	var view := get_viewport().get_camera_2d()
	if view and "has_room" in view:
		view.has_room = false   # (the room camera snaps back, like after a death)


# --- 1. On the roof -------------------------------------------------------------

func _arrive() -> void:
	state = ON_TOP
	get_tree().call_group("story_director", "end_climb")
	_clear_tower_below()
	ground_row = int((GROUND_Y + EXTRA_DROP - global_position.y) / 16.0) - 1
	_add_night_sky()
	_add_stars()
	_add_tower_walls()
	_add_slime_blocks()


# Clear the rest of the tower so the drop down the side is free.
func _clear_tower_below() -> void:
	for other in get_tree().get_nodes_in_group("rooms"):
		if other != room:
			other.queue_free()


# The drop is only for looks: the fall itself is scripted.
func _add_night_sky() -> void:
	var sky := ColorRect.new()
	sky.color = Color(0.06, 0.055, 0.11)
	sky.position = Vector2(-400, -300)
	sky.size = Vector2(1200, ground_row * 16.0 + 700.0)
	sky.z_index = -20
	add_child(sky)


func _add_stars() -> void:
	for i in 40:
		var star := ColorRect.new()
		star.color = Color(1, 1, 1, randf_range(0.3, 0.9))
		star.size = Vector2.ONE
		star.position = Vector2(randf_range(-200, 600), randf_range(-250, 110))
		star.z_index = -19
		add_child(star)


# Our tower's outside wall, the far tower, and the ground at the bottom of the gap.
func _add_tower_walls() -> void:
	var walls := TileMapLayer.new()
	walls.tile_set = TILES
	walls.collision_enabled = false
	walls.z_index = -1
	add_child(walls)
	for row in range(14, ground_row):
		walls.set_cell(Vector2i(GAP_FIRST_COL - 2, row), 0, Vector2i(2, 2))
		walls.set_cell(Vector2i(GAP_FIRST_COL - 1, row), 0, Vector2i(3, 2))   # our tower's outside wall
		walls.set_cell(Vector2i(GAP_LAST_COL + 1, row), 0, Vector2i(1, 2))    # the far tower's wall
		for col in range(GAP_LAST_COL + 2, GAP_LAST_COL + 6):
			walls.set_cell(Vector2i(col, row), 0, Vector2i(2, 2))
	for col in range(GAP_FIRST_COL - 6, GAP_LAST_COL + 8):
		walls.set_cell(Vector2i(col, ground_row), 0, Vector2i(2, 1))           # the ground
		walls.set_cell(Vector2i(col, ground_row + 1), 0, Vector2i(2, 2))


func _add_slime_blocks() -> void:
	for col in range(GAP_FIRST_COL, GAP_LAST_COL + 1):
		var block := Sprite2D.new()
		block.texture = SLIME_BLOCK
		block.centered = false
		block.offset = Vector2(-8, -16)    # squash from the bottom
		block.position = Vector2(col * 16.0 + 8.0, ground_row * 16.0 + 16.0)
		add_child(block)
		blocks.append(block)


# --- 2. The fall and the bounce -------------------------------------------------

func _fall() -> void:
	state = FALLING
	_freeze_player()
	cam = get_viewport().get_camera_2d()
	if cam:
		cam.set_physics_process(false)   # the room camera would stop at the room's edge
		cam.offset = Vector2.ZERO
	await _fall_to_the_ground()
	await _splat_on_the_blocks()
	await _bounce_to_the_far_side()
	if cam:
		cam.set_physics_process(true)   # back to framing the room
	state = CUTSCENE
	_cutscene()


# Speed up to FALL_SPEED, then keep falling at that speed all the way down.
func _fall_to_the_ground() -> void:
	var left_x := global_position.x + GAP_FIRST_COL * 16.0 + 8.0
	var right_x := global_position.x + (GAP_LAST_COL + 1) * 16.0 - 8.0
	var x := clampf(player.global_position.x, left_x, right_x)
	var ground := global_position.y + ground_row * 16.0 - 6.0
	var speedup_drop := 0.5 * FALL_SPEED * FALL_SPEEDUP_TIME
	var tween := create_tween()
	tween.tween_property(player, "scale", Vector2(0.8, 1.3), 0.3)
	tween.parallel().tween_property(player, "global_position", Vector2(x, player.global_position.y + speedup_drop),
		FALL_SPEEDUP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(player, "global_position:y", ground,
		maxf(ground - player.global_position.y - speedup_drop, 0.0) / FALL_SPEED)
	await tween.finished


func _splat_on_the_blocks() -> void:
	CutsceneTools.play_sound(self, BOUNCE_SOUND, 0.6)
	CutsceneTools.play_sound(self, CRASH_SOUND, 1.4)
	CutsceneTools.shake_camera(self, 6.0)
	player.scale = Vector2(1.6, 0.45)
	for block in blocks:
		var squish := block.create_tween()
		block.scale = Vector2(1.2, 0.55)
		squish.tween_property(block, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.15).timeout


# All the way back up, over to the far side, and down onto it.
func _bounce_to_the_far_side() -> void:
	CutsceneTools.play_sound(self, BOUNCE_SOUND, 1.0)
	var land := global_position + Vector2(LANDING_COL * 16.0 + 8.0, LEDGE_ROW * 16.0 - 6.0)
	var up := create_tween().set_parallel()
	up.tween_property(player, "scale", Vector2(0.75, 1.4), 0.2)
	up.tween_property(player, "global_position:y", land.y - 40.0, LAUNCH_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	up.tween_property(player, "global_position:x", land.x, LAUNCH_TIME * 0.45) \
		.set_delay(LAUNCH_TIME * 0.55).set_trans(Tween.TRANS_SINE)
	await up.finished

	var down := create_tween()
	down.tween_property(player, "scale", Vector2.ONE, 0.2)
	down.parallel().tween_property(player, "global_position:y", land.y, 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await down.finished
	player.scale = Vector2(1.3, 0.75)
	create_tween().tween_property(player, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- 3. They can't reach you ----------------------------------------------------

func _cutscene() -> void:
	await get_tree().create_timer(0.8).timeout
	var door := _burst_the_hatch()
	await _guards_pour_out(door)
	await get_tree().create_timer(0.5).timeout
	await _celebrate()
	await get_tree().create_timer(0.6).timeout
	_the_end()


# The hatch you came up through bursts open. Returns where its middle was.
func _burst_the_hatch() -> Vector2:
	var hatch := room.get_node_or_null("EntranceHatch") as Node2D
	var door := Vector2(5.5 * 16.0, 13.0 * 16.0)
	if hatch:
		var half_width := 24.0
		if hatch.has_method("get_gap_size"):
			half_width = hatch.get_gap_size().x / 2.0
		door = hatch.position + Vector2(half_width, 0)
		hatch.hide()
		hatch.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in hatch.find_children("*", "CollisionShape2D", true, false):
			shape.set_deferred("disabled", true)
	CutsceneTools.throw_debris(self, door, 20.0, 5)
	CutsceneTools.play_sound(self, CRASH_SOUND, 1.0)
	CutsceneTools.shake_camera(self, 5.0)
	return door


# The guards jump out onto the roof and rush to the edge; the last one runs right off it.
func _guards_pour_out(door: Vector2) -> void:
	var edge := GAP_FIRST_COL * 16.0 - 8.0
	for i in GUARD_COUNT:
		var guard := CutsceneTools.guard_puppet()
		guard.position = door + Vector2(0, 8)
		add_child(guard)
		var is_last := i == GUARD_COUNT - 1
		var spot := Vector2(randf_range(edge - 120.0, edge - 4.0), ROOF_ROW * 16.0 - 6.0)
		if is_last:
			spot.x = edge - 2.0
		var from := guard.position
		var peak := Vector2((from.x + spot.x) / 2.0, minf(from.y, spot.y) - randf_range(40, 70))
		var jump := guard.create_tween()
		jump.tween_method(_move_on_arc.bind(guard, from, peak, spot), 0.0, 1.0, 0.55)
		if is_last:
			jump.tween_property(guard, "position:x", spot.x + 30.0, 0.35)
			jump.tween_callback(_fall_off.bind(guard))
		else:
			jump.tween_callback(_rage.bind(guard))
		await get_tree().create_timer(0.15).timeout


# Position on an arc (a quadratic bezier) at t = 0..1.
func _move_on_arc(t: float, guard: Node2D, from: Vector2, peak: Vector2, to: Vector2) -> void:
	guard.position = from.lerp(peak, t).lerp(peak.lerp(to, t), t)


# A guard at the edge hops up and down, furious.
func _rage(guard: Node2D) -> void:
	var y := guard.position.y
	var tween := guard.create_tween().set_loops()
	tween.tween_interval(randf_range(0.0, 0.2))
	tween.tween_property(guard, "position:y", y - randf_range(5, 9), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(guard, "position:y", y, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# The guard that charged off the edge drops down the gap.
func _fall_off(guard: Node2D) -> void:
	var tween := guard.create_tween().set_parallel()
	tween.tween_property(guard, "position:y", guard.position.y + 260.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(guard, "rotation", 6.0, 1.2)
	tween.chain().tween_callback(guard.queue_free)


# You hop up and down 8 times, wiggling.
func _celebrate() -> void:
	for i in 8:
		CutsceneTools.play_sound(self, HOP_SOUND, 1.2 + (i % 2) * 0.15)
		var tilt := 0.3
		if i % 2 == 1:
			tilt = -0.3
		var y := player.position.y
		var hop := create_tween()
		hop.tween_property(player, "position:y", y - 14.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.parallel().tween_property(player, "rotation", tilt, 0.18)
		hop.tween_property(player, "position:y", y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		hop.parallel().tween_property(player, "rotation", 0.0, 0.18)
		hop.tween_property(player, "scale", Vector2(1.3, 0.75), 0.05)
		hop.tween_property(player, "scale", Vector2.ONE, 0.1)
		await hop.finished


# --- 4. The end -----------------------------------------------------------------

func _the_end() -> void:
	var screen: CaptionScreen = CAPTION_SCREEN.instantiate()
	screen.layer = 50
	add_child(screen)
	screen.black.color = Color(0, 0, 0, 0)
	await screen.fade_out(1.0).finished
	await screen.type_caption("the end.", 0.5).finished
	await get_tree().create_timer(3.0).timeout
	get_tree().change_scene_to_file(TITLE_SCENE)


# The player stops moving (and can't be killed) for the rest of the ending.
func _freeze_player() -> void:
	player.velocity = Vector2.ZERO
	player.set_meta("dying", true)
	player.process_mode = Node.PROCESS_MODE_DISABLED
