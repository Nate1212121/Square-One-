@tool
class_name Room
extends Node2D

signal reset

const SCREEN := Vector2(400, 224)
const GAME_SCENE := "res://scenes/game.tscn"
const TEST_META := &"test_room"

@export var size_in_screens := Vector2i(1, 1):
	set(value):
		size_in_screens = value.max(Vector2i.ONE)
		queue_redraw()

@export var respawn_breakables := false

@export_tool_button("Fill Background With Wall", "Paint") var fill_background_button := fill_background_with_wall


func _ready() -> void:
	if Engine.is_editor_hint():
		set_notify_local_transform(true)
	else:
		if get_tree().current_scene == self:
			_play_in_game()
			return
		add_to_group("rooms")
		if respawn_breakables:
			_remember_breakables()
			reset.connect(_respawn_breakables)


func _play_in_game() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	hide()
	get_tree().root.set_meta(TEST_META, scene_file_path)
	print("Room: testing %s in the game." % scene_file_path.get_file())
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


var _breakables := {}


func _remember_breakables() -> void:
	for layer in find_children("*", "TileMapLayer", true, false):
		if layer.tile_set == null or layer.tile_set.get_custom_data_layer_by_name("breakable") < 0:
			continue
		var cells := {}
		for cell in layer.get_used_cells():
			var data: TileData = layer.get_cell_tile_data(cell)
			if data and data.get_custom_data("breakable"):
				cells[cell] = [layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell), layer.get_cell_alternative_tile(cell)]
		if not cells.is_empty():
			_breakables[layer] = cells


func _respawn_breakables() -> void:
	for layer: TileMapLayer in _breakables:
		var cells: Dictionary = _breakables[layer]
		for cell: Vector2i in cells:
			if layer.get_cell_source_id(cell) == -1:
				var tile: Array = cells[cell]
				layer.set_cell(cell, tile[0], tile[1], tile[2])


func _notification(what: int) -> void:
	if what != NOTIFICATION_LOCAL_TRANSFORM_CHANGED or not Engine.is_editor_hint():
		return
	var tower := get_parent()
	if tower == null or not tower.has_method("snap_step"):
		return
	var step: Vector2 = tower.snap_step()
	if step == Vector2.ZERO:
		return
	var on_grid := position.snapped(step)
	if on_grid != position:
		position = on_grid


func get_world_rect() -> Rect2:
	return Rect2(global_position, SCREEN * Vector2(size_in_screens))


func fill_background_with_wall() -> void:
	var background := get_node_or_null("Background") as BackgroundAutotileLayer
	if background == null:
		push_warning("%s: needs a Background TileMapLayer with scripts/tiles/background_autotile.gd on it." % name)
		return
	var source := background.source_id()
	if source == -1:
		push_warning("%s: the Background layer's tile set has no \"Background\" atlas." % name)
		return
	var tile := Vector2(background.tile_set.tile_size)
	var first := background.local_to_map(background.to_local(global_position))
	var count := Vector2i((SCREEN * Vector2(size_in_screens) / tile).round())
	var under_props := _covered_by_big_tiles(background)
	var painted := {}
	for y in count.y:
		for x in count.x:
			var cell := first + Vector2i(x, y)
			if background.get_cell_source_id(cell) == -1 and not under_props.has(cell):
				painted[cell] = background.wall_tile_for(cell)
	if not under_props.is_empty():
		push_warning("%s: left the cells under the props on the Background layer empty." % name)
	if painted.is_empty():
		print("%s: the Background layer is already full." % name)
		return
	var undo_redo = null
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		undo_redo = Engine.get_singleton(&"EditorInterface").get_editor_undo_redo()
	if undo_redo:
		undo_redo.create_action("Fill Background With Wall", UndoRedo.MERGE_DISABLE, background)
		undo_redo.add_do_method(self, &"_set_background_cells", background, source, painted)
		undo_redo.add_undo_method(self, &"_erase_background_cells", background, painted.keys())
		undo_redo.commit_action()
	else:
		_set_background_cells(background, source, painted)


func _set_background_cells(layer: TileMapLayer, source: int, cells: Dictionary) -> void:
	for cell: Vector2i in cells:
		layer.set_cell(cell, source, cells[cell])


func _erase_background_cells(layer: TileMapLayer, cells: Array) -> void:
	for cell: Vector2i in cells:
		layer.erase_cell(cell)


func _covered_by_big_tiles(layer: TileMapLayer) -> Dictionary:
	var covered := {}
	var tile := Vector2(layer.tile_set.tile_size)
	for cell in layer.get_used_cells():
		var atlas := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
		if atlas == null:
			continue
		var size := Vector2(atlas.get_tile_size_in_atlas(layer.get_cell_atlas_coords(cell)))
		if size == Vector2.ONE:
			continue
		var center := (Vector2(cell) + Vector2(0.5, 0.5)) * tile - Vector2(layer.get_cell_tile_data(cell).texture_origin)
		var drawn := Rect2(center - size * tile / 2.0, size * tile)
		var from := Vector2i((drawn.position / tile).floor())
		var to := Vector2i((drawn.end / tile).ceil())
		for y in range(from.y, to.y):
			for x in range(from.x, to.x):
				covered[Vector2i(x, y)] = true
	return covered


func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var size := SCREEN * Vector2(size_in_screens)
	var color := Color(1.0, 0.55, 0.1)
	for i in range(1, size_in_screens.x):
		draw_dashed_line(Vector2(SCREEN.x * i, 0), Vector2(SCREEN.x * i, size.y), Color(color, 0.5), 1.0, 6.0)
	for i in range(1, size_in_screens.y):
		draw_dashed_line(Vector2(0, SCREEN.y * i), Vector2(size.x, SCREEN.y * i), Color(color, 0.5), 1.0, 6.0)
	draw_rect(Rect2(Vector2.ZERO, size), color, false, 2.0)
