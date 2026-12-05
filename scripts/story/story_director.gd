class_name StoryDirector
extends Node

const HUD_SCENE := preload("res://scenes/story/story_hud.tscn")
const EXECUTION_SCENE := "res://scenes/story/execution.tscn"
const DEBUG_START := preload("res://scripts/roomSystem/debug_start.gd")
const TICK_SOUND := preload("res://assets/sound effects/tick.wav")

const START_SECONDS := 30.0
const SECONDS_LOST_PER_ROOM := 1.0
const MIN_SECONDS := 18.0
const SECONDS_PER_SWITCH := 4.0
const PAR_FACTOR := 1.0
const PAR_SLACK := 4.0
const RETRY_FACTOR := 1.6
const RETRY_SLACK := 10.0
var _retry_bonus := false

@export var warning_lines := PackedStringArray([
	"oh, you thought this was gonna be a peaceful game?",
	"well you thought wrong."])

static var warned := false
static var checkpoint := ""
static var run_time := 0.0
static var run_retries := 0
static var run_skipped := false

var calm_rooms := 2

var player: CharacterBody2D
var room: Node2D
var rooms_seen := 0
var _visited := {}
var woken := false
var time_left := 0.0
var running := false
var timed_rooms := 0
var _allowed := 0.0
var busy := false
var climb_over := false

var timer_label: CountdownLabel
var text_box: StoryTextBox
var _flash: ColorRect
var _music: LayeredMusic
var _hatch_bang: HatchBangCutscene
var _trophy_moment: TrophyMoment
var _big_caption: Label
var _swarm: TimeUpSwarm
var _restart_hint: Label
const STUCK_HINT_AFTER := 45.0
var _here: Node2D
var _here_for := 0.0


func _ready() -> void:
	_hook_scandal.call_deferred()
	add_to_group("story_director")
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower and "tutorial_rooms" in tower:
		calm_rooms = maxi(calm_rooms, tower.tutorial_rooms.size())

	var hud := HUD_SCENE.instantiate()
	add_child(hud)
	timer_label = hud.get_node("Screen/TimerLabel")
	text_box = hud.get_node("Screen/TextBox")
	_flash = hud.get_node("Screen/Flash")
	_big_caption = hud.get_node("Screen/BigCaption")
	_restart_hint = Label.new()
	_restart_hint.text = "R: restart room"
	_restart_hint.add_theme_font_size_override("font_size", 10)
	_restart_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_restart_hint.modulate = Color(1, 1, 1, 0.5)
	_restart_hint.position = Vector2(4, 2)
	_restart_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_restart_hint.hide()
	hud.get_node("Screen").add_child(_restart_hint)

	_music = LayeredMusic.new()
	add_child(_music)
	_hatch_bang = HatchBangCutscene.new()
	add_child(_hatch_bang)
	_trophy_moment = TrophyMoment.new()
	add_child(_trophy_moment)
	_swarm = TimeUpSwarm.new()
	add_child(_swarm)
	_swarm.caught.connect(_on_player_caught)
	add_child(PauseMenu.new())
	add_child(preload("res://scripts/ui/progress_hud.gd").new())
	add_child(preload("res://scripts/ui/interact_prompt.gd").new())
	GameSettings.load_settings()
	var test_scene := String(get_tree().root.get_meta(Room.TEST_META, ""))
	if test_scene != "":
		checkpoint = ""
		run_time = 0.0
		run_retries = 0
		run_skipped = true
		_start_in_test_room.call_deferred(test_scene)
	elif GameSettings.checkpoints and checkpoint != "":
		_start_at_checkpoint.call_deferred()
	else:
		checkpoint = ""
		run_time = 0.0
		run_retries = 0
		run_skipped = false


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_check_for_new_room()
	if not climb_over:
		run_time += delta
	_here_for += delta
	_restart_hint.visible = not busy and not climb_over and (running or _here_for >= STUCK_HINT_AFTER)
	if running and not busy and not DeathEffect.is_dying(player):
		_count_down(delta)
	_update_music(delta)


func end_climb() -> void:
	climb_over = true
	running = false
	timer_label.hide()


func _check_for_new_room() -> void:
	if climb_over:
		return
	var here := CutsceneTools.room_at(get_tree(), player.global_position)
	if here != _here:
		_here = here
		_here_for = 0.0
		_tune_movement(here)
	if here == null or here == room or _visited.has(here):
		return
	_visited[here] = true
	room = here
	rooms_seen += 1
	if (woken or _has_trophy(here)) and here.has_node("EntranceHatch"):
		checkpoint = String(here.name)
	if here.has_signal("reset") and not here.reset.is_connected(_on_room_reset):
		here.reset.connect(_on_room_reset.bind(here))
	if running:
		_start_countdown()
	elif not woken and rooms_seen == calm_rooms + 1 and not busy and not _has_trophy(here) \
			and not _trophy_waiting():
		_play_warning()


func trophy_stolen(trophy: Node2D = null) -> void:
	if woken or busy:
		return
	var cutscene := RoomCutscene.for_trigger(get_tree(), trophy) if trophy else null
	if cutscene:
		cutscene.started.connect(_bring_kids_home, CONNECT_ONE_SHOT)
		await cutscene.finished
		_dad_takes_trophy(trophy)
		_play_warning(true)
		return
	_play_warning(true, trophy)


func _bring_kids_home() -> void:
	if player == null:
		return
	var thrower := player.get_node_or_null("HandThrower")
	if thrower and thrower.has_method("bring_all_home"):
		thrower.bring_all_home()


func _dad_takes_trophy(trophy: Node2D = null) -> void:
	if trophy == null:
		return
	for part in ["Sprite", "Shine"]:
		var node := trophy.get_node_or_null(part) as CanvasItem
		if node:
			node.hide()


const OUR_POUND := {
	"pound_jump_window": 0.25,
	"pound_jump_min_fall": 2.0,
	"pound_jump_minor": 1.5,
	"pound_jump_major_height": 4.0,
	"break_min_fall": 48.0,
}
var _his_pound := {}


func _tune_movement(here: Node) -> void:
	if player == null or here == null:
		return
	if _his_pound.is_empty():
		for key in OUR_POUND:
			_his_pound[key] = player.get(key)
	var path := here.scene_file_path
	var ours := path.contains("/tutorial/") or path.contains("/climb/") or path.contains("/ending/")
	var values: Dictionary = OUR_POUND if ours else _his_pound
	for key in values:
		player.set(key, values[key])


func _trophy_waiting() -> bool:
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if not trophy.taken:
			return true
	return false


func _before_trophy(target: Node2D) -> bool:
	var tower := target.get_parent()
	if tower == null or not tower.has_method("get_rooms"):
		return false
	for r in tower.get_rooms():
		if r == target:
			return true
		if String(r.name) == "TrophyRoom":
			return false
	return false


func _has_trophy(a_room: Node) -> bool:
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if a_room.is_ancestor_of(trophy) and not trophy.taken:
			return true
	return false


func _play_warning(alarm := false, trophy: Node2D = null) -> void:
	busy = true
	while not (player.is_on_floor() and Engine.time_scale == 1.0 and not DeathEffect.is_dying(player)):
		await get_tree().physics_frame
	_freeze_player(true)
	if trophy:
		await _trophy_moment.play(trophy, player, _big_caption, _flash)
		_dad_takes_trophy(trophy)
	if not warned:
		warned = true
		await _wait(0.4)
		for line in warning_lines:
			await text_box.say(line)
	if not alarm:
		await _hatch_bang.play(room, player)
	if climb_over:
		busy = false
		return
	_freeze_player(false)
	woken = true
	_start_countdown()
	running = true
	timer_label.pop_in()
	busy = false


func _start_at_checkpoint() -> void:
	for f in 3:
		await get_tree().physics_frame
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower == null or not tower.has_method("get_rooms"):
		return
	for r in tower.get_rooms():
		if String(r.name) == checkpoint:
			_retry_bonus = true
			skip_to(r)
			return


func _start_in_test_room(path: String) -> void:
	for f in 3:
		await get_tree().physics_frame
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower == null or not tower.has_method("get_rooms"):
		push_warning("StoryDirector: no Tower, can't test %s" % path)
		return
	var target: Node2D = null
	for r in tower.get_rooms():
		if r.scene_file_path == path:
			target = r
			break
	if target == null:
		target = _add_test_room(tower, path)
		if target == null:
			push_warning("StoryDirector: %s isn't a room scene, starting normally" % path)
			return
	var waited := 0
	while busy and waited < 600:
		await get_tree().physics_frame
		waited += 1
	skip_to(target)
	for node in target.find_children("*", "Marker2D", true, false):
		if node.get_script() == DEBUG_START and node.active:
			player.global_position = node.global_position
			player.velocity = Vector2.ZERO
			break
	print("StoryDirector: testing %s (%s), Dad at %s" % [target.name, path.get_file(), player.global_position])


func _add_test_room(tower: Node, path: String) -> Node2D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var room := packed.instantiate()
	if not room is Room:
		room.free()
		return null
	var right := 0.0
	for r in tower.get_rooms():
		right = maxf(right, r.get_world_rect().end.x)
	room.position = Vector2(snappedf(right + 400.0, 8.0), 0.0)
	tower.add_child(room)
	print("StoryDirector: %s isn't in the Tower, added it at %s for testing" % [path.get_file(), room.position])
	return room


func _on_room_reset(_which: Node2D) -> void:
	run_retries += 1


func skip_to(target: Node2D) -> void:
	if busy or climb_over or player == null:
		return
	var tower := target.get_parent()
	var spot = null
	var start := target.get_node_or_null("PlayerStart") as Node2D
	if start:
		spot = start.global_position
	elif tower and tower.has_method("respawn_point"):
		spot = tower.respawn_point(target)
	if spot == null:
		spot = _standing_spot(target)
	if spot == null:
		spot = target.get_world_rect().get_center()
	var tutorial := _before_trophy(target)
	if tower and "tutorial_rooms" in tower:
		tutorial = tutorial or target in tower.tutorial_rooms
	for t in get_tree().get_nodes_in_group("trophy"):
		if not tutorial and not target.is_ancestor_of(t) and not t.taken:
			t.taken = true
			_dad_takes_trophy(t)
			var steal := RoomCutscene.for_trigger(get_tree(), t)
			if steal:
				steal.mark_played()
	if not tutorial and not woken and not _has_trophy(target):
		warned = true
		woken = true
		running = true
		timer_label.pop_in()
	player.global_position = spot
	player.velocity = Vector2.ZERO
	if running:
		_visited.clear()
		room = null
	var cam := get_viewport().get_camera_2d()
	if cam and "has_room" in cam:
		cam.has_room = false


func _standing_spot(target: Node2D):
	var blocked := {}
	var floor_cells := {}
	for node in target.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.tile_set == null or not layer.collision_enabled:
			continue
		var physics_layers := layer.tile_set.get_physics_layers_count()
		if physics_layers == 0:
			continue
		for cell in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var at := layer.to_global(layer.map_to_local(cell))
			var key := Vector2i(floori(at.x / 8.0), floori(at.y / 8.0))
			for i in physics_layers:
				if data.get_collision_polygons_count(i) > 0:
					blocked[key] = true
			if data.get_collision_polygons_count(0) > 0:
				floor_cells[key] = true
	var rect: Rect2 = target.get_world_rect()
	var middle := rect.get_center()
	var best = null
	var best_distance := INF
	for cy in range(floori(rect.position.y / 8.0) + 2, floori(rect.end.y / 8.0) - 1):
		for cx in range(floori(rect.position.x / 8.0) + 1, floori(rect.end.x / 8.0) - 2):
			if blocked.has(Vector2i(cx, cy)) or blocked.has(Vector2i(cx + 1, cy)) \
					or blocked.has(Vector2i(cx, cy - 1)) or blocked.has(Vector2i(cx + 1, cy - 1)):
				continue
			if not (floor_cells.has(Vector2i(cx, cy + 1)) and floor_cells.has(Vector2i(cx + 1, cy + 1))):
				continue
			var spot := Vector2((cx + 1) * 8.0, (cy + 1) * 8.0 - 6.0)
			var distance := spot.distance_squared_to(middle)
			if distance < best_distance:
				best_distance = distance
				best = spot
	return best


func _count_down(delta: float) -> void:
	var secs_before := ceili(time_left)
	time_left = maxf(time_left - delta, 0.0)
	timer_label.show_time(time_left)
	if ceili(time_left) != secs_before and time_left <= 10.0:
		CutsceneTools.play_sound(self, TICK_SOUND, 1.0)
	if time_left <= 0.0:
		_time_up()


func _start_countdown() -> void:
	_log_timing()
	var screens := 1
	var switches := 0
	if room and room.has_meta("par_seconds"):
		time_left = float(room.get_meta("par_seconds")) * PAR_FACTOR + PAR_SLACK
		if _retry_bonus:
			time_left = float(room.get_meta("par_seconds")) * RETRY_FACTOR + RETRY_SLACK
			_retry_bonus = false
		_allowed = time_left
		timed_rooms += 1
		return
	if room:
		if "size_in_screens" in room:
			screens = room.size_in_screens.x * room.size_in_screens.y
		for node in room.get_children():
			if node is Lever or node is PuzzleButton:
				switches += 1
	time_left = maxf(START_SECONDS - SECONDS_LOST_PER_ROOM * timed_rooms, MIN_SECONDS) * screens \
		+ SECONDS_PER_SWITCH * switches
	_allowed = time_left
	timed_rooms += 1


var _timed_room_name := ""
func _log_timing() -> void:
	if _timed_room_name != "":
		var line := "%s\tallowed %.1f\tused %.1f" % [_timed_room_name, _allowed, _allowed - time_left]
		print("TIMING ", line)
		var f := FileAccess.open("user://timing.log", FileAccess.READ_WRITE if FileAccess.file_exists("user://timing.log") else FileAccess.WRITE)
		if f:
			f.seek_end()
			f.store_line(line)
			f.close()
	_timed_room_name = room.name if room else ""


func _time_up() -> void:
	running = false
	busy = true
	_music.stop_for_good()
	while DeathEffect.is_dying(player):
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	for aim in player.find_children("*", "HandAim", true, false):
		if aim.aiming:
			aim.stop_aiming()
			aim.queue_redraw()
	_freeze_player(true)
	timer_label.blink()
	var here := CutsceneTools.room_at(get_tree(), player.global_position)
	_swarm.play(here if here else room, player)


func _on_player_caught() -> void:
	await _wait(0.9)
	_flash.show()
	var tween := _flash.create_tween()
	tween.tween_property(_flash, "color:a", 1.0, 0.12)
	tween.tween_property(_flash, "color", Color.BLACK, 0.25)
	await tween.finished
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(EXECUTION_SCENE)


func _update_music(delta: float) -> void:
	if not _music.is_started() and _music_may_start():
		_music.start()
	_music.in_penthouse = is_instance_valid(_here) and _here.scene_file_path.contains("/penthouse/")
	_music.update(delta, running, time_left)


func _music_may_start() -> bool:
	return room != null and not climb_over


func _freeze_player(frozen: bool) -> void:
	if frozen:
		player.velocity = Vector2.ZERO
		player.set_meta("dying", true)
		player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if player.has_meta("dying"):
			player.remove_meta("dying")
		player.process_mode = Node.PROCESS_MODE_INHERIT


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _hook_scandal() -> void:
	var cut := get_tree().root.find_child("AwardCutscene", true, false) as RoomCutscene
	if cut == null or cut.then_play != null:
		return
	var scandal: Node2D = preload("res://scripts/story/scandal.gd").new()
	scandal.name = "Scandal"
	cut.get_parent().add_child(scandal)
	cut.then_play = scandal
