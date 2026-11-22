@tool
class_name PistonDoor
extends Node2D
# Two stone halves that slide apart to open a gap in a floor, ceiling or wall.
# Opened by buttons/levers, or (entrance hatch) by the player coming up from below.

# The node's position is the TOP-LEFT corner of the gap.
@export var size_tiles := 3:            # how many tiles the gap is (wide, or tall if vertical)
	set(value):
		size_tiles = maxi(value, 1)
		queue_redraw()
@export var vertical := false:          # false = hatch in a floor/ceiling, true = door in a wall
	set(value):
		vertical = value
		queue_redraw()
@export var trigger_paths: Array[NodePath] = []         # buttons / levers that open it
@export var close_trigger_paths: Array[NodePath] = []   # buttons / levers that keep it SHUT while on
@export var require_all_triggers := true   # off: any one trigger is enough to open it
@export var entrance := false              # opens for the player coming up from below instead
@export var color := Color(0.94, 0.77, 0.25)   # lamp color (match the button)

const TILE := 16.0
const SLIDE_TIME := 0.15        # seconds to open or close
const ENTRANCE_REACH := 96.0    # entrance: opens when the player is this close below it (pixels)
const ENTRANCE_OPEN_COLOR := Color(0.3, 0.95, 0.4)
const ENTRANCE_SHUT_COLOR := Color(0.95, 0.2, 0.2)

var is_open := false
var _passed := false   # entrance: the player has come up through it, so it stays shut
var _triggers: Array[Node] = []
var _close_triggers: Array[Node] = []
var _halves: Array[DoorHalf] = []
var _lamp: Polygon2D
var _lamp_socket: Polygon2D
var _tween: Tween
var _player: Node2D


func _ready() -> void:
	# The wires are added in the editor too (they're not saved into the scene)
	if not entrance and get_node_or_null("Wires") == null:
		var wires := DoorWire.new()
		wires.name = "Wires"
		add_child(wires)
	if Engine.is_editor_hint():
		return
	z_index = -1   # behind the room's tiles, so open halves hide inside the walls
	_triggers = _find_nodes(trigger_paths)
	_close_triggers = _find_nodes(close_trigger_paths)
	_add_halves()
	_add_lamp()
	if entrance:
		_set_open(false, true)
	else:
		_set_open(_wants_open(), true)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var want_open: bool
	if entrance:
		want_open = _entrance_wants_open()
	else:
		want_open = _wants_open()
	if want_open != is_open:
		_set_open(want_open, false)


func get_gap_size() -> Vector2:
	if vertical:
		return Vector2(TILE, size_tiles * TILE)
	return Vector2(size_tiles * TILE, TILE)


func _find_nodes(paths: Array[NodePath]) -> Array[Node]:
	var nodes: Array[Node] = []
	for path in paths:
		var node := get_node_or_null(path)
		if node:
			nodes.append(node)
	return nodes


# --- Buttons and levers ---

func _wants_open() -> bool:
	if _any_on(_close_triggers):
		return false   # a closing trigger is on: shut, whatever else is on
	if _triggers.is_empty():
		return not _close_triggers.is_empty()   # only closing triggers: open by default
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


# Levers and puzzle buttons both have is_on(). Anything else counts as off.
func _is_on(trigger) -> bool:
	return trigger.has_method("is_on") and trigger.is_on()


# --- Entrance hatch ---

# Open while the player is in the gap or right below it. Once they're completely
# above it, it slides shut behind them and stays shut (they can stand on it).
func _entrance_wants_open() -> bool:
	if _passed:
		return false
	if not _find_player():
		return false
	var gap := get_gap_size()
	var local := _player.global_position - global_position
	var in_column := local.x > -8.0 and local.x < gap.x + 8.0
	if in_column and local.y < -8.0 and is_open:
		_passed = true   # feet are clear of the gap: shut for good
		return false
	# Standing on top never opens it; once open, it stays open until their feet are clear
	var top := 2.0
	if is_open:
		top = -8.0
	return in_column and local.y > top and local.y < gap.y + ENTRANCE_REACH


func _find_player() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
	return _player != null


# --- Opening and closing ---

func _set_open(open: bool, instant: bool) -> void:
	is_open = open
	_update_lamp()
	_slide_halves(instant)


func _slide_halves(instant: bool) -> void:
	if _tween:
		_tween.kill()
	if instant:
		for half in _halves:
			half.position = half.get_target(is_open)
		return
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for half in _halves:
		_tween.tween_property(half, "position", half.get_target(is_open), SLIDE_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# Door lamp: the button color, dim while shut and hidden while open.
# Entrance hatch lamp: always shown, green while open and red while shut.
func _update_lamp() -> void:
	if entrance:
		_lamp.visible = true
		if is_open:
			_lamp.color = ENTRANCE_OPEN_COLOR
		else:
			_lamp.color = ENTRANCE_SHUT_COLOR
	else:
		_lamp.visible = not is_open
		if is_open:
			_lamp.color = color
		else:
			_lamp.color = color.darkened(0.6)
	_lamp_socket.visible = _lamp.visible


# --- Building the door ---

func _add_halves() -> void:
	var half_size := get_gap_size()
	if vertical:
		half_size.y /= 2.0
	else:
		half_size.x /= 2.0
	for i in 2:
		var half := DoorHalf.new()
		half.setup(half_size, i, vertical)
		add_child(half)
		_halves.append(half)


# A gem on the seam in the color of the button/lever that opens it
func _add_lamp() -> void:
	var center := get_gap_size() / 2.0
	_lamp_socket = Polygon2D.new()
	_lamp_socket.color = Color(0.08, 0.08, 0.1)
	_lamp_socket.polygon = _rect(center - Vector2(2.5, 2.5), Vector2(5, 5))
	_lamp_socket.z_index = 1
	add_child(_lamp_socket)
	_lamp = Polygon2D.new()
	_lamp.polygon = _rect(center - Vector2(1.5, 1.5), Vector2(3, 3))
	_lamp.z_index = 1
	add_child(_lamp)


func _rect(pos: Vector2, size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])


# In the editor: draw the closed door so you can see where it sits.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var gap := get_gap_size()
	draw_rect(Rect2(Vector2.ZERO, gap), Color(0.38, 0.4, 0.49))
	draw_rect(Rect2(Vector2.ZERO, gap), Color(0.18, 0.2, 0.25), false, 1.0)
	if vertical:
		draw_line(Vector2(0, gap.y / 2.0), Vector2(gap.x, gap.y / 2.0), Color(0.1, 0.1, 0.12))
	else:
		draw_line(Vector2(gap.x / 2.0, 0), Vector2(gap.x / 2.0, gap.y), Color(0.1, 0.1, 0.12))
	draw_rect(Rect2(gap / 2.0 - Vector2(2, 2), Vector2(4, 4)), color)
