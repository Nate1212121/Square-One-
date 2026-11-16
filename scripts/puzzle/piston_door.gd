@tool
extends Node2D
## Minecraft-style piston door: two flat metal halves that slide apart to open a gap,
## then slide shut again. Put it in a gap in a floor or ceiling (vertical = false: the
## halves slide left/right into the walls) or in a wall (vertical = true: they slide up/down).
## The node's position is the TOP-LEFT corner of the gap.
##
## Opens while ALL of its triggers are on: puzzle buttons (held down) and levers (flipped).
## (Untick "Require All Triggers" to have any one of them open it instead.)
## "Close trigger paths" do the opposite: while any of them is on, the door is shut.
## A door with only close triggers starts open and shuts while one is on.
## Wires are drawn from each trigger to the door (scripts/puzzle/door_wire.gd);
## wires to close triggers are dashed.
## An "entrance" hatch has no triggers: it opens when the player comes up from below
## and closes again once they're through, like a door shutting behind you.

@export var size_tiles := 3:            # how many tiles the gap is (wide, or tall if vertical)
	set(value):
		size_tiles = maxi(value, 1)
		queue_redraw()
@export var vertical := false:          # false = hatch in a floor/ceiling, true = door in a wall
	set(value):
		vertical = value
		queue_redraw()
@export var trigger_paths: Array[NodePath] = []   # buttons / levers that open it
@export var close_trigger_paths: Array[NodePath] = []   # buttons / levers that CLOSE it while they're on
@export var require_all_triggers := true    # on: opens only while EVERY trigger is on (off: any one is enough)
@export var entrance := false           # opens for the player coming up from below instead
@export var color := Color(0.94, 0.77, 0.25)     # lamp color (match the button)
@export var slide_time := 0.15          # seconds to open or close
@export var entrance_reach := 96.0      # entrance: opens when the player is this close below it (pixels)

const TILE := 16.0
const DoorWire := preload("res://scripts/puzzle/door_wire.gd")
const SLAB := preload("res://assets/sprites/door_slab.png")   # dungeon brick with iron bands
const IRON := Color(0.15, 0.16, 0.2)
const RIVET := Color(0.77, 0.79, 0.86)

var is_open := false
var _triggers: Array[Node] = []
var _close_triggers: Array[Node] = []
var _halves: Array[AnimatableBody2D] = []
var _closed_pos: Array[Vector2] = []
var _open_pos: Array[Vector2] = []
var _lamp: Polygon2D
var _lamp_socket: Polygon2D
var _tween: Tween
var _player: Node2D
var _passed := false   # entrance: the player has come up through it, so it stays shut


func _ready() -> void:
	# Wires to our buttons / levers (in the editor too; not saved into the scene)
	if not entrance and get_node_or_null("Wires") == null:
		var wires := DoorWire.new()
		wires.name = "Wires"
		add_child(wires)
	if Engine.is_editor_hint():
		return
	z_index = -1   # behind the room's tiles, so open halves hide inside the walls
	for path in trigger_paths:
		var node := get_node_or_null(path)
		if node:
			_triggers.append(node)
	for path in close_trigger_paths:
		var node := get_node_or_null(path)
		if node:
			_close_triggers.append(node)
	var gap := _gap_size()
	var half := gap   # each half covers half the gap
	if vertical:
		half.y = gap.y / 2.0
	else:
		half.x = gap.x / 2.0
	for i in 2:
		var body := AnimatableBody2D.new()
		body.sync_to_physics = false   # the collision moves exactly with the picture
		body.collision_layer = 1   # solid for the player and the babies
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = half
		shape.shape = rect
		body.add_child(shape)
		body.add_child(_plate(half, i))
		var closed := Vector2(half.x / 2.0 + half.x * i, half.y / 2.0) if not vertical \
			else Vector2(half.x / 2.0, half.y / 2.0 + half.y * i)
		var away := Vector2(-half.x if i == 0 else half.x, 0) if not vertical \
			else Vector2(0, -half.y if i == 0 else half.y)
		body.position = closed
		add_child(body)
		_halves.append(body)
		_closed_pos.append(closed)
		_open_pos.append(closed + away)
	# A gem on the seam that shows what opens this door (button/lever color)
	var c := gap / 2.0
	_lamp_socket = Polygon2D.new()
	_lamp_socket.color = Color(0.08, 0.08, 0.1)
	_lamp_socket.polygon = _rect(c - Vector2(2.5, 2.5), Vector2(5, 5))
	_lamp_socket.z_index = 1
	add_child(_lamp_socket)
	_lamp = Polygon2D.new()
	_lamp.polygon = _rect(c - Vector2(1.5, 1.5), Vector2(3, 3))
	_lamp.z_index = 1
	add_child(_lamp)
	_set_open(false if entrance else _wants_open(), true)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var want := _entrance_wants_open() if entrance else _wants_open()
	if want != is_open:
		_set_open(want, false)


func _wants_open() -> bool:
	if _any_on(_close_triggers):
		return false   # a closing button is held: shut, whatever else is pressed
	if _triggers.is_empty():
		return not _close_triggers.is_empty()   # only closing triggers: open by default
	if require_all_triggers:
		return _all_on(_triggers)
	return _any_on(_triggers)


func _all_on(list: Array[Node]) -> bool:
	for t in list:
		if not is_instance_valid(t) or not (t.get("active") or t.get("is_flipped")):
			return false
	return true


func _any_trigger_on() -> bool:
	return _any_on(_triggers)


func _any_on(list: Array[Node]) -> bool:
	for t in list:
		if not is_instance_valid(t):
			continue
		if t.get("active") or t.get("is_flipped"):   # puzzle button / friend's lever
			return true
	return false


## Entrance hatch: open while the player is in the gap or right below it. Once they're
## completely above it, it slides shut behind them and stays shut (they can stand on it).
func _entrance_wants_open() -> bool:
	if _passed:
		return false
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
		if _player == null:
			return false
	var gap := _gap_size()
	var local := _player.global_position - global_position
	var in_column := local.x > -8.0 and local.x < gap.x + 8.0
	if in_column and local.y < -8.0 and is_open:
		_passed = true   # feet are clear of the gap: shut for good
		return false
	# Opens only for a player below its top edge (standing on it never opens it),
	# then stays open until their feet are clear of the gap.
	var threshold := -8.0 if is_open else 2.0
	return in_column and local.y > threshold and local.y < gap.y + entrance_reach


func _set_open(open: bool, instant: bool) -> void:
	is_open = open
	if entrance:
		_lamp.color = Color(0.3, 0.95, 0.4) if open else Color(0.95, 0.2, 0.2)
	else:
		_lamp.color = color if open else color.darkened(0.6)
	_lamp.visible = not open or entrance
	_lamp_socket.visible = _lamp.visible
	if _tween:
		_tween.kill()
	var targets := _open_pos if open else _closed_pos
	if instant:
		for i in 2:
			_halves[i].position = targets[i]
		return
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for i in 2:
		_tween.tween_property(_halves[i], "position", targets[i], slide_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _gap_size() -> Vector2:
	return Vector2(TILE, size_tiles * TILE) if vertical else Vector2(size_tiles * TILE, TILE)


## One half's look: a dungeon stone slab with iron bands (tiled), an iron frame and rivets.
## index 0 = left/top half, 1 = right/bottom half (the seam is on the inner side).
func _plate(size: Vector2, index: int) -> Node2D:
	var root := Node2D.new()
	var slab := Polygon2D.new()
	slab.texture = SLAB
	slab.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	slab.polygon = _rect(-size / 2.0, size)
	slab.texture_offset = size / 2.0
	root.add_child(slab)
	# iron frame on the sides that don't already have a band
	var edges: Array[Rect2] = []
	if vertical:
		edges = [Rect2(-size.x / 2.0, -size.y / 2.0, 1, size.y), Rect2(size.x / 2.0 - 1, -size.y / 2.0, 1, size.y)]
		edges.append(Rect2(-size.x / 2.0, (size.y / 2.0 - 1) if index == 0 else -size.y / 2.0, size.x, 1))   # seam
	else:
		edges = [Rect2(-size.x / 2.0, -size.y / 2.0, 1, size.y), Rect2(size.x / 2.0 - 1, -size.y / 2.0, 1, size.y)]
	for e in edges:
		var bar := Polygon2D.new()
		bar.color = IRON
		bar.polygon = _rect(e.position, e.size)
		root.add_child(bar)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var rivet := Polygon2D.new()
		rivet.color = RIVET
		rivet.polygon = _rect(corner * (size / 2.0 - Vector2(2.5, 0.5)) - Vector2(0.5, 0.5), Vector2.ONE)
		root.add_child(rivet)
	return root


func _rect(pos: Vector2, size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])


## In the editor: show the closed door so you can see where it sits.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var gap := _gap_size()
	draw_rect(Rect2(Vector2.ZERO, gap), Color(0.38, 0.4, 0.49))
	draw_rect(Rect2(Vector2.ZERO, gap), Color(0.18, 0.2, 0.25), false, 1.0)
	if vertical:
		draw_line(Vector2(0, gap.y / 2.0), Vector2(gap.x, gap.y / 2.0), Color(0.1, 0.1, 0.12))
	else:
		draw_line(Vector2(gap.x / 2.0, 0), Vector2(gap.x / 2.0, gap.y), Color(0.1, 0.1, 0.12))
	draw_rect(Rect2(gap / 2.0 - Vector2(2, 2), Vector2(4, 4)), color)
