class_name RoomCutscene
extends Node2D

signal started
signal finished

@export var trigger: Node
@export var animation: StringName = &"cutscene"
@export var exit_velocity := Vector2.ZERO

const CAPTURE_TRANS := Tween.TRANS_SINE
const CAPTURE_EASE := Tween.EASE_IN_OUT
const HAND_BACK_TIME := 0.35

var playing := false
var _played := false
var then_play: Node = null
var _player: CharacterBody2D
var _to_remove: Array[Node] = []

@onready var timeline: AnimationPlayer = $AnimationPlayer
@onready var puppet: Node2D = get_node_or_null("DadPuppet")
@onready var camera: Camera2D = get_node_or_null("CutsceneCamera")


func _ready() -> void:
	add_to_group("room_cutscenes")
	timeline.playback_auto_capture = false
	if puppet:
		puppet.hide()
	if camera:
		camera.enabled = false


func _physics_process(_delta: float) -> void:
	if trigger == null or _played or playing:
		return
	if not trigger.has_method("is_on") or not trigger.is_on():
		return
	var director := get_tree().get_first_node_in_group("story_director")
	if director and (director.busy or director.climb_over):
		return
	play()


func mark_played() -> void:
	_played = true


static func for_trigger(tree: SceneTree, node: Node) -> RoomCutscene:
	for cutscene in tree.get_nodes_in_group("room_cutscenes"):
		if cutscene.trigger == node:
			return cutscene
	return null


func play() -> void:
	if playing:
		return
	var cut_away := _another_is_playing()
	playing = true
	_played = true
	if cut_away:
		await _play_as_cut_away()
	else:
		await _play_with_dad()
	for node in _to_remove:
		if is_instance_valid(node):
			node.queue_free()
	_to_remove.clear()
	playing = false
	finished.emit()


func _play_with_dad() -> void:
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = true
	_player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	if _player:
		while not (_player.is_on_floor() and Engine.time_scale == 1.0 and not DeathEffect.is_dying(_player)):
			await get_tree().physics_frame
		_freeze_player(true)
		_swap_in_puppet()
	var room_camera := get_viewport().get_camera_2d()
	_take_camera(room_camera)
	started.emit()

	timeline.play_with_capture(animation, -1.0, -1.0, 1.0, false, CAPTURE_TRANS, CAPTURE_EASE)
	await timeline.animation_finished
	if then_play and is_instance_valid(then_play) and then_play.has_method("play"):
		await then_play.play(self)

	_hand_camera_back(room_camera)
	if _player:
		_swap_out_puppet()
		_freeze_player(false)
	if director:
		director.busy = false


func _play_as_cut_away() -> void:
	var room := _my_room()
	var was_visible := room.visible if room else true
	var was_mode := room.process_mode if room else Node.PROCESS_MODE_INHERIT
	if room:
		room.visible = true
		room.process_mode = Node.PROCESS_MODE_INHERIT
	var from_camera := get_viewport().get_camera_2d()
	if camera:
		camera.offset = Vector2.ZERO
		camera.enabled = true
		camera.make_current()
	started.emit()

	timeline.play_with_capture(animation, -1.0, -1.0, 1.0, false, CAPTURE_TRANS, CAPTURE_EASE)
	await timeline.animation_finished

	if camera and from_camera and is_instance_valid(from_camera):
		from_camera.make_current()
		camera.enabled = false
	if room and is_instance_valid(room):
		room.visible = was_visible
		room.process_mode = was_mode


func _another_is_playing() -> bool:
	for cutscene in get_tree().get_nodes_in_group("room_cutscenes"):
		if cutscene != self and cutscene.playing:
			return true
	return false


func _my_room() -> Node2D:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	return node as Node2D


func sfx(sound_name: String, pitch := 1.0, volume_db := 0.0) -> void:
	Sfx.play(self, sound_name, pitch, volume_db)


func sound(stream: AudioStream, pitch := 1.0, volume_db := 0.0) -> void:
	CutsceneTools.play_sound(self, stream, pitch, volume_db)


func shake(amount := 4.0) -> void:
	CutsceneTools.shake_camera(self, amount)


func cut_to(cutscene_name: StringName) -> void:
	for cutscene in get_tree().get_nodes_in_group("room_cutscenes"):
		if cutscene != self and cutscene.name == cutscene_name:
			timeline.pause()
			await cutscene.play()
			if is_inside_tree():
				timeline.play()
			return
	push_warning("%s: cut_to() can't find a cutscene called %s" % [name, cutscene_name])


func remove(paths: Array) -> void:
	for path in paths:
		var node := get_node_or_null(path)
		if node == null:
			continue
		if node is CanvasItem:
			node.hide()
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_to_remove.append(node)


func _swap_in_puppet() -> void:
	if puppet == null:
		return
	puppet.global_position = _player.global_position
	for side in ["Left", "Right"]:
		var kid := puppet.get_node_or_null(side + "Kid") as CanvasItem
		var fist := _player.get_node_or_null(side + "Fist") as CanvasItem
		if kid and fist:
			kid.visible = fist.visible
	puppet.show()
	_player.hide()


func _swap_out_puppet() -> void:
	if puppet == null:
		return
	_player.global_position = puppet.global_position
	_player.velocity = exit_velocity
	_player.show()
	puppet.hide()


func _take_camera(room_camera: Camera2D) -> void:
	if camera == null or room_camera == null:
		return
	camera.global_position = room_camera.global_position
	camera.zoom = room_camera.zoom
	camera.offset = Vector2.ZERO
	camera.enabled = true
	camera.make_current()


func _hand_camera_back(room_camera: Camera2D) -> void:
	if camera == null or room_camera == null or not is_instance_valid(room_camera):
		return
	room_camera.make_current()
	if "slide_t" in room_camera:
		room_camera.slide_from = camera.global_position
		room_camera.slide_t = 0.0
	if not camera.zoom.is_equal_approx(room_camera.zoom):
		var own_zoom := room_camera.zoom
		room_camera.zoom = camera.zoom
		room_camera.create_tween().tween_property(room_camera, "zoom", own_zoom, HAND_BACK_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	camera.enabled = false


func _freeze_player(frozen: bool) -> void:
	if frozen:
		_player.velocity = Vector2.ZERO
		_player.set_meta("dying", true)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _player.has_meta("dying"):
			_player.remove_meta("dying")
		_player.process_mode = Node.PROCESS_MODE_INHERIT
