@tool
class_name PistonDoor
extends Node2D
# Two steel halves that slide apart to open a gap in a floor, ceiling or wall (a hatch, or a
# shutter in a wall: see door_half.gd).
# Opened by buttons/levers, or (entrance hatch) by the player coming up from below.

# The node's position is the TOP-LEFT corner of the gap.
# Opening, the halves slide away from the middle and are cut off at the gap's edges
# (picture and hitbox), so nothing sticks out past the door.
@export var size_tiles := 4:            # how many 8px metal tiles the gap is (wide, or tall if vertical)
	set(value):
		size_tiles = maxi(value, 1)
		queue_redraw()
@export var vertical := false:          # false = hatch in a floor/ceiling, true = door in a wall
	set(value):
		vertical = value
		queue_redraw()
@export var trigger_paths: Array[NodePath] = []         # buttons / levers that open it
@export var close_trigger_paths: Array[NodePath] = []   # buttons / levers that keep it SHUT while on
## Also opened by every button / lever with this Channel, in any room (for puzzles
## that span rooms). Wires are only drawn to the ones in this door's own room.
@export var channel := "":
	set(value):
		channel = value
		queue_redraw()
## Also kept SHUT while any button / lever with this channel is on, in any room.
@export var close_channel := "":
	set(value):
		close_channel = value
		queue_redraw()
## Open by default: it stays open and only close triggers / close channel can shut it
## (open triggers aren't needed). A keycard door starts already unlocked.
@export var start_open := false:
	set(value):
		start_open = value
		queue_redraw()
@export var require_all_triggers := true   # off: any one trigger is enough to open it
@export var entrance := false              # opens for the player coming up from below instead
@export var color := Color(0.94, 0.77, 0.25)   # lamp color (match the button)
@export var show_wires := true             # off: no wires drawn to its triggers (the lobby's trophy hatch)

const TILE := 8.0
const THICKNESS := 16.0         # how thick the door is (across the floor/wall)
const SLIDE_TIME := 0.15        # seconds to open or close
const ENTRANCE_REACH := 96.0    # entrance: opens when the player is this close below it (pixels)
const ENTRANCE_OPEN_COLOR := Color(0.3, 0.95, 0.4)
const ENTRANCE_SHUT_COLOR := Color(0.95, 0.2, 0.2)
const LAMP := preload("res://assets/sprites/pieces/door_lamp.png")   # its middle is tinted to the lamp's colour
const DOORWAY_MARGIN := 1.0     # the doorway check is this much smaller all round, so standing on or beside a shut door doesn't count
const DOORWAY_BODIES := 2 | 8   # who a door never shuts on: the Player and Enemy (guard) physics layers

var is_open := false
var _passed := false   # entrance: the player has come up through it, so it stays shut
var _triggers: Array[Node] = []
var _close_triggers: Array[Node] = []
var _halves: Array[DoorHalf] = []
var _lamp: Sprite2D
var _tween: Tween
var _player: Node2D
var _wired_open: Array[Node] = []    # in game: the wires' triggers, found once
var _wired_close: Array[Node] = []
var _wired_found := false


func _ready() -> void:
	# The wires are added in the editor too (they're not saved into the scene)
	if not entrance and show_wires and get_node_or_null("Wires") == null:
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
		# Buttons in rooms after ours aren't ready yet: look for channels once they are.
		_add_channel_triggers.call_deferred()


# Waking up after the Tower put our room to sleep: a button or lever in another
# room may have changed meanwhile. Nobody could see us, so jump straight there.
func _notification(what: int) -> void:
	if what != NOTIFICATION_ENABLED or Engine.is_editor_hint() or entrance or _lamp == null:
		return
	if _wants_open() != is_open:
		_set_open(not is_open, true)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var want_open: bool
	if entrance:
		want_open = _entrance_wants_open()
	else:
		want_open = _wants_open()
	# Never shut on Dad or a guard: stay open (or slide back open) until the doorway is clear.
	var closing_or_open := is_open or (_tween != null and _tween.is_running())
	if not want_open and closing_or_open and _someone_in_doorway():
		want_open = true
	if want_open != is_open:
		_set_open(want_open, false)


# Is the player or a guard inside the gap the halves close over? (Thrown kids don't hold a
# door: one caught in a shutting door is sent home, see hand.gd.)
func _someone_in_doorway() -> bool:
	var gap := get_gap_size()
	var rect := RectangleShape2D.new()
	rect.size = gap - Vector2.ONE * DOORWAY_MARGIN * 2.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = rect
	query.transform = global_transform * Transform2D(0.0, gap / 2.0)   # the gap's middle, turned like the door
	query.collision_mask = DOORWAY_BODIES
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func get_gap_size() -> Vector2:
	if vertical:
		return Vector2(THICKNESS, size_tiles * TILE)
	return Vector2(size_tiles * TILE, THICKNESS)


# Every button / lever in the game whose channel matches (they join the
# "puzzle_triggers" group when they're ready).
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
	_set_open(_wants_open(), true)


## The buttons / levers the wires run to: the trigger paths, plus channel triggers
## in this door's own room (wires don't run between rooms). Works in the editor too.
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


# --- Buttons and levers ---

func _wants_open() -> bool:
	if _any_on(_close_triggers):
		return false   # a closing trigger is on: shut, whatever else is on
	if start_open:
		return true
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
	if not instant:
		Sfx.play(self, "door_open" if open else "door_close")


func _slide_halves(instant: bool) -> void:
	if _tween:
		_tween.kill()
	if instant:
		for half in _halves:
			half.slide_to(half.get_target(is_open))
		return
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for half in _halves:
		_tween.tween_method(half.slide_to, half.position, half.get_target(is_open), SLIDE_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# Door lamp: the button color, dim while shut and hidden while open.
# Entrance hatch lamp: always shown, green while open and red while shut.
func _update_lamp() -> void:
	if entrance:
		_lamp.visible = true
		if is_open:
			_lamp.modulate = ENTRANCE_OPEN_COLOR
		else:
			_lamp.modulate = ENTRANCE_SHUT_COLOR
	else:
		_lamp.visible = not is_open
		if is_open:
			_lamp.modulate = color
		else:
			_lamp.modulate = color.darkened(0.6)


# --- Building the door ---

func _add_halves() -> void:
	var gap := get_gap_size()
	var half_size := gap
	if vertical:
		half_size.y /= 2.0
	else:
		half_size.x /= 2.0
	# Only the part of the halves inside the gap is drawn
	var clip := Polygon2D.new()
	clip.name = "Clip"
	clip.polygon = _rect(Vector2.ZERO, gap)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(clip)
	for i in 2:
		var half := DoorHalf.new()
		half.setup(half_size, i, vertical, Rect2(Vector2.ZERO, gap))
		clip.add_child(half)
		_halves.append(half)


# A lamp on the seam in the color of the button/lever that opens it
func _add_lamp() -> void:
	_lamp = Sprite2D.new()
	_lamp.texture = LAMP
	_lamp.centered = false
	_lamp.position = (get_gap_size() / 2.0 - Vector2(2, 2)).floor()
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
	# Channel names, so linked doors in other rooms are easy to spot
	var label := ""
	if start_open and not entrance:
		label = "open"
	if channel != "":
		label += ("  " if label != "" else "") + "ch: " + channel
	if close_channel != "":
		label += ("  " if label != "" else "") + "close: " + close_channel
	if label != "":
		draw_string(ThemeDB.fallback_font, Vector2(0, -3), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
