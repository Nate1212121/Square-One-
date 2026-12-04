class_name RoomCutscene
extends Node2D
# A cutscene keyframed right in a room (the trophy room: scenes/rooms/penthouse/trophy_room.tscn).
# Put one in a room scene with an AnimationPlayer child and keyframe anything in the room
# with it: the trophy, the shutters, a puppet of Dad, a camera, captions. It plays where it
# happens, with the room all around it.
#
# Children it uses (only the AnimationPlayer is needed):
#   AnimationPlayer  the timeline. It plays the animation named `animation`.
#   DadPuppet        Dad's stand-in for the cutscene (the real Dad isn't in the room scene, so
#                    the timeline can't reach him). When it starts, the puppet takes Dad's
#                    place and Dad hides; when it ends, Dad comes back where the puppet is.
#   CutsceneCamera   a Camera2D to keyframe (position and zoom). It takes over from the room
#                    camera when it starts and hands back, sliding, when it ends.
#
# Capture tracks: set a track's Update Mode to Capture and put its first key a little after
# 0 s, and it glides from wherever the thing was when the cutscene started to that key. Use
# it on DadPuppet's position (Dad could have come from anywhere) and CutsceneCamera's
# position and zoom (the room camera could be looking anywhere).
#
# Call Method keys on this node: sfx() and sound() play sounds, shake() shakes the camera,
# and wait_for() stops the timeline while something else plays (a cut away outside).
#
# Starting it: give it a `trigger` (anything with is_on(): the trophy, a button, a lever) and
# it plays the first time that turns on. Or call play() from code and await it. It plays
# once (until the game restarts). Dad is frozen while it plays, and can't be hurt.

signal started
signal finished

## Plays the first time this turns on (anything with is_on(): the trophy, a button, a
## lever). Leave it empty to start it from code with play().
@export var trigger: Node
## The animation to play (in the AnimationPlayer).
@export var animation: StringName = &"cutscene"

# How capture tracks glide into their first key
const CAPTURE_TRANS := Tween.TRANS_SINE
const CAPTURE_EASE := Tween.EASE_IN_OUT
const HAND_BACK_TIME := 0.35   # the room camera eases back to its own zoom (it slides itself)

var playing := false
var _played := false
var _player: CharacterBody2D

@onready var timeline: AnimationPlayer = $AnimationPlayer
@onready var puppet: Node2D = get_node_or_null("DadPuppet")
@onready var camera: Camera2D = get_node_or_null("CutsceneCamera")


func _ready() -> void:
	add_to_group("room_cutscenes")
	# Capture only when the cutscene starts (play() asks for it): resuming after
	# wait_for() must carry on from where it stopped.
	timeline.playback_auto_capture = false
	if puppet:
		puppet.hide()
	if camera:
		camera.enabled = false   # the room camera stays in charge until we play


func _physics_process(_delta: float) -> void:
	if trigger == null or _played or playing:
		return
	if not trigger.has_method("is_on") or not trigger.is_on():
		return
	var director := get_tree().get_first_node_in_group("story_director")
	if director and (director.busy or director.climb_over):
		return   # another cutscene first
	play()


# It won't play now (its trigger was set from code, like "skip to room" taking the trophy).
func mark_played() -> void:
	_played = true


# The cutscene that `node` starts (its trigger), or null.
static func for_trigger(tree: SceneTree, node: Node) -> RoomCutscene:
	for cutscene in tree.get_nodes_in_group("room_cutscenes"):
		if cutscene.trigger == node:
			return cutscene
	return null


# Plays the whole cutscene; await it.
func play() -> void:
	if playing:
		return
	playing = true
	_played = true
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = true   # no pausing, and no other cutscene, while it plays
	_player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	if _player:
		# Wait until Dad has landed (not mid-throw, mid-death or in slow motion)
		while not (_player.is_on_floor() and Engine.time_scale == 1.0 and not DeathEffect.is_dying(_player)):
			await get_tree().physics_frame
		_freeze_player(true)
		_swap_in_puppet()
	var room_camera := get_viewport().get_camera_2d()
	_take_camera(room_camera)
	started.emit()

	timeline.play_with_capture(animation, -1.0, -1.0, 1.0, false, CAPTURE_TRANS, CAPTURE_EASE)
	await timeline.animation_finished

	_hand_camera_back(room_camera)
	if _player:
		_swap_out_puppet()
		_freeze_player(false)
	if director:
		director.busy = false
	playing = false
	finished.emit()


# --- For Call Method keys ----------------------------------------------------

## Plays a sound from the sound bank (scripts/audio/sound_bank.gd), like "trophy_chime".
func sfx(sound_name: String, pitch := 1.0, volume_db := 0.0) -> void:
	Sfx.play(self, sound_name, pitch, volume_db)


## Plays a sound file once.
func sound(stream: AudioStream, pitch := 1.0, volume_db := 0.0) -> void:
	CutsceneTools.play_sound(self, stream, pitch, volume_db)


## Shakes the camera (bigger = harder).
func shake(amount := 4.0) -> void:
	CutsceneTools.shake_camera(self, amount)


## Stops the timeline, calls `method` on the node at `path` (from this node) and waits
## for it to finish, then carries on. For cutting away somewhere else (AlarmCutaway).
func wait_for(path: NodePath, method: StringName = &"play") -> void:
	var node := get_node_or_null(path)
	if node == null or not node.has_method(method):
		push_warning("%s: wait_for() can't find %s.%s()" % [name, path, method])
		return
	timeline.pause()
	await Callable(node, method).call()
	if is_inside_tree():
		timeline.play()   # carries on from where it stopped


# --- Dad and the camera ------------------------------------------------------

# The puppet takes Dad's place (his kids too: a thrown one stays missing).
func _swap_in_puppet() -> void:
	if puppet == null:
		return
	puppet.global_position = _player.global_position
	for side in ["Left", "Right"]:
		var kid := puppet.get_node_or_null(side + "Kid") as CanvasItem
		var fist := _player.get_node_or_null(side + "Fist") as CanvasItem
		if kid and fist:
			kid.visible = fist.visible   # (StoryDirector brings a thrown kid home as we start)
	puppet.show()
	_player.hide()


# Dad comes back where the puppet ended up.
func _swap_out_puppet() -> void:
	if puppet == null:
		return
	_player.global_position = puppet.global_position
	_player.velocity = Vector2.ZERO
	_player.show()
	puppet.hide()


# The cutscene camera starts exactly where the room camera is (capture tracks glide on from there).
func _take_camera(room_camera: Camera2D) -> void:
	if camera == null or room_camera == null:
		return
	camera.global_position = room_camera.global_position
	camera.zoom = room_camera.zoom
	camera.offset = Vector2.ZERO
	camera.enabled = true
	camera.make_current()


# The room camera slides back from wherever the cutscene camera ended up.
func _hand_camera_back(room_camera: Camera2D) -> void:
	if camera == null or room_camera == null or not is_instance_valid(room_camera):
		return
	room_camera.make_current()
	if "slide_t" in room_camera:   # a RoomCamera: use its own slide between rooms
		room_camera.slide_from = camera.global_position
		room_camera.slide_t = 0.0
	if not camera.zoom.is_equal_approx(room_camera.zoom):
		var own_zoom := room_camera.zoom
		room_camera.zoom = camera.zoom
		room_camera.create_tween().tween_property(room_camera, "zoom", own_zoom, HAND_BACK_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	camera.enabled = false


# Frozen for the cutscene: Dad can't move, and can't die either (DeathEffect.kill skips a
# player marked "dying"; guards and turrets ignore one). Same as StoryDirector's.
func _freeze_player(frozen: bool) -> void:
	if frozen:
		_player.velocity = Vector2.ZERO
		_player.set_meta("dying", true)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _player.has_meta("dying"):
			_player.remove_meta("dying")
		_player.process_mode = Node.PROCESS_MODE_INHERIT
