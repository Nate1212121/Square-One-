class_name Ending
extends Node2D

const CUSHION := preload("res://assets/sprites/story/air_cushion.png")
const TROPHY := preload("res://assets/sprites/office/trophy.png")
const GLINT := preload("res://assets/sprites/story/glint.png")
const CITY_COLOR := Color(0.145, 0.227, 0.369)
const TILES := preload("res://assets/tile sets/office_tileset.tres")
const WALL_SOURCE := 9
const CAPTION_SCREEN := preload("res://scenes/story/caption_screen.tscn")
const TITLE_SCENE := "res://scenes/ui/title.tscn"

const GAP_FIRST_COL := 13
const GAP_LAST_COL := 19
const LEDGE_ROW := 9
const LANDING_COL := 22
const ROOF_ROW := 13
const GROUND_Y := 224.0
const EXTRA_DROP := 600.0
const FALL_SPEED := 700.0
const FALL_SPEEDUP_TIME := 0.5
const LAUNCH_TIME := 2.0
const GUARD_COUNT := 6

const BOUNCE_SOUND := preload("res://assets/sound effects/spring.wav")
const CRASH_SOUND := preload("res://assets/sound effects/crash.wav")
const HOP_SOUND := preload("res://assets/sound effects/jump.wav")
const CLOSE_UP_ZOOM := Vector2(3, 3)
const HOLD_TIME := 1.2
const HELD_LOW := 4.0
const HELD_HIGH := -11.0
const GRIP_X := 6.5
const GRIP_UP := 3.5

enum { WAITING, ON_TOP, FALLING, CUTSCENE }

var state := WAITING
var room: Node2D
var player: CharacterBody2D
var cam: Camera2D
var ground_row := 0
var cushion: Sprite2D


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
	if state == FALLING and cam:
		cam.global_position = player.global_position.round()


func _is_over_gap(local: Vector2) -> bool:
	var past_left_edge := local.x > GAP_FIRST_COL * 16.0 + 6.0
	var before_right_edge := local.x < (GAP_LAST_COL + 1) * 16.0 - 6.0
	return past_left_edge and before_right_edge and local.y > LEDGE_ROW * 16.0


func _off_the_roof() -> bool:
	var rect: Rect2 = room.get_world_rect()
	var at := player.global_position
	return at.x < rect.position.x or at.x > rect.end.x or at.y > rect.end.y


func _back_onto_the_roof() -> void:
	var start := room.get_node_or_null("PlayerStart") as Node2D
	player.global_position = start.global_position if start else room.get_world_rect().get_center()
	player.velocity = Vector2.ZERO
	if "is_ground_pounding" in player:
		player.is_ground_pounding = false
	var view := get_viewport().get_camera_2d()
	if view and "has_room" in view:
		view.has_room = false


func _arrive() -> void:
	state = ON_TOP
	get_tree().call_group("story_director", "end_climb")
	_clear_tower_below()
	ground_row = int((GROUND_Y + EXTRA_DROP - global_position.y) / 16.0) - 1
	_add_city_below()
	_add_tower_walls()
	_add_cushion()


func _clear_tower_below() -> void:
	for other in get_tree().get_nodes_in_group("rooms"):
		if other != room:
			other.queue_free()


func _add_city_below() -> void:
	var city := ColorRect.new()
	city.color = CITY_COLOR
	city.position = Vector2(-400, 223)
	city.size = Vector2(1200, ground_row * 16.0 + 200.0)
	city.z_index = -20
	add_child(city)


func _add_tower_walls() -> void:
	var walls := TileMapLayer.new()
	walls.tile_set = TILES
	walls.collision_enabled = false
	walls.z_index = -1
	add_child(walls)
	var blocks := {}
	for row in range(14, ground_row):
		for col in range(GAP_FIRST_COL - 14, GAP_FIRST_COL):
			blocks[Vector2i(col, row)] = true
		for col in range(GAP_LAST_COL + 1, GAP_LAST_COL + 15):
			blocks[Vector2i(col, row)] = true
	for row in range(ground_row, ground_row + 8):
		for col in range(GAP_FIRST_COL - 14, GAP_LAST_COL + 15):
			blocks[Vector2i(col, row)] = true
	var cells := {}
	for block in blocks:
		for i in 2:
			for j in 2:
				cells[block * 2 + Vector2i(i, j)] = true
	for cell in cells:
		walls.set_cell(cell, WALL_SOURCE, _wall_tile(cells, cell))


func _wall_tile(cells: Dictionary, c: Vector2i) -> Vector2i:
	var n := _wall_at(cells, c + Vector2i(0, -1))
	var s := _wall_at(cells, c + Vector2i(0, 1))
	var e := _wall_at(cells, c + Vector2i(1, 0))
	var w := _wall_at(cells, c + Vector2i(-1, 0))
	if n and s and e and w:
		if not _wall_at(cells, c + Vector2i(1, 1)):
			return Vector2i(4, 0)
		if not _wall_at(cells, c + Vector2i(-1, 1)):
			return Vector2i(5, 0)
		if not _wall_at(cells, c + Vector2i(1, -1)):
			return Vector2i(4, 1)
		if not _wall_at(cells, c + Vector2i(-1, -1)):
			return Vector2i(5, 1)
		return Vector2i(1, 1)
	var x := 0 if not w else (2 if not e else 1)
	var y := 0 if not n else (2 if not s else 1)
	return Vector2i(x, y)


func _wall_at(cells: Dictionary, c: Vector2i) -> bool:
	if cells.has(c):
		return true
	return c.y < 14 * 2 and (c.x < GAP_FIRST_COL * 2 or c.x >= (GAP_LAST_COL + 1) * 2)


func _add_cushion() -> void:
	cushion = Sprite2D.new()
	cushion.texture = CUSHION
	cushion.offset = Vector2(0, -CUSHION.get_height() / 2.0)
	cushion.position = Vector2((GAP_FIRST_COL + GAP_LAST_COL + 1) * 8.0, ground_row * 16.0 + 16.0)
	add_child(cushion)


func _fall() -> void:
	state = FALLING
	_freeze_player()
	cam = get_viewport().get_camera_2d()
	if cam:
		cam.set_physics_process(false)
		cam.offset = Vector2.ZERO
	await _fall_to_the_ground()
	await _splat_on_the_cushion()
	await _bounce_to_the_far_side()
	if cam:
		cam.set_physics_process(true)
	state = CUTSCENE
	_cutscene()


func _fall_to_the_ground() -> void:
	var left_x := global_position.x + GAP_FIRST_COL * 16.0 + 8.0
	var right_x := global_position.x + (GAP_LAST_COL + 1) * 16.0 - 8.0
	var x := clampf(player.global_position.x, left_x, right_x)
	var ground := global_position.y + cushion.position.y - CUSHION.get_height() - 6.0
	var speedup_drop := 0.5 * FALL_SPEED * FALL_SPEEDUP_TIME
	var tween := create_tween()
	tween.tween_property(player, "scale", Vector2(0.8, 1.3), 0.3)
	tween.parallel().tween_property(player, "global_position", Vector2(x, player.global_position.y + speedup_drop),
		FALL_SPEEDUP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(player, "global_position:y", ground,
		maxf(ground - player.global_position.y - speedup_drop, 0.0) / FALL_SPEED)
	await tween.finished


func _splat_on_the_cushion() -> void:
	CutsceneTools.play_sound(self, BOUNCE_SOUND, 0.6)
	CutsceneTools.play_sound(self, CRASH_SOUND, 1.4)
	CutsceneTools.shake_camera(self, 6.0)
	player.scale = Vector2(1.6, 0.45)
	cushion.scale = Vector2(1.08, 0.5)
	var squish := cushion.create_tween()
	squish.tween_property(cushion, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.15).timeout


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


func _cutscene() -> void:
	await get_tree().create_timer(0.8).timeout
	var door := _burst_the_hatch()
	await _guards_pour_out(door)
	await get_tree().create_timer(0.5).timeout
	await _hold_up_the_trophy()
	await get_tree().create_timer(HOLD_TIME).timeout
	_the_end()


func _burst_the_hatch() -> Vector2:
	var hatch := room.get_node_or_null("EntranceHatch") as Node2D
	var door := Vector2(5.5 * 16.0, 13.0 * 16.0)
	if hatch:
		var half_width := 24.0
		if hatch.get("size_tiles") != null:
			half_width = hatch.get("size_tiles") * 8.0
		door = hatch.position + Vector2(half_width, 0)
		hatch.hide()
		hatch.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in hatch.find_children("*", "CollisionShape2D", true, false):
			shape.set_deferred("disabled", true)
	CutsceneTools.throw_debris(self, door, 20.0, 5)
	CutsceneTools.play_sound(self, CRASH_SOUND, 1.0)
	CutsceneTools.shake_camera(self, 5.0)
	return door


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


func _move_on_arc(t: float, guard: Node2D, from: Vector2, peak: Vector2, to: Vector2) -> void:
	guard.position = from.lerp(peak, t).lerp(peak.lerp(to, t), t)


func _rage(guard: Node2D) -> void:
	var y := guard.position.y
	var tween := guard.create_tween().set_loops()
	tween.tween_interval(randf_range(0.0, 0.2))
	tween.tween_property(guard, "position:y", y - randf_range(5, 9), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(guard, "position:y", y, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _fall_off(guard: Node2D) -> void:
	var tween := guard.create_tween().set_parallel()
	tween.tween_property(guard, "position:y", guard.position.y + 260.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(guard, "rotation", 6.0, 1.2)
	tween.chain().tween_callback(guard.queue_free)


func _hold_up_the_trophy() -> void:
	_zoom_in()
	var fists := _bring_the_kids_home()
	var body := player.get_node_or_null("MainBody") as Node2D
	await get_tree().create_timer(0.3).timeout
	var trophy := Sprite2D.new()
	trophy.texture = TROPHY
	trophy.offset = Vector2(0, -TROPHY.get_height() / 2.0)
	trophy.position = Vector2(0, HELD_LOW)
	trophy.scale = Vector2.ZERO
	trophy.z_index = 1
	player.add_child(trophy)

	Sfx.play(self, "trophy_gulp", 1.6)
	if body:
		body.scale = Vector2(1.3, 0.8)
	var grab := create_tween().set_parallel()
	if body:
		grab.tween_property(body, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	grab.tween_property(trophy, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for fist in fists:
		grab.tween_property(fist, "position", _grip(fist, HELD_LOW), 0.2)
	await grab.finished
	await get_tree().create_timer(0.25).timeout

	CutsceneTools.play_sound(self, HOP_SOUND, 0.9)
	var lift := create_tween().set_parallel()
	lift.tween_property(trophy, "position:y", HELD_HIGH, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for fist in fists:
		lift.tween_property(fist, "position", _grip(fist, HELD_HIGH), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if body:
		lift.tween_property(body, "scale", Vector2(0.85, 1.2), 0.1)
		lift.chain().tween_property(body, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await lift.finished

	Sfx.play(self, "trophy_chime")
	var glint := Sprite2D.new()
	glint.texture = GLINT
	glint.hframes = 2
	glint.position = Vector2(-4, HELD_HIGH - 15.0)
	glint.z_index = 3
	player.add_child(glint)
	for f in [0, 1, 0]:
		glint.frame = f
		await get_tree().create_timer(0.08).timeout
	glint.queue_free()


func _zoom_in() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null or not "target" in camera:
		return
	var look := Node2D.new()
	add_child(look)
	look.global_position = player.global_position + Vector2(0, -12)
	camera.target = look
	create_tween().tween_property(camera, "zoom", CLOSE_UP_ZOOM, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _bring_the_kids_home() -> Array[Polygon2D]:
	var thrower := player.get_node_or_null("HandThrower")
	if thrower:
		thrower.bring_all_home()
	var fists: Array[Polygon2D] = []
	for fist_name in ["LeftFist", "RightFist"]:
		var fist := player.get_node_or_null(fist_name) as Polygon2D
		if fist:
			fist.z_index = 2
			fists.append(fist)
	return fists


func _grip(fist: Node2D, trophy_bottom: float) -> Vector2:
	var side := -1.0 if fist.name == "LeftFist" else 1.0
	return Vector2(side * GRIP_X, trophy_bottom - GRIP_UP)


func _the_end() -> void:
	var screen: CaptionScreen = CAPTION_SCREEN.instantiate()
	screen.layer = 50
	add_child(screen)
	screen.black.color = Color(0, 0, 0, 0)
	await screen.fade_out(1.0).finished
	await screen.type_caption("the end.", 0.5).finished
	await get_tree().create_timer(0.8).timeout
	_show_stats(screen)
	await get_tree().create_timer(4.5).timeout
	get_tree().change_scene_to_file(TITLE_SCENE)


func _show_stats(screen: CaptionScreen) -> void:
	var time := StoryDirector.run_time
	var best := GameSettings.best_time
	var retries := StoryDirector.run_retries
	var lines := "time %s\nbounced back %d time%s" % [_clock(time), retries, "" if retries == 1 else "s"]
	if StoryDirector.run_skipped:
		lines += "\n(floor select: no best time)"
	elif best <= 0.0 or time < best:
		lines += "\nnew best!" if best > 0.0 else ""
		GameSettings.best_time = time
		GameSettings.save_settings()
	else:
		lines += "\nbest %s" % _clock(best)
	var stats := Label.new()
	stats.text = lines
	stats.set_anchors_preset(Control.PRESET_FULL_RECT)
	stats.offset_top = 84.0
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stats.add_theme_color_override("font_color", Color(0.78, 0.76, 0.7))
	stats.modulate.a = 0.0
	screen.caption.get_parent().add_child(stats)
	stats.create_tween().tween_property(stats, "modulate:a", 1.0, 0.6)


static func _clock(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d" % [s / 60, s % 60]


func _freeze_player() -> void:
	for aim in player.find_children("*", "HandAim", true, false):
		if aim.aiming:
			aim.stop_aiming()
			aim.queue_redraw()
	player.velocity = Vector2.ZERO
	player.set_meta("dying", true)
	player.process_mode = Node.PROCESS_MODE_DISABLED
