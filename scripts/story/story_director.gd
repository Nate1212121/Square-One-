class_name StoryDirector
extends Node
# Runs the story of the climb (StoryDirector node in game.tscn): calm tutorial rooms, the
# trophy cutscene when the trophy is stolen, and the music from the first room after the
# tutorials on (the calm track while climbing, the chase track once the trophy is taken).
# There's no time limit. It also adds the pause menu, whose room select calls skip_to().

const HUD_SCENE := preload("res://scenes/story/story_hud.tscn")

# The trophy's alarm cutaway plays in full only once (short after "back to square one")
static var warned := false

var calm_rooms := 2      # rooms before the building wakes up (grows to the number of tutorials)
var silent_rooms := 2    # rooms with no music (grows to the number of tutorials)

var player: CharacterBody2D
var room: Node2D         # the room the player is in
var rooms_seen := 0
var _visited := {}       # rooms already counted (dropping back into one doesn't count again)
var woken := false       # the building is after Dad (no trophy cutscene after this)
var stolen := false      # Dad has the trophy: the chase music plays
var busy := false        # a cutscene is playing
var climb_over := false  # the roof's ending has started: nothing here starts again

var _flash: ColorRect
var _music: LayeredMusic
var _trophy_moment: TrophyMoment
var _big_caption: Label


func _ready() -> void:
	add_to_group("story_director")
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower and "tutorial_rooms" in tower:
		calm_rooms = maxi(calm_rooms, tower.tutorial_rooms.size())
		silent_rooms = maxi(silent_rooms, tower.tutorial_rooms.size())

	var hud := HUD_SCENE.instantiate()
	add_child(hud)
	_flash = hud.get_node("Screen/Flash")
	_big_caption = hud.get_node("Screen/BigCaption")

	_music = LayeredMusic.new()
	add_child(_music)
	_trophy_moment = TrophyMoment.new()
	add_child(_trophy_moment)
	add_child(PauseMenu.new())   # P / Escape (scripts/ui/pause_menu.gd)
	add_child(preload("res://scripts/ui/interact_prompt.gd").new())   # E over levers, binoculars, keycard doors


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
	# Past the tutorials the building wakes up (no cutscene), unless this room has a
	# trophy: then taking it is what wakes the building, with the trophy cutscene.
	if not woken and rooms_seen == calm_rooms + 1 and not _has_trophy(here):
		woken = true


# Taking the trophy (scripts/story/trophy.gd) is what wakes the building up.
func trophy_stolen(trophy: Node2D = null) -> void:
	# A cutscene keyframed in the trophy's room plays itself (it's watching the trophy)
	var cutscene := RoomCutscene.for_trigger(get_tree(), trophy) if trophy else null
	if cutscene:
		await cutscene.finished
		warned = true
		woken = true   # the chase is on
		stolen = true
		return
	if woken or busy:
		return
	if trophy == null:
		woken = true
		stolen = true
		return
	_play_trophy_moment(trophy)


# A room with a trophy still in it waits for the trophy to be taken.
func _has_trophy(a_room: Node) -> bool:
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if a_room.is_ancestor_of(trophy) and not trophy.taken:
			return true
	return false


# --- The trophy -----------------------------------------------------------------

func _play_trophy_moment(trophy: Node2D) -> void:
	busy = true
	# Wait until the player has landed (not mid-throw or mid-death)
	while not (player.is_on_floor() and Engine.time_scale == 1.0 and not DeathEffect.is_dying(player)):
		await get_tree().physics_frame
	_freeze_player(true)
	await _trophy_moment.play(trophy, player, _big_caption, _flash)
	warned = true
	stolen = true
	if climb_over:          # the ending has the player now
		busy = false
		return
	_freeze_player(false)
	woken = true   # the chase is on
	busy = false


# --- Music ----------------------------------------------------------------------

func _update_music(delta: float) -> void:
	if not _music.is_started() and _music_may_start():
		_music.start()
	# The calm track until the trophy's taken, then the chase track. (No countdown: the
	# seconds-left is never low enough for the chase track to go sharp.)
	_music.update(delta, stolen, INF)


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


# --- Skipping (the pause menu's room select) -------------------------------------

## Testing: Dad goes straight to `target`'s PlayerStart (or its middle). The Tower sees him
## in the new room on its next physics frame.
func skip_to(target: Node2D) -> void:
	if busy or climb_over or player == null:
		return
	var start := target.get_node_or_null("PlayerStart") as Node2D
	if start:
		player.global_position = start.global_position
	elif target.has_method("get_world_rect"):
		player.global_position = target.get_world_rect().get_center()
	player.velocity = Vector2.ZERO
	var cam := get_viewport().get_camera_2d()
	if cam and "has_room" in cam:
		cam.has_room = false   # (the room camera snaps to the new room, like after a death)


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
