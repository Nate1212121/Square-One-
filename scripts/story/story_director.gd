class_name StoryDirector
extends Node
# Runs the story of the climb (StoryDirector node in game.tscn): calm tutorial rooms,
# then the warning cutscene (when the trophy is stolen, or on entering the first room after
# the tutorials if it has no trophy), a shrinking countdown in every room, and the swarm at 0.

const HUD_SCENE := preload("res://scenes/story/story_hud.tscn")
const EXECUTION_SCENE := "res://scenes/story/execution.tscn"
const TICK_SOUND := preload("res://assets/sound effects/tick.wav")

const START_SECONDS := 60.0          # the first timed room gets this long...
const SECONDS_LOST_PER_ROOM := 4.0   # ...each room after it this much less...
const MIN_SECONDS := 25.0            # ...but never less than this

@export var warning_lines := PackedStringArray([
	"oh, you thought this was gonna be a peaceful game?",
	"well you thought wrong."])

# The warning text only shows once (not again after "back to square one")
static var warned := false

var calm_rooms := 2      # rooms before the countdown (grows to the number of tutorials)
var silent_rooms := 2    # rooms with no music (grows to the number of tutorials)

var player: CharacterBody2D
var room: Node2D         # the room the player is in
var rooms_seen := 0
var _visited := {}       # rooms already counted (dropping back into one doesn't count again)
var time_left := 0.0
var running := false     # the countdown is going
var timed_rooms := 0     # how many rooms have had a countdown so far
var busy := false        # a cutscene is playing
var climb_over := false  # the roof's ending has started: nothing here starts again

var timer_label: CountdownLabel
var text_box: StoryTextBox
var _flash: ColorRect
var _music: LayeredMusic
var _hatch_bang: HatchBangCutscene
var _trophy_moment: TrophyMoment
var _big_caption: Label
var _stolen: Node2D       # the trophy Dad just took
var _swarm: TimeUpSwarm


func _ready() -> void:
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


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_check_for_new_room()
	if running:
		_count_down(delta)
	_update_music(delta)


# The climb is over (the top of the tower, see ending.gd): no more countdown.
func end_countdown() -> void:
	climb_over = true
	running = false
	timer_label.hide()


# A room we haven't been in yet means we just climbed up.
func _check_for_new_room() -> void:
	if climb_over:
		return
	var here := CutsceneTools.room_at(get_tree(), player.global_position)
	if here == null or here == room or _visited.has(here):
		return
	_visited[here] = true
	room = here
	rooms_seen += 1
	if running:
		_start_countdown()
	elif rooms_seen == calm_rooms + 1 and not busy and not _has_trophy(here):
		_play_warning()


# Taking the trophy (scripts/story/trophy.gd) is what wakes the building up.
func trophy_stolen(trophy: Node2D = null) -> void:
	if not running and not busy:
		_stolen = trophy
		_play_warning(true)


# A room with a trophy still in it waits for the trophy to be taken before the countdown.
func _has_trophy(a_room: Node) -> bool:
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if a_room.is_ancestor_of(trophy) and not trophy.taken:
			return true
	return false


func _count_down(delta: float) -> void:
	var secs_before := ceili(time_left)
	time_left = maxf(time_left - delta, 0.0)
	timer_label.show_time(time_left)
	# Tick every second in the last 10 seconds
	if ceili(time_left) != secs_before and time_left <= 10.0:
		CutsceneTools.play_sound(self, TICK_SOUND, 1.0)
	if time_left <= 0.0:
		_time_up()


# A fresh countdown for the room we just reached: less time the higher we've climbed.
func _start_countdown() -> void:
	time_left = maxf(START_SECONDS - SECONDS_LOST_PER_ROOM * timed_rooms, MIN_SECONDS)
	timed_rooms += 1


# --- The warning ----------------------------------------------------------------

func _play_warning(alarm := false) -> void:
	busy = true
	# Wait until the player has landed in the new room (not mid-throw or mid-death)
	while not (player.is_on_floor() and Engine.time_scale == 1.0 and not DeathEffect.is_dying(player)):
		await get_tree().physics_frame
	_freeze_player(true)
	if alarm and _stolen:
		await _trophy_moment.play(_stolen, player, _big_caption, _flash)
	if not warned:
		warned = true
		await _wait(0.4)
		for line in warning_lines:
			await text_box.say(line)
	if not (alarm and _stolen):
		await _hatch_bang.play(room, player)   # (the trophy's alarm showed the guards already)
	if climb_over:          # the ending has the player now
		busy = false
		return
	_freeze_player(false)
	_start_countdown()
	running = true   # the chase is on (the music follows it)
	timer_label.pop_in()
	busy = false


# --- Time's up ------------------------------------------------------------------

func _time_up() -> void:
	running = false
	busy = true
	_music.stop_for_good()   # the music cuts out as the hatch bursts
	while DeathEffect.is_dying(player):
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	_freeze_player(true)
	timer_label.blink()
	_swarm.play(room, player)


# The first guard reached the player: a white flash, then the execution scene.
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
	_music.update(delta, running, time_left)


# No music in the tutorials. It starts in the first room after them, once the
# hatch you came up through has shut (right away if that room has no hatch).
func _music_may_start() -> bool:
	if running:
		return true
	if room == null or rooms_seen <= silent_rooms:
		return false
	var hatch := room.get_node_or_null("EntranceHatch")
	if hatch == null or hatch.get("_passed") == null:
		return true
	return hatch.get("_passed") and not hatch.get("is_open")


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
