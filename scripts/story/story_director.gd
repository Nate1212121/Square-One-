class_name StoryDirector
extends Node
# Runs the story of the climb (StoryDirector node in game.tscn): calm tutorial rooms,
# then the warning cutscene (when the trophy is stolen, or on entering the first room after
# the tutorials if it has no trophy), and the chase music from then on. There's no time limit.

const HUD_SCENE := preload("res://scenes/story/story_hud.tscn")

@export var warning_lines := PackedStringArray([
	"oh, you thought this was gonna be a peaceful game?",
	"well you thought wrong."])

# The warning text only shows once (not again after "back to square one")
static var warned := false

var calm_rooms := 2      # rooms before the warning (grows to the number of tutorials)
var silent_rooms := 2    # rooms with no music (grows to the number of tutorials)

var player: CharacterBody2D
var room: Node2D         # the room the player is in
var rooms_seen := 0
var _visited := {}       # rooms already counted (dropping back into one doesn't count again)
var woken := false       # the warning has played: the building is after Dad
var busy := false        # a cutscene is playing
var climb_over := false  # the roof's ending has started: nothing here starts again

var text_box: StoryTextBox
var _flash: ColorRect
var _music: LayeredMusic
var _hatch_bang: HatchBangCutscene
var _trophy_moment: TrophyMoment
var _big_caption: Label
var _stolen: Node2D       # the trophy Dad just took


func _ready() -> void:
	add_to_group("story_director")
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower and "tutorial_rooms" in tower:
		calm_rooms = maxi(calm_rooms, tower.tutorial_rooms.size())
		silent_rooms = maxi(silent_rooms, tower.tutorial_rooms.size())

	var hud := HUD_SCENE.instantiate()
	add_child(hud)
	text_box = hud.get_node("Screen/TextBox")
	_flash = hud.get_node("Screen/Flash")
	_big_caption = hud.get_node("Screen/BigCaption")

	_music = LayeredMusic.new()
	add_child(_music)
	_hatch_bang = HatchBangCutscene.new()
	add_child(_hatch_bang)
	_trophy_moment = TrophyMoment.new()
	add_child(_trophy_moment)
	add_child(PauseMenu.new())   # P / Escape (scripts/ui/pause_menu.gd)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_check_for_new_room()
	_update_music(delta)


# The climb is over (the top of the tower, see ending.gd): nothing here starts again.
func end_climb() -> void:
	climb_over = true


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
	if not woken and rooms_seen == calm_rooms + 1 and not busy and not _has_trophy(here):
		_play_warning()


# Taking the trophy (scripts/story/trophy.gd) is what wakes the building up.
func trophy_stolen(trophy: Node2D = null) -> void:
	if not woken and not busy:
		_stolen = trophy
		_play_warning(true)


# A room with a trophy still in it waits for the trophy to be taken before the warning.
func _has_trophy(a_room: Node) -> bool:
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if a_room.is_ancestor_of(trophy) and not trophy.taken:
			return true
	return false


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
	woken = true   # the chase is on (the music starts now)
	busy = false


# --- Music ----------------------------------------------------------------------

func _update_music(delta: float) -> void:
	if not _music.is_started() and _music_may_start():
		_music.start()
	_music.update(delta, false, 0.0)   # no countdown: it stays on its first layer


# No music in the tutorials. It starts in the first room after them, once the
# hatch you came up through has shut (right away if that room has no hatch).
func _music_may_start() -> bool:
	if woken:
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
