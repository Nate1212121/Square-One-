@tool
class_name Tower
extends Node2D

signal room_entered(room: Room)

const ExitLift := preload("res://scripts/roomSystem/exit_lift.gd")
const DebugStartScript := preload("res://scripts/roomSystem/debug_start.gd")
const TILE := 8.0

enum Snap { SCREENS, TILES, OFF }

@export var snap := Snap.SCREENS:
	set(value):
		snap = value
		queue_redraw()
@export var start_room: Room

enum { ASLEEP, NEARBY, HERE }

var current: Room
var entry_spot = null
var first_spots := {}
var entered_at := {}
var player: Node2D
var exit_lift: ExitLift
var tutorial_rooms: Array[Room] = []
var _layout: Array[Rect2] = []


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	set_process(false)
	exit_lift = ExitLift.new()
	exit_lift.name = "ExitLift"
	exit_lift.tower = self
	add_child(exit_lift)
	move_child(exit_lift, 0)

	var rooms := get_rooms()
	if rooms.is_empty():
		push_error("Tower: no rooms.")
		return
	for room in rooms:
		if room.scene_file_path.contains("/tutorial/"):
			tutorial_rooms.append(room)

	player = get_tree().root.find_child("Player", true, false) as Node2D
	exit_lift.player = player
	var debug_start := _active_debug_start()
	if debug_start:
		_start_at_debug_start(debug_start)
		return
	var start := start_room if start_room else rooms[0]
	_move_player_to_start(start)
	_enter(start)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or player == null:
		return
	var here := room_at(player.global_position)
	if here == null or here == current:
		if entry_spot == null and _standing_on_tiles():
			entry_spot = player.global_position
			if not first_spots.has(current):
				first_spots[current] = entry_spot
		return
	var came_from := current
	_enter(here)
	if is_instance_valid(came_from) and _came_up_into(here, came_from):
		exit_lift.carry_up_to(here.get_world_rect().end.y)


func get_rooms() -> Array[Room]:
	var found: Array[Room] = []
	for child in get_children():
		if child is Room and not child.is_queued_for_deletion():
			found.append(child)
	return found


func room_at(point: Vector2) -> Room:
	if is_instance_valid(current) and current.get_world_rect().has_point(point):
		return current
	for room in get_rooms():
		if room.get_world_rect().has_point(point):
			return room
	return null


func snap_step() -> Vector2:
	match snap:
		Snap.SCREENS:
			return Room.SCREEN
		Snap.TILES:
			return Vector2(TILE, TILE)
	return Vector2.ZERO


func respawn_point(room: Node2D):
	if first_spots.has(room):
		return first_spots[room]
	if room.get_node_or_null("PlayerStart") == null:
		return entered_at.get(room)
	return null


func _enter(room: Room) -> void:
	current = room
	entry_spot = null
	if player and not entered_at.has(room):
		entered_at[room] = player.global_position
	exit_lift.room = room
	var area := room.get_world_rect().grow(1.0)
	for other in get_rooms():
		if other == room:
			_set_state(other, HERE)
		elif area.intersects(other.get_world_rect()):
			_set_state(other, NEARBY)
		else:
			_set_state(other, ASLEEP)
	room_entered.emit(room)


func _set_state(room: Room, state: int) -> void:
	room.visible = state != ASLEEP
	if state == ASLEEP:
		room.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		room.process_mode = Node.PROCESS_MODE_INHERIT
	for node in room.get_children():
		if node is Guard or node is Turret:
			if state == HERE:
				node.process_mode = Node.PROCESS_MODE_INHERIT
			else:
				node.process_mode = Node.PROCESS_MODE_DISABLED


func _standing_on_tiles() -> bool:
	var body := player as CharacterBody2D
	if body == null or DeathEffect.is_dying(body) or not body.is_on_floor():
		return false
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_normal().y < -0.7 and hit.get_collider() is TileMapLayer:
			return true
	return false


func _move_player_to_start(room: Room) -> void:
	var spawn := room.get_node_or_null("PlayerStart") as Node2D
	if player and spawn:
		player.global_position = spawn.global_position
		if player is CharacterBody2D:
			player.velocity = Vector2.ZERO


func _active_debug_start() -> Node2D:
	for node in find_children("*", "", true, false):
		if node.get_script() == DebugStartScript and node.active:
			return node
	return null


func _start_at_debug_start(marker: Node2D) -> void:
	var room := room_at(marker.global_position)
	if room == null:
		push_warning("Tower: DebugStart '%s' isn't inside any room, ignoring it." % marker.name)
		var start := start_room if start_room else get_rooms()[0]
		_move_player_to_start(start)
		_enter(start)
		return
	print("Tower: starting at DebugStart '%s'." % marker.name)
	if player:
		player.global_position = marker.global_position
		if player is CharacterBody2D:
			player.velocity = Vector2.ZERO
	_enter(room)
	entry_spot = marker.global_position
	first_spots[room] = entry_spot


func _came_up_into(room: Room, below: Room) -> bool:
	if below.get_world_rect().position.y < room.get_world_rect().end.y - 1.0:
		return false
	var body := player as CharacterBody2D
	return body == null or body.velocity.y <= 0.0


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	var layout: Array[Rect2] = []
	for room in get_rooms():
		layout.append(_local_rect(room))
	if layout != _layout:
		_layout = layout
		queue_redraw()


func _local_rect(room: Room) -> Rect2:
	return Rect2(room.position, Room.SCREEN * Vector2(room.size_in_screens))


func _draw() -> void:
	if not Engine.is_editor_hint() or _layout.is_empty():
		return
	if snap == Snap.SCREENS:
		var bounds := _layout[0]
		for rect in _layout:
			bounds = bounds.merge(rect)
		var first := (bounds.position / Room.SCREEN).floor() - Vector2.ONE
		var last := (bounds.end / Room.SCREEN).ceil() + Vector2.ONE
		var top := first.y * Room.SCREEN.y
		var bottom := last.y * Room.SCREEN.y
		var left := first.x * Room.SCREEN.x
		var right := last.x * Room.SCREEN.x
		var grid := Color(1, 1, 1, 0.12)
		for x in range(int(first.x), int(last.x) + 1):
			draw_line(Vector2(x * Room.SCREEN.x, top), Vector2(x * Room.SCREEN.x, bottom), grid, 1.0)
		for y in range(int(first.y), int(last.y) + 1):
			draw_line(Vector2(left, y * Room.SCREEN.y), Vector2(right, y * Room.SCREEN.y), grid, 1.0)
	for i in _layout.size():
		for j in range(i + 1, _layout.size()):
			var overlap := _layout[i].intersection(_layout[j])
			if overlap.has_area():
				draw_rect(overlap, Color(1, 0.1, 0.1, 0.35))
				draw_rect(overlap, Color(1, 0.1, 0.1), false, 2.0)
