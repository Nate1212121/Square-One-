extends RefCounted
# Finds the room scenes in a list of folders, for the level generator.


# Every room scene in these folders (templates are skipped: they're for copying).
static func load_rooms(folders: PackedStringArray) -> Array[PackedScene]:
	var found: Array[PackedScene] = []
	for folder in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			file = file.trim_suffix(".remap")   # exported games rename scene files
			if not file.ends_with(".tscn") or file.contains("template"):
				continue
			var scene := load(folder.path_join(file)) as PackedScene
			if scene and is_room(scene) and not found.has(scene):
				found.append(scene)
	return found


# A room is a scene whose root has room.gd (puzzle buttons, doors etc. aren't).
static func is_room(scene: PackedScene) -> bool:
	var state := scene.get_state()
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == "script":
			var script = state.get_node_property_value(0, i)
			return script is Script and script.resource_path.ends_with("room.gd")
	return false


# Does the scene have guards or turrets in it?
static func has_enemies(scene: PackedScene) -> bool:
	var state := scene.get_state()
	for i in state.get_node_count():
		var instance := state.get_node_instance(i)
		if instance and (instance.resource_path.ends_with("guard.tscn") or instance.resource_path.ends_with("turret.tscn")):
			return true
	return false
