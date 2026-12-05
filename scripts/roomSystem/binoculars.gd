class_name Binoculars
extends Node2D

const SIZE := Vector2(16, 16)
const PLAYER_REACH := 6.0
const ZOOM_TIME := 0.6
const PROMPT_FADE := 6.0
const HINT_DELAY := 0.4
const BARS := Color(0.09, 0.082, 0.12)
const KEY_E := preload("res://assets/sprites/tutorial/key_E.png")

enum { IDLE, LOOKING }

var _state := IDLE
var _t := 0.0
var _wanted := 0.0
var _looked_for := 0.0
var _room: Room
var _player: CharacterBody2D
var _cam: RoomCamera
var _look: Node2D
var _old_target: Node2D
var _base_zoom := Vector2.ONE
var _room_zoom := Vector2.ONE
var _bars: Node2D
var _hint_layer: CanvasLayer
var _hint: Sprite2D

@onready var _prompt: Sprite2D = $Prompt


func _ready() -> void:
	process_physics_priority = -1
	_prompt.modulate.a = 0.0
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	_room = node as Room
	if _room == null:
		push_warning("%s: Binoculars have to be inside a room." % name)
		set_physics_process(false)
	if not Engine.is_editor_hint():
		add_to_group("interactable")


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if _player == null:
			return
	if _state == IDLE:
		var usable := can_interact(_player)
		var own_prompt := usable and get_tree().get_first_node_in_group("interact_prompt") == null
		_prompt.modulate.a = move_toward(_prompt.modulate.a, 1.0 if own_prompt else 0.0, delta * PROMPT_FADE)
		if usable and Input.is_action_just_pressed("interact"):
			_raise()
		return

	_looked_for += delta
	if _wanted > 0.0 and _wants_to_stop():
		_lower()
	_t = move_toward(_t, _wanted, delta / ZOOM_TIME)
	_frame(smoothstep(0.0, 1.0, _t))
	_hint.modulate.a = move_toward(_hint.modulate.a, 1.0 if _wanted > 0.0 and _looked_for > HINT_DELAY else 0.0, delta * PROMPT_FADE)
	if _wanted == 0.0 and _t == 0.0:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if _state != LOOKING or _wanted == 0.0:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_lower()


func can_interact(by: Node2D) -> bool:
	var body := by as CharacterBody2D
	if _state != IDLE or _room == null or body == null:
		return false
	if DeathEffect.is_dying(body) or not body.is_on_floor():
		return false
	if body.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	if Engine.time_scale != 1.0:
		return false
	if not _reach_box().has_point(body.global_position):
		return false
	var director := get_tree().get_first_node_in_group("story_director")
	if director and (director.busy or director.climb_over):
		return false
	var cam := get_viewport().get_camera_2d() as RoomCamera
	if cam == null or not cam.has_room or cam.slide_t < 1.0:
		return false
	return cam.current_room.is_equal_approx(_room.get_world_rect())


func prompt_position() -> Vector2:
	return global_position + Vector2(0, -SIZE.y - 4.0)


func _reach_box() -> Rect2:
	return Rect2(global_position + Vector2(-SIZE.x / 2.0, -SIZE.y), SIZE).grow(PLAYER_REACH)


func _wants_to_stop() -> bool:
	for action in ["interact", "jump", "move_left", "move_right", "downward", "throw", "recall"]:
		if Input.is_action_just_pressed(action):
			return true
	return false


func _raise() -> void:
	_cam = get_viewport().get_camera_2d() as RoomCamera
	_base_zoom = _cam.zoom
	var rect := _room.get_world_rect()
	var view := _cam.get_viewport_rect().size
	var fit := minf(view.x / rect.size.x, view.y / rect.size.y)
	_room_zoom = Vector2(fit, fit) if fit < _base_zoom.x else _base_zoom

	_state = LOOKING
	_t = 0.0
	_wanted = 1.0
	_looked_for = 0.0
	_prompt.modulate.a = 0.0
	_freeze_player(true)
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = true
	_old_target = _cam.target
	_look = Node2D.new()
	_look.name = "BinocularsLook"
	_room.add_child(_look)
	_add_bars(rect)
	_add_hint()
	_frame(0.0)
	Sfx.play(self, "binoculars_up")


func _lower() -> void:
	if _wanted == 0.0:
		return
	_wanted = 0.0
	Sfx.play(self, "binoculars_down")


func _frame(e: float) -> void:
	_cam.zoom = _base_zoom.lerp(_room_zoom, e)
	var from := _old_target.global_position if is_instance_valid(_old_target) else _player.global_position
	_look.global_position = from.lerp(_room.get_world_rect().get_center(), e)
	_cam.target = _look


func _finish() -> void:
	_state = IDLE
	_cam.zoom = _base_zoom
	_cam.target = _old_target if is_instance_valid(_old_target) else _player
	_look.queue_free()
	_bars.queue_free()
	_hint_layer.queue_free()
	_freeze_player(false)
	var director := get_tree().get_first_node_in_group("story_director")
	if director:
		director.busy = false


func _add_bars(rect: Rect2) -> void:
	_bars = Node2D.new()
	_bars.name = "BinocularsBars"
	_bars.top_level = true
	_bars.z_as_relative = false
	_bars.z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	_bars.draw.connect(_draw_bars.bind(rect))
	add_child(_bars)
	_bars.global_position = Vector2.ZERO


func _draw_bars(rect: Rect2) -> void:
	var far := 4096.0
	var outer := rect.grow(far)
	_bars.draw_rect(Rect2(outer.position.x, outer.position.y, outer.size.x, far), BARS)
	_bars.draw_rect(Rect2(outer.position.x, rect.end.y, outer.size.x, far), BARS)
	_bars.draw_rect(Rect2(outer.position.x, rect.position.y, far, rect.size.y), BARS)
	_bars.draw_rect(Rect2(rect.end.x, rect.position.y, far, rect.size.y), BARS)


func _add_hint() -> void:
	_hint_layer = CanvasLayer.new()
	_hint_layer.layer = 15
	_hint = Sprite2D.new()
	_hint.texture = KEY_E
	_hint.centered = false
	var view := get_viewport_rect().size
	_hint.position = (view - KEY_E.get_size() - Vector2(6, 6)).round()
	_hint.modulate.a = 0.0
	_hint_layer.add_child(_hint)
	add_child(_hint_layer)


func _freeze_player(frozen: bool) -> void:
	if frozen:
		_player.velocity = Vector2.ZERO
		_player.set_meta("dying", true)
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		if _player.has_meta("dying"):
			_player.remove_meta("dying")
		_player.process_mode = Node.PROCESS_MODE_INHERIT
