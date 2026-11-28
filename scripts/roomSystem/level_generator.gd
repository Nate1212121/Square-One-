class_name LevelGenerator
extends Node2D
# Builds the tower in a fixed order: the floors list below, bottom to top, then the final
# room on the roof. Nothing is random: every game climbs the same tower.
#
# A floor is one room or several rooms side by side:
#  - You come up into a floor through its first room's floor hatch (EntranceHatch, or an
#    "Entrance" marker), which sits right above the exit of the floor below.
#  - Rooms on the same floor join through side doors: a room's "ExitDoor" (a PistonDoor with
#    Vertical on, or a Marker2D) leads to the next room's "EntranceDoor" on its other side.
#    The next room is placed flush against that side, with the two doorway floors level.
#  - You leave a floor through its last room's ceiling hatch (ExitHatch, or an "Exit" marker).

const ExitLift := preload("res://scripts/roomSystem/exit_lift.gd")
const TILE := 16.0

signal room_entered(index: int, room: Node2D)   # every new room, side rooms included
signal floor_entered(floor: int)                # once per floor, when you come up into it

# The tower, bottom to top. Each line is one floor: its rooms in the order you walk through them.
# One room = an ordinary floor. Several rooms = a floor joined by side doors, e.g.
#	["res://scenes/combat/combat_1.tscn", "res://scenes/puzzle/puzzle_room_a.tscn"],
@export var floors: Array[PackedStringArray] = [
	["res://scenes/tutorial/tutorial_1.tscn"],
	["res://scenes/tutorial/tutorial_2.tscn"],
	["res://scenes/tutorial/tutorial_3.tscn"],
	["res://scenes/tutorial/tutorial_4.tscn"],
	["res://scenes/tutorial/tutorial_5.tscn"],
	["res://scenes/combat/combat_1.tscn"],
	["res://scenes/puzzle/puzzle_room_a.tscn"],
	["res://scenes/combat/combat_2.tscn"],
	["res://scenes/puzzle/puzzle_room_b.tscn"],
	["res://scenes/combat/combat_3.tscn"],
	["res://scenes/puzzle/puzzle_room_c.tscn"],
	["res://scenes/puzzle/puzzle_room_e.tscn"],
	["res://scenes/puzzle/puzzle_room_d.tscn"],
]
@export var final_room: PackedScene = preload("res://scenes/ending/tower_top.tscn")   # on the roof, after the last floor

# Every room of the tower in walking order, roof last. Each one is
# {floor, room (its place on the floor), scene, join ("start", "up" or "side": how you get in)}.
var slots: Array[Dictionary] = []
var tutorial_rooms: Array[PackedScene] = []  # the rooms at the bottom that come from scenes/tutorial (calm, no countdown)
var rooms := {}                     # slot index -> room node (only the few that exist right now)
var current := -1                   # slot index of the furthest room the player has reached
var player: Node2D
var exit_lift: ExitLift


func _ready() -> void:
	# The lift must be our first child so it runs right after us each frame, before the rooms.
	exit_lift = ExitLift.new()
	exit_lift.name = "ExitLift"
	add_child(exit_lift)

	_build_slots()
	if slots.is_empty():
		push_error("LevelGenerator: the floors list is empty.")
		return

	player = get_tree().root.find_child("Player", true, false) as Node2D
	exit_lift.player = player
	var start := _spawn(0)
	start.global_position = Vector2.ZERO
	_spawn_next(0)
	current = 0
	_show_lift_the_exit(0)
	_move_player_to_start(start)
	floor_entered.emit(0)


func _physics_process(_delta: float) -> void:
	if player == null or current < 0:
		return
	var index := _room_index_at(player.global_position)
	if index > current:
		_enter(index)


# How many floors there are below the roof.
func floor_count() -> int:
	return floors.size()


# Which floor slot `index` is on (the roof is floor_count()).
func floor_of(index: int) -> int:
	return slots[index].floor


func is_tutorial(index: int) -> bool:
	return index < tutorial_rooms.size()


func is_top(index: int) -> bool:
	return index >= 0 and index < slots.size() and slots[index].floor >= floors.size()


func _move_player_to_start(room: Node2D) -> void:
	var spawn := room.get_node_or_null("PlayerStart") as Node2D
	if player and spawn:
		player.global_position = spawn.global_position
		if player is CharacterBody2D:
			player.velocity = Vector2.ZERO


# The player just reached room `index` (climbed up into it, or walked in through a side door).
func _enter(index: int) -> void:
	var new_floor: bool = slots[index].floor != slots[current].floor
	current = index
	if rooms.has(index):
		_set_awake(rooms[index], true)
	if slots[index].join == "up":
		exit_lift.carry_into(rooms.get(index))   # in case they got up here without the lift
	_spawn_next(index)
	_delete_rooms_below(index)
	_show_lift_the_exit(index)
	room_entered.emit(index, rooms[index])
	if new_floor:
		floor_entered.emit(slots[index].floor)


# Rooms on lower floors go, except the one right under where the player came up.
# Every room on the current floor stays, so the player can walk back through them.
func _delete_rooms_below(index: int) -> void:
	var here: int = slots[index].floor
	for i in rooms.keys():
		if i <= index - 2 and slots[i].floor < here:
			rooms[i].queue_free()
			rooms.erase(i)


# Tell the lift where the exit up is, if this room has the way up to the next floor.
func _show_lift_the_exit(index: int) -> void:
	if rooms.has(index + 1) and slots[index + 1].join == "up":
		exit_lift.watch_exit(_exit_point(rooms[index]), rooms[index + 1])
	else:
		exit_lift.watch_exit(Vector2.ZERO, null)   # a side door, or the roof: no lift


func _room_index_at(point: Vector2) -> int:
	for i in rooms:
		var room: Node2D = rooms[i]
		if is_instance_valid(room) and room.get_world_rect().has_point(point):
			return i
	return -1


# --- Making and placing rooms ---

# Make room index+1 next to room `index` (beside it, or on top of it), if it isn't there yet.
func _spawn_next(index: int) -> void:
	if rooms.has(index + 1) or not rooms.has(index) or index + 1 >= slots.size():
		return
	var prev: Node2D = rooms[index]
	var room := _spawn(index + 1)
	_set_awake(room, false)   # its guards and turrets wait until the player gets there
	if slots[index + 1].join == "side":
		_place_beside(prev, room)
	else:
		_place_above(prev, room)


func _spawn(index: int) -> Node2D:
	var room := (slots[index].scene as PackedScene).instantiate() as Node2D
	room.name = "Room%d" % index
	add_child(room)
	rooms[index] = room
	return room


# Its bottom edge sits on the top edge of the room below, with the hatches lined up.
func _place_above(below: Node2D, room: Node2D) -> void:
	var exit_point := _exit_point(below)
	var entrance_offset := _entrance_point(room) - room.global_position
	var height: float = room.get_world_rect().size.y
	room.global_position = Vector2(exit_point.x - entrance_offset.x, below.get_world_rect().position.y - height)


# Flush against the side of `prev` that has its ExitDoor, with the two doorway floors level.
func _place_beside(prev: Node2D, room: Node2D) -> void:
	var prev_rect: Rect2 = prev.get_world_rect()
	var size: Vector2 = room.get_world_rect().size
	var exit_door = _door_floor(prev, "ExitDoor")
	var entrance_door = _door_floor(room, "EntranceDoor")
	var right := true
	if exit_door == null:
		push_warning("LevelGenerator: %s has no ExitDoor; putting the next room on its right." % prev.scene_file_path)
	else:
		right = exit_door.x >= prev_rect.get_center().x
	if entrance_door == null:
		push_warning("LevelGenerator: %s has no EntranceDoor; lining up the bottoms of the rooms." % room.scene_file_path)
	else:
		var entrance_on_left: bool = entrance_door.x - room.global_position.x < size.x / 2.0
		if entrance_on_left != right:
			push_warning("LevelGenerator: %s's EntranceDoor is on the wrong side (it needs to face %s's ExitDoor)." % [room.scene_file_path, prev.scene_file_path])
	var x := prev_rect.end.x if right else prev_rect.position.x - size.x
	var y := prev_rect.end.y - size.y
	if exit_door != null and entrance_door != null:
		y = exit_door.y - (entrance_door.y - room.global_position.y)
	room.global_position = Vector2(x, y)


# Where a side door's doorway floor is, in world space (null if the room has no such door).
# A PistonDoor sits at the top-left of its gap; a marker sits on the doorway floor.
func _door_floor(room: Node2D, door_name: String):
	var door := room.get_node_or_null(door_name) as Node2D
	if door == null:
		return null
	if door.get("size_tiles") != null:
		return door.global_position + Vector2(TILE / 2.0, door.get("size_tiles") * TILE)
	return door.global_position


# Middle of the room's floor opening, in world space.
func _entrance_point(room: Node2D) -> Vector2:
	return Vector2(_opening_x(room, "EntranceHatch", "Entrance"), room.get_world_rect().end.y)


# Middle of the room's ceiling opening, in world space.
func _exit_point(room: Node2D) -> Vector2:
	return Vector2(_opening_x(room, "ExitHatch", "Exit"), room.get_world_rect().position.y)


# An opening is a piston door hatch (positioned at the gap's left edge) or a marker at its middle.
func _opening_x(room: Node2D, hatch_name: String, marker_name: String) -> float:
	var hatch := room.get_node_or_null(hatch_name) as Node2D
	if hatch:
		var width := 3 * TILE
		if hatch.get("size_tiles") != null:
			width = hatch.get("size_tiles") * TILE
		return hatch.global_position.x + width / 2.0
	var marker := room.get_node_or_null(marker_name) as Node2D
	if marker:
		return marker.global_position.x
	push_warning("LevelGenerator: %s has no %s/%s; using the middle of the room." % [room.scene_file_path, hatch_name, marker_name])
	return room.get_world_rect().get_center().x


# Guards and turrets in rooms the player hasn't reached yet are frozen,
# so they don't wander to a door or shoot through it.
func _set_awake(room: Node2D, awake: bool) -> void:
	for node in room.get_children():
		if node is Guard or node is Turret:
			if awake:
				node.process_mode = Node.PROCESS_MODE_INHERIT
			else:
				node.process_mode = Node.PROCESS_MODE_DISABLED


# --- The floors list ---

func _build_slots() -> void:
	slots.clear()
	for f in floors.size():
		var on_floor := 0
		for path in floors[f]:
			var scene := load(path) as PackedScene
			if scene == null:
				push_warning("LevelGenerator: can't load room %s; skipping it." % path)
				continue
			var join := "side" if on_floor > 0 else ("up" if not slots.is_empty() else "start")
			slots.append({floor = f, room = on_floor, scene = scene, join = join})
			on_floor += 1
	if final_room:
		slots.append({floor = floors.size(), room = 0, scene = final_room, join = "up" if not slots.is_empty() else "start"})
	# The calm rooms at the bottom: every room in a row from scenes/tutorial.
	tutorial_rooms.clear()
	for slot in slots:
		if not (slot.scene as PackedScene).resource_path.contains("/tutorial/"):
			break
		tutorial_rooms.append(slot.scene)
