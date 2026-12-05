@tool
class_name Tower
extends Node2D
## The whole level, built by hand: drag room scenes in as children and arrange
## them however you like (up, down, sideways, big 2x2 rooms...).
##
## In the editor:
##   - Rooms snap to a grid of screens when you move them (see Snap).
##   - The grid is drawn faintly, and rooms that overlap are filled in red.
##   - A room's size comes from its own Size In Screens.
##
## While playing:
##   - Only the room you're in and the rooms touching it are awake. Rooms
##     further away are hidden and paused. Nothing is ever deleted, so you can
##     always go back.
##   - Guards and turrets only move in the room you're in, so they can't wander
##     through a door or shoot at you from the next room.
##   - Dying puts you back where you first came into the room: the first spot
##     you stood on its tiles the first time you were in it (its PlayerStart if
##     you never landed there). That's always a place the room can be done from
##     after it resets. (2026-12-04: it used to be the first spot after coming in
##     this time, so dropping back into a room through the hatch out of it put
##     Dad back in its exit shaft, sealed by the reset, every time.)
##
## Getting between rooms: walk through a gap in a wall, drop through a gap in a
## floor, or climb up through an open hatch in a ceiling (a PistonDoor on the
## room's top edge, or an "Exit" marker): the lift carries you up onto the
## floor of the room above. Jumping up into a room through any gap in its floor
## gets the same boost, so you have time to steer onto the floor beside it.

signal room_entered(room: Room)   # the player just walked/climbed/fell into this room

const ExitLift := preload("res://scripts/roomSystem/exit_lift.gd")
# By path, not by class name, so this script still loads in the editor before
# Godot has registered the DebugStart class.
const DebugStartScript := preload("res://scripts/roomSystem/debug_start.gd")
const TILE := 8.0

enum Snap { SCREENS, TILES, OFF }

## SCREENS: rooms sit on a grid of whole screens (400 x 224), so they always
## line up and a 2x2 room fills exactly four spots. TILES: any 8px tile
## position. OFF: anywhere.
@export var snap := Snap.SCREENS:
	set(value):
		snap = value
		queue_redraw()
## Where the player starts (empty = the first room in the list).
@export var start_room: Room

enum { ASLEEP, NEARBY, HERE }

var current: Room                     # the room the player is in
var entry_spot = null                 # Vector2: where the player first stood after coming into `current` (null = not landed yet)
var first_spots := {}                 # Room -> Vector2: where the player first stood in each room, the first time in
var entered_at := {}                  # Room -> Vector2: where the player first came into it (for rooms without a PlayerStart)
var player: Node2D
var exit_lift: ExitLift
var tutorial_rooms: Array[Room] = []  # rooms from a /tutorial/ folder: calm, no music (StoryDirector)
var _layout: Array[Rect2] = []        # editor: the room rects we last drew


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	set_process(false)
	# The lift is our first child so it runs right after us each frame, before the rooms.
	exit_lift = ExitLift.new()
	exit_lift.name = "ExitLift"
	exit_lift.tower = self
	add_child(exit_lift)
	move_child(exit_lift, 0)

	var rooms := get_rooms()
	if rooms.is_empty():
		push_error("Tower: no rooms. Drag some room scenes in as children of the Tower.")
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
		# A boost, so a jump that only just pokes up into the room doesn't drop straight
		# back down (through a hatch, or any gap in the floor)
		exit_lift.carry_up_to(here.get_world_rect().end.y)


## Every room in the tower.
func get_rooms() -> Array[Room]:
	var found: Array[Room] = []
	for child in get_children():
		if child is Room and not child.is_queued_for_deletion():
			found.append(child)
	return found


## The room with this point in it, or null. While the player is still inside
## the current room it wins, so overlapping edges don't flicker.
func room_at(point: Vector2) -> Room:
	if is_instance_valid(current) and current.get_world_rect().has_point(point):
		return current
	for room in get_rooms():
		if room.get_world_rect().has_point(point):
			return room
	return null


## How far apart rooms snap (zero = no snapping).
func snap_step() -> Vector2:
	match snap:
		Snap.SCREENS:
			return Room.SCREEN
		Snap.TILES:
			return Vector2(TILE, TILE)
	return Vector2.ZERO


# --- Waking and sleeping rooms ---------------------------------------------

## Where to put the player back after dying in `room` (or pressing R): the first spot
## they stood on the first time they came into it, or null (then the room's PlayerStart
## is used).
func respawn_point(room: Node2D):
	if first_spots.has(room):
		return first_spots[room]
	if room.get_node_or_null("PlayerStart") == null:
		# (most of the friend's rooms have no PlayerStart: back to where he came in, not a
		# restart of the whole game, 2026-12-04)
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


# Standing on the room's own tiles: a safe place to come back to. Doors, slime
# blocks, guards' heads etc. don't count, since they can move or be gone.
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


# The first DebugStart under the Tower that's switched on, or null.
func _active_debug_start() -> Node2D:
	for node in find_children("*", "", true, false):
		if node.get_script() == DebugStartScript and node.active:
			return node
	return null


# Testing: start at a DebugStart instead of the start room. Dying before
# landing anywhere puts you back on it too.
func _start_at_debug_start(marker: Node2D) -> void:
	var room := room_at(marker.global_position)
	if room == null:
		push_warning("Tower: DebugStart '%s' isn't inside any room, ignoring it." % marker.name)
		var start := start_room if start_room else get_rooms()[0]
		_move_player_to_start(start)
		_enter(start)
		return
	print("Tower: starting at DebugStart '%s' (untick Active on it to start normally)." % marker.name)
	if player:
		player.global_position = marker.global_position
		if player is CharacterBody2D:
			player.velocity = Vector2.ZERO
	_enter(room)
	entry_spot = marker.global_position
	first_spots[room] = entry_spot   # (dying or R comes back to the marker)


# Did the player just come up into `room` through its floor, from `below`?
func _came_up_into(room: Room, below: Room) -> bool:
	if below.get_world_rect().position.y < room.get_world_rect().end.y - 1.0:
		return false   # `below` isn't under this room: they came in from the side or from above
	var body := player as CharacterBody2D
	return body == null or body.velocity.y <= 0.0


# --- Editor drawing ----------------------------------------------------------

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
	# The screen grid, one screen past the rooms on every side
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
	# Overlapping rooms
	for i in _layout.size():
		for j in range(i + 1, _layout.size()):
			var overlap := _layout[i].intersection(_layout[j])
			if overlap.has_area():
				draw_rect(overlap, Color(1, 0.1, 0.1, 0.35))
				draw_rect(overlap, Color(1, 0.1, 0.1), false, 2.0)
