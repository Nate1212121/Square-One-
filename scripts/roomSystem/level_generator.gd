class_name LevelGenerator
extends Node2D
# Builds the tower one room at a time: tutorials first, then combat and puzzle rooms
# taking turns, stacked so each room's entrance sits right above the last room's exit.

const RoomScenes := preload("res://scripts/roomSystem/room_scenes.gd")
const ExitLift := preload("res://scripts/roomSystem/exit_lift.gd")
const TILE := 16.0

signal room_entered(index: int, room: Node2D)

@export var tutorial_folders := PackedStringArray(["res://scenes/obsoleteLevels/tutorial"])   # played first, in file-name order
@export var combat_folders := PackedStringArray(["res://scenes/obsoleteLevels/combat"])
@export var puzzle_folders := PackedStringArray(["res://scenes/obsoleteLevels/puzzle"])
@export var start_with_combat := true
@export var first_room: PackedScene                # start here when there are no tutorials (empty = random)
@export var level_seed := 0                        # 0 = different rooms every game
@export var final_room: PackedScene = preload("res://scenes/obsoleteLevels/ending/tower_top.tscn")
@export var tower_height := 10                     # rooms below the top, tutorials included; 0 = endless

var tutorial_rooms: Array[PackedScene] = []
var combat_pool: Array[PackedScene] = []
var puzzle_pool: Array[PackedScene] = []
var pool: Array[PackedScene] = []   # combat_pool + puzzle_pool
var rooms := {}                     # index -> room node (only the few that exist right now)
var current := -1                   # index of the room the player is in
var last_scene: PackedScene         # the last room made
var last_of_kind := {}              # true (combat) / false (puzzle) -> last room picked of that kind
var rng := RandomNumberGenerator.new()
var player: Node2D
var exit_lift: ExitLift


func _ready() -> void:
	# The lift must be our first child so it runs right after us each frame, before the rooms.
	exit_lift = ExitLift.new()
	exit_lift.name = "ExitLift"
	add_child(exit_lift)

	GameSettings.load_settings()
	if GameSettings.floors_chosen:
		tower_height = GameSettings.floors   # picked on the title screen
	if level_seed != 0:
		rng.seed = level_seed
	else:
		rng.randomize()
	_build_pool()
	if pool.is_empty() and tutorial_rooms.is_empty() and first_room == null:
		push_error("LevelGenerator: no room scenes found (check Combat Folders / Puzzle Folders).")
		return

	player = get_tree().root.find_child("Player", true, false) as Node2D
	exit_lift.player = player
	var start := _spawn(0, _scene_for(0))
	start.global_position = Vector2.ZERO
	_spawn_next(0)
	current = 0
	_show_lift_the_exit(0)
	_move_player_to_start(start)


func _physics_process(_delta: float) -> void:
	if player == null or current < 0:
		return
	var index := _room_index_at(player.global_position)
	if index > current:
		_enter(index)


func _move_player_to_start(room: Node2D) -> void:
	var spawn := room.get_node_or_null("PlayerStart") as Node2D
	if player and spawn:
		player.global_position = spawn.global_position
		if player is CharacterBody2D:
			player.velocity = Vector2.ZERO


# The player just climbed up into room `index`.
func _enter(index: int) -> void:
	current = index
	if rooms.has(index):
		_set_awake(rooms[index], true)
	exit_lift.carry_into(rooms.get(index))   # in case they got up here without the lift
	_spawn_next(index)
	_delete_rooms_below(index)
	_show_lift_the_exit(index)
	room_entered.emit(index, rooms[index])


func _delete_rooms_below(index: int) -> void:
	for i in rooms.keys():
		if i <= index - 2:
			rooms[i].queue_free()
			rooms.erase(i)


# Tell the lift where this room's exit is and which room is above it.
func _show_lift_the_exit(index: int) -> void:
	if rooms.has(index + 1):
		exit_lift.watch_exit(_exit_point(rooms[index]), rooms[index + 1])
	else:
		exit_lift.watch_exit(Vector2.ZERO, null)   # the top: nothing to climb into


func _room_index_at(point: Vector2) -> int:
	for i in rooms:
		var room: Node2D = rooms[i]
		if is_instance_valid(room) and room.get_world_rect().has_point(point):
			return i
	return -1


# --- Making and placing rooms ---

# Make room index+1 on top of room `index`, if it isn't there yet.
func _spawn_next(index: int) -> void:
	if rooms.has(index + 1) or not rooms.has(index):
		return
	if _is_top(index):
		return
	var below: Node2D = rooms[index]
	var room := _spawn(index + 1, _scene_for(index + 1))
	_set_awake(room, false)   # its guards and turrets wait until the player climbs in
	# Its bottom edge sits on the top edge of the room below, with the openings lined up.
	var exit_point := _exit_point(below)
	var entrance_offset := _entrance_point(room) - room.global_position
	var height: float = room.get_world_rect().size.y
	room.global_position = Vector2(exit_point.x - entrance_offset.x, below.get_world_rect().position.y - height)


func _spawn(index: int, scene: PackedScene) -> Node2D:
	var room := scene.instantiate() as Node2D
	room.name = "Room%d" % index
	add_child(room)
	rooms[index] = room
	last_scene = scene
	return room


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
# so they don't wander to the hatch or shoot down through it.
func _set_awake(room: Node2D, awake: bool) -> void:
	for node in room.get_children():
		if node is Guard or node is Turret:
			if awake:
				node.process_mode = Node.PROCESS_MODE_INHERIT
			else:
				node.process_mode = Node.PROCESS_MODE_DISABLED


# --- Choosing rooms ---

# Which room scene goes at spot `index`.
func _scene_for(index: int) -> PackedScene:
	if _is_top(index):
		return final_room
	if index < tutorial_rooms.size():
		return tutorial_rooms[index]
	if index == 0 and first_room:
		return first_room
	return _pick(index)


func _is_top(index: int) -> bool:
	return final_room != null and tower_height > 0 and index >= tower_height


func is_tutorial(index: int) -> bool:
	return index < tutorial_rooms.size()


# After the tutorials, rooms take turns: combat, puzzle, combat... (or puzzle first).
func is_combat(index: int) -> bool:
	return ((index - tutorial_rooms.size()) % 2 == 0) == start_with_combat


# A random room of the right kind, not the same as the last one (when there's a choice).
func _pick(index: int) -> PackedScene:
	var combat := is_combat(index)
	var from := _rooms_of_kind(combat)
	var avoid = last_of_kind.get(combat, last_scene)
	var choices: Array[PackedScene] = []
	for scene in from:
		if scene != avoid and scene != last_scene:
			choices.append(scene)
	if choices.is_empty():
		choices = from
	var picked: PackedScene = choices[rng.randi_range(0, choices.size() - 1)]
	last_of_kind[combat] = picked
	return picked


# The combat or puzzle rooms; if there are none of that kind, the other kind.
func _rooms_of_kind(combat: bool) -> Array[PackedScene]:
	var wanted := puzzle_pool
	var other := combat_pool
	if combat:
		wanted = combat_pool
		other = puzzle_pool
	if wanted.is_empty():
		return other
	return wanted


func _build_pool() -> void:
	tutorial_rooms = RoomScenes.load_rooms(tutorial_folders)
	tutorial_rooms.sort_custom(_file_name_before)
	combat_pool = RoomScenes.load_rooms(combat_folders)
	puzzle_pool = RoomScenes.load_rooms(puzzle_folders)
	# A "puzzle" room with guards or turrets in it counts as combat, so the turns still alternate.
	for scene in puzzle_pool.duplicate():
		if _has_enemies(scene):
			puzzle_pool.erase(scene)
			if not combat_pool.has(scene):
				combat_pool.append(scene)
	if combat_pool.is_empty():
		push_warning("LevelGenerator: no combat rooms yet (Combat Folders): using puzzle rooms in their place.")
	if puzzle_pool.is_empty():
		push_warning("LevelGenerator: no puzzle rooms yet (Puzzle Folders): using combat rooms in their place.")
	pool = combat_pool + puzzle_pool


func _file_name_before(a: PackedScene, b: PackedScene) -> bool:
	return a.resource_path.naturalnocasecmp_to(b.resource_path) < 0


func _has_enemies(scene: PackedScene) -> bool:
	return RoomScenes.has_enemies(scene)
