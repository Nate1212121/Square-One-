class_name StoryDirector
extends Node
# Runs the story of the climb (StoryDirector node in game.tscn): calm tutorial rooms,
# then the warning cutscene (when the trophy is stolen, or on entering the first room after
# the tutorials if it has no trophy), and from then on a countdown in every room (the chase
# music follows it). At 0 the guards swarm Dad: the caught scene, and "back to square one".
# (The user, 2026-12-03: "it should be more about time being the issue, not actual puzzles".)

const HUD_SCENE := preload("res://scenes/story/story_hud.tscn")
const EXECUTION_SCENE := "res://scenes/story/execution.tscn"
const DEBUG_START := preload("res://scripts/roomSystem/debug_start.gd")
const TICK_SOUND := preload("res://assets/sound effects/tick.wav")

# A room's countdown: per screen of room, the first timed room gets START_SECONDS, each room
# after it SECONDS_LOST_PER_ROOM less, never less than MIN_SECONDS; plus SECONDS_PER_SWITCH for
# every lever and button in it (each is a throw on the way).
const START_SECONDS := 30.0
const SECONDS_LOST_PER_ROOM := 1.0
const MIN_SECONDS := 18.0
const SECONDS_PER_SWITCH := 4.0
# A room built with a par time (metadata/par_seconds: how long a good run takes, set by its
# designer in design-reference/src/climb_floorNN.py) gets par x PAR_FACTOR + PAR_SLACK instead.
# (2026-12-03: the user's first timed run used 4-26 s of 30-56: far too much time.)
const PAR_FACTOR := 1.0   # (2026-12-04: was 1.5 and 5 s, "the timer wasnt meaning much because he was just walking thru")
const PAR_SLACK := 4.0
const RETRY_FACTOR := 1.6       # the first room after being caught (checkpoints) gets par x this + RETRY_SLACK
const RETRY_SLACK := 10.0
var _retry_bonus := false

@export var warning_lines := PackedStringArray([
	"oh, you thought this was gonna be a peaceful game?",
	"well you thought wrong."])

# The warning text only shows once (not again after "back to square one")
static var warned := false
# The first room of the floor Dad last reached (a room entered by a floor hatch), by name. With
# the checkpoints setting on, being caught starts the game again there (see _ready).
static var checkpoint := ""
# This run so far (shown after "the end.", ending.gd): its time, not counting pauses, and how
# many times a room started over (deaths, and "restart room"). A new game from the start
# zeroes them; starting again at a checkpoint keeps them going.
static var run_time := 0.0
static var run_retries := 0
static var run_skipped := false   # "skip to" (testing) was used this run: it sets no best time

var calm_rooms := 2      # rooms before the warning (grows to the number of tutorials)
var silent_rooms := 2    # rooms with no music (grows to the number of tutorials)

var player: CharacterBody2D
var room: Node2D         # the room the player is in
var rooms_seen := 0
var _visited := {}       # rooms already counted (dropping back into one doesn't count again)
var woken := false       # the warning has played: the building is after Dad
var time_left := 0.0
var running := false     # the countdown is going
var timed_rooms := 0     # how many rooms have had a countdown so far
var _allowed := 0.0      # this room's countdown when it started (for the timing log)
var busy := false        # a cutscene is playing
var climb_over := false  # the roof's ending has started: nothing here starts again

var timer_label: CountdownLabel
var text_box: StoryTextBox
var _flash: ColorRect
var _music: LayeredMusic
var _hatch_bang: HatchBangCutscene
var _trophy_moment: TrophyMoment
var _big_caption: Label
var _swarm: TimeUpSwarm
var _restart_hint: Label
# The room Dad is in now (even one he's been in before) and how long he's been in it: in a calm
# room the "R: restart room" hint shows after STUCK_HINT_AFTER seconds there (2026-12-04, the
# user: "you can still get soft locked": in the tutorial nothing said R was there).
const STUCK_HINT_AFTER := 45.0
var _here: Node2D
var _here_for := 0.0


func _ready() -> void:
	_hook_scandal.call_deferred()   # what happens after the award ceremony (scripts/story/scandal.gd)
	add_to_group("story_director")
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower and "tutorial_rooms" in tower:
		calm_rooms = maxi(calm_rooms, tower.tutorial_rooms.size())
		silent_rooms = maxi(silent_rooms, tower.tutorial_rooms.size())

	var hud := HUD_SCENE.instantiate()
	add_child(hud)
	timer_label = hud.get_node("Screen/TimerLabel")
	text_box = hud.get_node("Screen/TextBox")
	_flash = hud.get_node("Screen/Flash")
	_big_caption = hud.get_node("Screen/BigCaption")
	# A faint reminder in the corner while the countdown runs: R starts the room over (a
	# forgotten switch never has to cost the run; the user got shut in on 2026-12-04).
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
	add_child(PauseMenu.new())   # P / Escape (scripts/ui/pause_menu.gd)
	add_child(preload("res://scripts/ui/progress_hud.gd").new())   # the progress bar: to the trophy, then the escape
	add_child(preload("res://scripts/ui/interact_prompt.gd").new())   # E over levers, binoculars, keycard doors
	GameSettings.load_settings()
	var test_scene := String(get_tree().root.get_meta(Room.TEST_META, ""))
	if test_scene != "":
		# F6 on a room scene (scripts/roomSystem/room.gd): straight into that room
		checkpoint = ""
		run_time = 0.0
		run_retries = 0
		run_skipped = true   # (a test run sets no best time)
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
	if running and not busy and not DeathEffect.is_dying(player):   # (the clock stops while a cutscene or a room's intro pan plays)
		_count_down(delta)
	_update_music(delta)


# The climb is over (the top of the tower, see ending.gd): nothing here starts again.
func end_climb() -> void:
	climb_over = true
	running = false
	timer_label.hide()


# A room we haven't been in yet means we just climbed up.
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
		checkpoint = String(here.name)   # (a new floor since the alarm, or the steal room the chase starts in)
	var title := String(here.get_meta("floor_title", ""))
	if title == "" and String(here.name) == "TrophyRoom":
		title = "the trophy room"
	elif title == "" and String(here.name) == "Roof":
		title = "the roof"
	if title != "":
		pass   # (no floor title cards any more: the user, 2026-12-04; _show_floor_card is kept)
	if here.has_signal("reset") and not here.reset.is_connected(_on_room_reset):
		here.reset.connect(_on_room_reset.bind(here))
	if running:
		_start_countdown()
	elif not woken and rooms_seen == calm_rooms + 1 and not busy and not _has_trophy(here) \
			and not _trophy_waiting():
		_play_warning()


# Taking the trophy (scripts/story/trophy.gd) is what wakes the building up.
func trophy_stolen(trophy: Node2D = null) -> void:
	if woken or busy:
		return
	# A cutscene keyframed in the trophy's room (RoomCutscene, the friend's trophy room) plays
	# itself (it's watching the trophy), alarm and all: then the warning and the countdown.
	var cutscene := RoomCutscene.for_trigger(get_tree(), trophy) if trophy else null
	if cutscene:
		# Both kids home as the puppet takes Dad's place: in the steal they carry the trophy (a
		# thrown kid only empties its fist's shape, so the puppet always shows both).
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


# Dad has his trophy: the one on the stand goes. (He doesn't carry it on his head for the climb,
# 2026-12-04, the user: "no need for trophy on head all game just want the cutscene to be
# clearer": the steal cutscene shows him taking it. The roof's ending brings it back out.)
func _dad_takes_trophy(trophy: Node2D = null) -> void:
	if trophy == null:
		return
	for part in ["Sprite", "Shine"]:
		var node := trophy.get_node_or_null(part) as CanvasItem
		if node:
			node.hide()


# A room with a trophy still in it waits for the trophy to be taken before the warning.
# Our tutorial and climb rooms were built and tested with these ground-pound values; the friend's
# rooms with his, the defaults in playerMovement.gd. Dad switches as he goes from one to the other
# (2026-12-04: with his, our cracked floors couldn't be smashed, 80 px being under his 96).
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


# A trophy still on its stand somewhere in the tower: then only taking it wakes the building
# (2026-12-04: the friend's award hall and rooms come between the tutorials and the trophy room).
func _trophy_waiting() -> bool:
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if not trophy.taken:
			return true
	return false


# Rooms before the trophy room in the Tower's order (the tutorials, the award hall, the friend's
# rooms): skipping to one of them starts no chase.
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


# --- The warning ----------------------------------------------------------------

# alarm: the trophy's alarm has shown the guards (no hatch bang). trophy: play the built-in
# trophy moment first (a trophy with no RoomCutscene watching it, like the lobby's).
func _play_warning(alarm := false, trophy: Node2D = null) -> void:
	busy = true
	# Wait until the player has landed in the new room (not mid-throw or mid-death)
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
	if climb_over:          # the ending has the player now
		busy = false
		return
	_freeze_player(false)
	woken = true   # the chase is on
	_start_countdown()
	running = true
	timer_label.pop_in()
	busy = false


# Caught, with checkpoints on: the game starts again at the floor Dad was caught on.
func _start_at_checkpoint() -> void:
	for f in 3:
		await get_tree().physics_frame   # (the Tower places Dad in its start room first)
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower == null or not tower.has_method("get_rooms"):
		return
	for r in tower.get_rooms():
		if String(r.name) == checkpoint:
			_retry_bonus = true   # (the first room's countdown is generous after being caught)
			skip_to(r)
			return


# Testing: F6 on a room scene starts the game in the Tower's copy of that room, set up as if
# Dad got there (skip_to: past the trophy, the chase is on; before it, all calm). A room scene
# that isn't in the Tower yet is added to it, off to the right of everything. An active
# DebugStart inside the room puts Dad on it instead of the room's start.
func _start_in_test_room(path: String) -> void:
	for f in 3:
		await get_tree().physics_frame   # (the Tower places Dad in its start room first)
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
	while busy and waited < 600:   # (skip_to waits for any intro pan to finish)
		await get_tree().physics_frame
		waited += 1
	skip_to(target)
	for node in target.find_children("*", "Marker2D", true, false):
		if node.get_script() == DEBUG_START and node.active:
			player.global_position = node.global_position
			player.velocity = Vector2.ZERO
			break
	print("StoryDirector: testing %s (%s), Dad at %s" % [target.name, path.get_file(), player.global_position])


# A room scene that isn't in the Tower, added for testing: to the right of every other room.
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


# A new floor: its name fades in under the countdown for a moment ("floor 3  lobby"), so the
# climb reads as a climb (2026-12-04).
var _floor_card: Label
var _floor_card_tween: Tween
func _show_floor_card(text: String) -> void:
	if _floor_card == null:
		var layer := CanvasLayer.new()
		layer.layer = 19   # under the HUD's countdown (20)
		add_child(layer)
		_floor_card = Label.new()
		_floor_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_floor_card.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_floor_card.offset_top = 36.0   # (just under the countdown)
		_floor_card.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
		_floor_card.add_theme_color_override("font_shadow_color", Color(0.06, 0.07, 0.1, 0.9))
		_floor_card.add_theme_constant_override("shadow_offset_x", 2)
		_floor_card.add_theme_constant_override("shadow_offset_y", 2)
		_floor_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_floor_card)
	_floor_card.text = text
	_floor_card.modulate.a = 0.0
	if _floor_card_tween:
		_floor_card_tween.kill()   # (a floor passed quickly: the next card takes over)
	_floor_card_tween = _floor_card.create_tween()
	_floor_card_tween.tween_property(_floor_card, "modulate:a", 1.0, 0.3)
	_floor_card_tween.tween_interval(1.6)
	_floor_card_tween.tween_property(_floor_card, "modulate:a", 0.0, 0.5)


# --- The countdown ----------------------------------------------------------------

# The room Dad is in reset (he died, or pressed R): the room starts over, but the countdown
# does NOT (2026-12-04, the user: "the timer shouldnt reset when you die", "stop r from
# resetting timer as well"). It only stands still while the death plays (_physics_process).
func _on_room_reset(_which: Node2D) -> void:
	run_retries += 1


## Testing (the pause menu's "skip to room"): Dad goes straight to `target`'s start. Skipping
## past the trophy room starts the chase (no cutscene); into the tutorial, it stays calm.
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
			t.taken = true   # (skipping past the steal: the trophy's gone from its stand...)
			_dad_takes_trophy(t)   # (...it's Dad's)
			var steal := RoomCutscene.for_trigger(get_tree(), t)
			if steal:
				steal.mark_played()   # (its steal cutscene would play itself, far away)
	if not tutorial and not woken and not _has_trophy(target):
		warned = true
		woken = true
		running = true
		timer_label.pop_in()
	player.global_position = spot
	player.velocity = Vector2.ZERO
	if running:
		# (every room counts as new again, so each one he climbs into from here gets a fresh
		# countdown, even on a floor he'd already climbed: 2026-12-04)
		_visited.clear()
		room = null
	var cam := get_viewport().get_camera_2d()
	if cam and "has_room" in cam:
		cam.has_room = false   # (the room camera snaps to the new room, like after a death)


# Somewhere to stand in a room with no PlayerStart that Dad hasn't been in yet (the floor
# select): the open spot with solid floor under it nearest the room's middle. Read from the room's
# own tiles (it may be asleep, so not from physics); any tile with collision of any kind (walls,
# spikes, bars, curtains) is no place to stand in, and only solid tiles count as floor.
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
	# Tick every second in the last 10 seconds
	if ceili(time_left) != secs_before and time_left <= 10.0:
		CutsceneTools.play_sound(self, TICK_SOUND, 1.0)
	if time_left <= 0.0:
		_time_up()


# A fresh countdown for the room we just reached: less time the higher we've climbed, more
# for a bigger room and for every switch in it.
func _start_countdown() -> void:
	_log_timing()
	var screens := 1
	var switches := 0
	if room and room.has_meta("par_seconds"):
		time_left = float(room.get_meta("par_seconds")) * PAR_FACTOR + PAR_SLACK
		if _retry_bonus:
			# Caught and back at the floor's start: a decent amount of time for this room, so a
			# player doesn't run straight out again (the user, 2026-12-04: "so they dont crash out")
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


# Playtesting: every finished timed room's time allowed and time used, in user://timing.log
# (one line each), so a playthrough shows which rooms need more or less time.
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
	_music.stop_for_good()   # the music cuts out as the hatch bursts
	while DeathEffect.is_dying(player):
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	for aim in player.find_children("*", "HandAim", true, false):
		if aim.aiming:   # (caught mid-aim: no frozen vignette, zoom or aim dots through the swarm)
			aim.stop_aiming()
			aim.queue_redraw()
	_freeze_player(true)
	timer_label.blink()
	var here := CutsceneTools.room_at(get_tree(), player.global_position)
	_swarm.play(here if here else room, player)


# The first guard reached the player: a white flash, then the caught scene.
func _on_player_caught() -> void:
	await _wait(0.9)
	_flash.show()
	var tween := _flash.create_tween()
	tween.tween_property(_flash, "color:a", 1.0, 0.12)
	tween.tween_property(_flash, "color", Color.BLACK, 0.25)
	await tween.finished
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(EXECUTION_SCENE)


# --- Music ----------------------------------------------------------------------

func _update_music(delta: float) -> void:
	if not _music.is_started() and _music_may_start():
		_music.start()
	_music.in_penthouse = is_instance_valid(_here) and _here.scene_file_path.contains("/penthouse/")
	_music.update(delta, running, time_left)


# The music plays from the first room (2026-12-04: the calm track on the tutorial floors, the
# chase track from the alarm on; see layered_music.gd).
func _music_may_start() -> bool:
	return room != null and not climb_over


# --- Helpers --------------------------------------------------------------------

# Frozen for a cutscene: the player can't move, and can't die either (DeathEffect.kill
# skips a player marked "dying").
func _freeze_player(frozen: bool) -> void:
	if frozen:
		player.velocity = Vector2.ZERO
		player.set_meta("dying", true)
		player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if player.has_meta("dying"):
			player.remove_meta("dying")
		player.process_mode = Node.PROCESS_MODE_INHERIT


# Waits in real time, even if the game is slowed down.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


# The award hall's ceremony ends with the scandal: the TV tape, the gasp, the guards, the tower
# (scripts/story/scandal.gd), played by the AwardCutscene before it hands Dad back.
func _hook_scandal() -> void:
	var cut := get_tree().root.find_child("AwardCutscene", true, false) as RoomCutscene
	if cut == null or cut.then_play != null:
		return
	var scandal: Node2D = preload("res://scripts/story/scandal.gd").new()
	scandal.name = "Scandal"
	cut.get_parent().add_child(scandal)
	cut.then_play = scandal
