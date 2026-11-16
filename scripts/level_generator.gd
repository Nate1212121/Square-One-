extends Node2D
## Random level generator: an endless climb of rooms.
##
## First come the tutorial rooms (scenes/tutorial), in file-name order. After that,
## rooms alternate: combat room, puzzle room, combat room, puzzle room... Each is
## picked at random from its folder (scenes/combat, scenes/puzzle), never the same
## room twice in a row. If a folder has no playable rooms yet, the other is used.
##
## Rooms are stacked upward, each placed so its entrance (in its floor) sits right
## above the previous room's exit (in its ceiling). When the player enters room N,
## room N+1 is generated above it and room N-2 (two rooms below) is deleted. The
## entrance hatch of room N has shut behind the player by then, so they can't fall
## back into a deleted room.
##
## Setup: add a Node2D to game.tscn (named LevelGenerator), attach this script.
## The player must be a node named "Player". Remove any rooms placed by hand from
## game.tscn: the generator makes them all.
##
## A room scene works with the generator when:
##   - its root has scripts/room.gd (the room's size comes from there),
##   - it has a PlayerStart marker,
##   - its floor opening is a node named "EntranceHatch" (a piston door, position =
##     top-left of the gap, size_tiles wide) or a Marker2D named "Entrance" at the
##     middle of the opening, on the room's bottom edge,
##   - its ceiling opening is a node named "ExitHatch" or a Marker2D named "Exit"
##     at the middle of the opening, on the room's top edge (y = 0).

signal room_entered(index: int, room: Node2D)

@export var tutorial_folders := PackedStringArray(["res://scenes/tutorial"])   # played first, once each, in file-name order
@export var combat_folders := PackedStringArray(["res://scenes/combat"])   # every room scene in these is a combat room
@export var puzzle_folders := PackedStringArray(["res://scenes/puzzle"])   # every room scene in these is a puzzle room
@export var start_with_combat := true              # the first room is a combat room (then puzzle, combat, ...)
@export var first_room: PackedScene                # the room you start in when there are no tutorials (empty = a random one)
@export var level_seed := 0                        # same seed = same sequence of rooms; 0 = different every time
@export var final_room: PackedScene = preload("res://scenes/ending/tower_top.tscn")   # the top of the tower: comes after tower_height rooms, nothing above it
@export var tower_height := 10                     # rooms before the top (counting the tutorials); 0 = endless climb

const TILE := 16.0
const GameSettings := preload("res://scripts/ui/game_settings.gd")

var tutorial_rooms: Array[PackedScene] = []
var combat_pool: Array[PackedScene] = []
var puzzle_pool: Array[PackedScene] = []
var pool: Array[PackedScene] = []   # both together
var rooms := {}            # index -> room node (only the few that exist right now)
var current := -1          # index of the room the player is in
var last_scene: PackedScene      # last room made
var last_of_kind := {}           # true (combat) / false (puzzle) -> last room of that kind (not picked again next time)
var rng := RandomNumberGenerator.new()
var player: Node2D
var _lift_room: Node2D     # carrying the player up into this room (see _carry_up)
var _lift_time := 0.0


func _ready() -> void:
	GameSettings.load_settings()
	if GameSettings.floors_chosen:
		tower_height = GameSettings.floors   # picked on the title screen (Settings)
	if level_seed != 0:
		rng.seed = level_seed
	else:
		rng.randomize()
	_build_pool()
	if pool.is_empty() and tutorial_rooms.is_empty() and first_room == null:
		push_error("LevelGenerator: no room scenes found (check Combat Folders / Puzzle Folders).")
		return
	player = get_tree().root.find_child("Player", true, false) as Node2D
	var start := _spawn(0, _scene_for(0))
	start.global_position = Vector2.ZERO
	_spawn_next(0)
	current = 0
	# Put the player at the start (at runtime only; the player scene isn't changed)
	var spawn := start.get_node_or_null("PlayerStart") as Node2D
	if player and spawn:
		player.global_position = spawn.global_position
		if player is CharacterBody2D:
			player.velocity = Vector2.ZERO


func _physics_process(delta: float) -> void:
	if player == null or current < 0:
		return
	var index := _room_index_at(player.global_position)
	if index > current:
		_enter(index)
	# Head up in the (open) exit of this room: you're taken up the rest of the way
	var here: Node2D = rooms.get(current)
	if _lift_room == null and here and rooms.has(current + 1):
		var exit_x := _opening(here, false).x
		if absf(player.global_position.x - exit_x) < 18.0 and player.global_position.y < here.get_world_rect().position.y + 22.0:
			_lift_room = rooms[current + 1]
			_lift_time = 0.8
	_carry_up(delta)


## Reaching a room's exit carries you up through the hatch onto the next room's floor,
## so you can't drop back into the room below.
func _carry_up(delta: float) -> void:
	if _lift_room == null or not is_instance_valid(_lift_room) or not player is CharacterBody2D:
		_lift_room = null
		return
	_lift_time -= delta
	var body := player as CharacterBody2D
	var target: float = _lift_room.get_world_rect().end.y - TILE - 22.0   # a little above the new room's floor
	if _lift_time <= 0.0 or body.global_position.y <= target + 1.0:
		_lift_room = null
		return
	var rise: float = body.global_position.y - target
	var speed := sqrt(2.0 * body.get_gravity().y * rise) + 20.0
	body.velocity.y = minf(body.velocity.y, -speed)


## The player just went up into room `index`.
func _enter(index: int) -> void:
	current = index
	if rooms.has(index):
		_set_awake(rooms[index], true)
	if _lift_room == null:
		_lift_room = rooms.get(index)   # came up some other way: still carry them onto the floor
		_lift_time = 0.8
	_spawn_next(index)
	for i in rooms.keys():
		if i <= index - 2:
			rooms[i].queue_free()
			rooms.erase(i)
	room_entered.emit(index, rooms[index])


func _room_index_at(point: Vector2) -> int:
	for i in rooms:
		var room: Node2D = rooms[i]
		if is_instance_valid(room) and room.get_world_rect().has_point(point):
			return i
	return -1


## Make room index+1 above room `index`, if it doesn't exist yet.
func _spawn_next(index: int) -> void:
	if rooms.has(index + 1) or not rooms.has(index):
		return
	if _is_top(index):
		return   # the top of the tower: nothing above it
	var below: Node2D = rooms[index]
	var room := _spawn(index + 1, _scene_for(index + 1))
	_set_awake(room, false)   # guards and turrets wait until the player climbs in
	var exit_point := _opening(below, false)          # middle of the exit, in world space
	var entrance_local := _opening(room, true) - room.global_position
	var height: float = room.get_world_rect().size.y
	# Our bottom edge sits on the room below's top edge; openings line up sideways
	room.global_position = Vector2(exit_point.x - entrance_local.x, below.get_world_rect().position.y - height)


func _spawn(index: int, scene: PackedScene) -> Node2D:
	var room := scene.instantiate() as Node2D
	room.name = "Room%d" % index
	add_child(room)
	rooms[index] = room
	last_scene = scene
	return room


## Middle of a room's floor opening (entrance) or ceiling opening (exit), in world space.
func _opening(room: Node2D, entrance: bool) -> Vector2:
	var rect: Rect2 = room.get_world_rect()
	var hatch := room.get_node_or_null("EntranceHatch" if entrance else "ExitHatch") as Node2D
	if hatch:
		var width: float = hatch.get("size_tiles") * TILE if hatch.get("size_tiles") != null else 3 * TILE
		return Vector2(hatch.global_position.x + width / 2.0, rect.end.y if entrance else rect.position.y)
	var marker := room.get_node_or_null("Entrance" if entrance else "Exit") as Node2D
	if marker:
		return Vector2(marker.global_position.x, rect.end.y if entrance else rect.position.y)
	push_warning("LevelGenerator: %s has no %s; using the middle of the room." % [room.scene_file_path, "EntranceHatch/Entrance" if entrance else "ExitHatch/Exit"])
	return Vector2(rect.get_center().x, rect.end.y if entrance else rect.position.y)


## Which room goes at spot `index`: the tutorials first, then random combat/puzzle.
func _scene_for(index: int) -> PackedScene:
	if _is_top(index):
		return final_room
	if index < tutorial_rooms.size():
		return tutorial_rooms[index]
	if index == 0 and first_room:
		return first_room
	return _pick(index)


## Guards and turrets in a room the player hasn't reached yet stand still (they'd wander
## to the hatch, or shoot down through it); they start when the player climbs in.
func _set_awake(room: Node2D, awake: bool) -> void:
	for node in room.get_children():
		var script: Script = node.get_script()
		if script and (script.resource_path.ends_with("guard.gd") or script.resource_path.ends_with("turret.gd")):
			node.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED


## Does this room scene have guards or turrets in it?
func _has_enemies(scene: PackedScene) -> bool:
	var state := scene.get_state()
	for i in state.get_node_count():
		var inst := state.get_node_instance(i)
		if inst and (inst.resource_path.ends_with("guard.tscn") or inst.resource_path.ends_with("turret.tscn")):
			return true
	return false


## Is room `index` the top of the tower (the final room)?
func _is_top(index: int) -> bool:
	return final_room != null and tower_height > 0 and index >= tower_height


## Is room `index` a tutorial room?
func is_tutorial(index: int) -> bool:
	return index < tutorial_rooms.size()


## Is room `index` a combat room? (Alternating after the tutorials, starting with
## combat unless told otherwise.)
func is_combat(index: int) -> bool:
	return ((index - tutorial_rooms.size()) % 2 == 0) == start_with_combat


## A random room of the right kind for this spot, never the same room as the last
## one of its kind (when there's a choice). Falls back to the other kind if its
## folder is empty.
func _pick(index: int) -> PackedScene:
	var combat := is_combat(index)
	var from := combat_pool if combat else puzzle_pool
	if from.is_empty():
		from = puzzle_pool if combat else combat_pool
	var avoid = last_of_kind.get(combat, last_scene)
	var choices := from.filter(func(s): return s != avoid and s != last_scene)
	if choices.is_empty():
		choices = from
	var picked: PackedScene = choices[rng.randi_range(0, choices.size() - 1)]
	last_of_kind[combat] = picked
	return picked


func _build_pool() -> void:
	tutorial_rooms = _scan(tutorial_folders)
	tutorial_rooms.sort_custom(func(a, b): return a.resource_path.naturalnocasecmp_to(b.resource_path) < 0)
	combat_pool = _scan(combat_folders)
	puzzle_pool = _scan(puzzle_folders)
	# A "puzzle" room with guards or turrets in it is really a combat room, so the
	# climb keeps alternating: combat, puzzle, combat...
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


func _scan(folders: PackedStringArray) -> Array[PackedScene]:
	var found: Array[PackedScene] = []
	for folder in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			file = file.trim_suffix(".remap")   # exported games rename scene files
			if not file.ends_with(".tscn") or file.contains("template"):
				continue   # templates are for copying, not for playing
			var scene := load(folder.path_join(file)) as PackedScene
			if scene and _is_room(scene) and not found.has(scene):
				found.append(scene)
	return found


## Rooms are scenes whose root has room.gd (puzzle buttons, doors etc. are skipped).
func _is_room(scene: PackedScene) -> bool:
	var state := scene.get_state()
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == "script":
			var script = state.get_node_property_value(0, i)
			return script is Script and script.resource_path.ends_with("room.gd")
	return false
