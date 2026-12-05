@tool
class_name PistonDoor
extends Node2D

@export var vertical := false:
	set(value):
		vertical = value
		queue_redraw()
@export var trigger_paths: Array[NodePath] = []
@export var close_trigger_paths: Array[NodePath] = []
@export var channel := "":
	set(value):
		channel = value
		queue_redraw()
@export var close_channel := "":
	set(value):
		close_channel = value
		queue_redraw()
@export var start_open := false:
	set(value):
		start_open = value
		queue_redraw()
@export var require_all_triggers := true
@export var entrance := false
@export var color := Color(0.94, 0.77, 0.25)
@export var show_wires := true

const TILE := 8.0
const SIZE_TILES := 4
const THICKNESS := 16.0
const LIP := 4.0
const SHEET := preload("res://assets/sprites/pieces/piston_door.png")
const FRAME_UNLOCKED := 3
const FRAME_SLAM := 4
const UNLOCK_TIME := 0.1
const OPEN_TIME := 0.16
const SLAM_TIME := 0.12
const BOUNCE_TIME := 0.05
const LOCK_TIME := 0.09
const ENTRANCE_REACH := 96.0
const ENTRANCE_OPEN_COLOR := Color(0.3, 0.95, 0.4)
const ENTRANCE_SHUT_COLOR := Color(0.95, 0.2, 0.2)
const LAMP := preload("res://assets/sprites/pieces/door_lamp.png")
const DOORWAY_MARGIN := 1.0
const DOORWAY_BODIES := 2 | 8
const SEAL_MARGIN := 8.0

var is_open := false
var held := false
var _passed := false
var _sealed := false
var _triggers: Array[Node] = []
var _close_triggers: Array[Node] = []
var _halves: Array[DoorHalf] = []
var _lamp: Sprite2D
var _tween: Tween
var _shut := true
var _bolt := 0.0
var _player: Node2D
var _wired_open: Array[Node] = []
var _wired_close: Array[Node] = []
var _wired_found := false


func _ready() -> void:
	if get_node_or_null("Wires") == null:
		var wires := DoorWire.new()
		wires.name = "Wires"
		add_child(wires)
	if Engine.is_editor_hint():
		return
	z_index = -1
	_triggers = _find_nodes(trigger_paths)
	_close_triggers = _find_nodes(close_trigger_paths)
	_add_halves()
	_add_lamp()
	if entrance:
		_set_open(false, true)
	else:
		_set_open(_wants_open(), true)
		_add_channel_triggers.call_deferred()


func _notification(what: int) -> void:
	if what != NOTIFICATION_ENABLED or Engine.is_editor_hint() or entrance or _lamp == null or held:
		return
	if _wants_open_now() != is_open:
		_set_open(not is_open, true)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or held:
		return
	var want_open: bool
	if entrance:
		want_open = _entrance_wants_open()
	else:
		want_open = _wants_open_now()
	var closing_or_open := is_open or (_tween != null and _tween.is_running())
	if not want_open and closing_or_open and _someone_in_doorway():
		want_open = true
	if want_open != is_open:
		_set_open(want_open, false)


func _someone_in_doorway() -> bool:
	var gap := get_gap_size()
	var rect := RectangleShape2D.new()
	rect.size = gap - Vector2.ONE * DOORWAY_MARGIN * 2.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = rect
	query.transform = global_transform * Transform2D(0.0, gap / 2.0)
	query.collision_mask = DOORWAY_BODIES
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func get_gap_size() -> Vector2:
	if vertical:
		return Vector2(THICKNESS, SIZE_TILES * TILE)
	return Vector2(SIZE_TILES * TILE, THICKNESS)


func _add_channel_triggers() -> void:
	for trigger in get_tree().get_nodes_in_group("puzzle_triggers"):
		var ch = trigger.get("channel")
		if channel != "" and ch == channel and not _triggers.has(trigger):
			_triggers.append(trigger)
		if close_channel != "" and ch == close_channel and not _close_triggers.has(trigger):
			_close_triggers.append(trigger)
	_wired_open = get_wired_triggers(false)
	_wired_close = get_wired_triggers(true)
	_wired_found = true
	_set_open(_wants_open_now(), true)


func get_wired_triggers(closing: bool) -> Array[Node]:
	if _wired_found:
		return _wired_close if closing else _wired_open
	var nodes := _find_nodes(close_trigger_paths if closing else trigger_paths)
	var ch := close_channel if closing else channel
	var room := _my_room()
	if ch == "" or room == null:
		return nodes
	for node in room.find_children("*", "", true, false):
		if node is PistonDoor or nodes.has(node):
			continue
		if node.get("channel") == ch:
			nodes.append(node)
	return nodes


func _my_room() -> Node:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	return node


func _find_nodes(paths: Array[NodePath]) -> Array[Node]:
	var nodes: Array[Node] = []
	for path in paths:
		var node := get_node_or_null(path)
		if node:
			nodes.append(node)
	return nodes


func would_move() -> bool:
	return not entrance and _wants_open_now() != is_open


func _wants_open_now() -> bool:
	return _wants_open() and not _sealed_behind()


func _wants_open() -> bool:
	if _any_on(_close_triggers):
		return false
	if start_open:
		return true
	if _triggers.is_empty():
		return not _close_triggers.is_empty()
	if require_all_triggers:
		return _all_on(_triggers)
	return _any_on(_triggers)


func _all_on(triggers: Array[Node]) -> bool:
	for trigger in triggers:
		if not is_instance_valid(trigger) or not _is_on(trigger):
			return false
	return true


func _any_on(triggers: Array[Node]) -> bool:
	for trigger in triggers:
		if is_instance_valid(trigger) and _is_on(trigger):
			return true
	return false


func _is_on(trigger) -> bool:
	return trigger.has_method("is_on") and trigger.is_on()


func _entrance_wants_open() -> bool:
	if not _find_player():
		return false
	var gap := get_gap_size()
	var local := _player.global_position - global_position
	var in_column := local.x > -8.0 and local.x < gap.x + 8.0
	if _passed:
		if not (in_column and local.y > gap.y + 8.0):
			return false
		_passed = false
	if in_column and local.y < -8.0 and is_open:
		_passed = true
		return false
	var top := 2.0
	if is_open:
		top = -8.0
	return in_column and local.y > top and local.y < gap.y + ENTRANCE_REACH


func _find_player() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
	return _player != null


func _sealed_behind() -> bool:
	if not vertical or name != "ExitDoor":
		return false
	var room := _my_room() as Room
	if room == null or not _find_player():
		return false
	var area := room.get_world_rect()
	var at := _player.global_position
	if area.has_point(at):
		_sealed = false
	elif not _sealed:
		var middle := global_transform * (get_gap_size() / 2.0)
		var reach := get_gap_size().x / 2.0 + SEAL_MARGIN
		if middle.x > area.get_center().x:
			_sealed = at.x > middle.x + reach
		else:
			_sealed = at.x < middle.x - reach
	return _sealed


func _set_open(open: bool, instant: bool) -> void:
	is_open = open
	if instant:
		_snap()
	else:
		_animate()
		if open:
			Sfx.play(self, "door_open")
	_update_lamp()


func _snap() -> void:
	if _tween:
		_tween.kill()
	_shut = not is_open
	_bolt = 1.0 if is_open else 0.0
	for half in _halves:
		half.slide_to(half.get_target(is_open))
		half.set_nudge(0.0)
	_show_bolt()


func _animate() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if is_open:
		_animate_open()
	else:
		_animate_close()


func _animate_open() -> void:
	if _shut:
		_tween.tween_method(_unlocking, _bolt, 1.0, UNLOCK_TIME * (1.0 - _bolt))
		_tween.tween_callback(_unseal)
	_slide(OPEN_TIME, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)


func _animate_close() -> void:
	if _shut:
		_tween.tween_method(_locking, _bolt, 0.0, LOCK_TIME * _bolt)
		return
	_slide(SLAM_TIME, Tween.TRANS_QUAD, Tween.EASE_IN)
	_tween.tween_callback(_slam)
	_tween.tween_method(_bounce, 1.0, 0.0, BOUNCE_TIME)
	_tween.tween_method(_locking, 1.0, 0.0, LOCK_TIME)


func _slide(time: float, trans: Tween.TransitionType, easing: Tween.EaseType) -> void:
	for i in _halves.size():
		var half := _halves[i]
		var tween := _tween.parallel() if i > 0 else _tween
		tween.tween_method(half.slide_to, half.position, half.get_target(is_open), time) \
			.set_trans(trans).set_ease(easing)


func _unlocking(bolt: float) -> void:
	_bolt = bolt
	_show_bolt()
	var crack := 1.0 if int(bolt * 6.0) % 2 == 1 else 0.0
	for half in _halves:
		half.set_nudge(crack)


func _unseal() -> void:
	_shut = false
	_update_lamp()
	for half in _halves:
		half.set_nudge(0.0)


func _slam() -> void:
	_shut = true
	_update_lamp()
	for half in _halves:
		half.set_frame(FRAME_SLAM)
	Sfx.play(self, "door_close")


func _bounce(pixels: float) -> void:
	for half in _halves:
		half.set_nudge(pixels)


func _locking(bolt: float) -> void:
	_bolt = bolt
	_show_bolt()
	for half in _halves:
		half.set_nudge(0.0)


func _show_bolt() -> void:
	for half in _halves:
		half.set_frame(roundi(_bolt * FRAME_UNLOCKED))


func _update_lamp() -> void:
	if entrance:
		_lamp.visible = true
		if is_open:
			_lamp.modulate = ENTRANCE_OPEN_COLOR
		else:
			_lamp.modulate = ENTRANCE_SHUT_COLOR
	else:
		_lamp.visible = _shut
		if is_open:
			_lamp.modulate = color
		else:
			_lamp.modulate = color.darkened(0.6)


func _add_halves() -> void:
	var gap := get_gap_size()
	var half_size := gap
	if vertical:
		half_size.y /= 2.0
	else:
		half_size.x /= 2.0
	var clip := Polygon2D.new()
	clip.name = "Clip"
	clip.polygon = _rect(Vector2.ZERO, gap)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(clip)
	for i in 2:
		var half := DoorHalf.new()
		half.setup(half_size, i, vertical, Rect2(Vector2.ZERO, gap), LIP, _sheet(), _half_row(i))
		clip.add_child(half)
		_halves.append(half)


func _sheet() -> Texture2D:
	return SHEET


func _half_row(index: int) -> int:
	return (2 if vertical else 0) + index


func _add_lamp() -> void:
	_lamp = Sprite2D.new()
	_lamp.texture = LAMP
	_lamp.centered = false
	_lamp.position = _lamp_position()
	_lamp.z_index = 1
	add_child(_lamp)


func _lamp_position() -> Vector2:
	return (get_gap_size() / 2.0 - Vector2(2, 2)).floor()


func _rect(pos: Vector2, size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var cell := Vector2(DoorHalf.CELL, DoorHalf.CELL)
	for i in 2:
		var at := Vector2(0, i * cell.y) if vertical else Vector2(i * cell.x, 0)
		draw_texture_rect_region(_sheet(), Rect2(at, cell), Rect2(Vector2(0, _half_row(i) * cell.y), cell))
	_draw_lamp()
	var label := ""
	if start_open and not entrance:
		label = "open"
	if channel != "":
		label += ("  " if label != "" else "") + "ch: " + channel
	if close_channel != "":
		label += ("  " if label != "" else "") + "close: " + close_channel
	if label != "":
		draw_string(ThemeDB.fallback_font, Vector2(0, -3), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)


func _draw_lamp() -> void:
	draw_texture(LAMP, _lamp_position(), ENTRANCE_SHUT_COLOR if entrance else color)
