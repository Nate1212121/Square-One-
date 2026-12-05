@tool
class_name Room
extends Node2D
# Put this on the root of every room scene. The room starts at this node (its top-left
# corner) and is size_in_screens screens big; the editor draws its outline in orange.
#
# Testing a room: open its scene and press F6 (Run Current Scene). The game starts with Dad
# in the Tower's copy of the room, the story set up as if he got there (StoryDirector
# _start_in_test_room). A room scene that isn't in the Tower yet gets added beside it.
# Put an active DebugStart in the room to start at a spot of your own.

signal reset   # the player died in this room: guards, turrets and levers go back to how they started

const SCREEN := Vector2(400, 224)   # 50 x 28 tiles (8 px)
const GAME_SCENE := "res://scenes/game.tscn"
const TEST_META := &"test_room"     # (on the root Window: the room scene F6 was pressed on)

@export var size_in_screens := Vector2i(1, 1):
	set(value):
		size_in_screens = value.max(Vector2i.ONE)
		queue_redraw()

## Dying in this room puts back every "breakable" tile Dad smashed here (otherwise
## smashed tiles stay gone for good).
@export var respawn_breakables := false

## Editor: paints office wall into every empty cell of this room's Background
## layer (anything already painted there, like windows, stays), auto-tiled the
## same way as painting it by hand (see BackgroundAutotileLayer): a crown
## molding right under each ceiling, plain wall everywhere else. The city
## (CityBackdrop) only shows through what's left see-through, so paint windows
## over the wall afterwards. Ctrl+Z undoes it.
@export_tool_button("Fill Background With Wall", "Paint") var fill_background_button := fill_background_with_wall


func _ready() -> void:
	if Engine.is_editor_hint():
		set_notify_local_transform(true)   # so we can snap when moved inside a Tower
	else:
		if get_tree().current_scene == self:
			_play_in_game()   # (F6 on this room's scene)
			return
		add_to_group("rooms")
		if respawn_breakables:
			_remember_breakables()
			reset.connect(_respawn_breakables)


# Run Current Scene (F6) on a room scene: play it in the game instead (a room alone has no
# Dad, camera or story). The StoryDirector reads the meta and starts Dad in this room.
func _play_in_game() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	hide()
	get_tree().root.set_meta(TEST_META, scene_file_path)
	print("Room: testing %s in the game (F6 on a room scene)." % scene_file_path.get_file())
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


# --- Respawning breakable tiles ----------------------------------------------

var _breakables := {}   # TileMapLayer -> {cell: [source id, atlas coords, alternative]}


# Notes down every "breakable" tile on this room's tile layers as the room starts.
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


# Dad died here: every smashed one comes back, just as it was.
func _respawn_breakables() -> void:
	for layer: TileMapLayer in _breakables:
		var cells: Dictionary = _breakables[layer]
		for cell: Vector2i in cells:
			if layer.get_cell_source_id(cell) == -1:
				var tile: Array = cells[cell]
				layer.set_cell(cell, tile[0], tile[1], tile[2])


# Editor: moving a room inside a Tower snaps it to the Tower's grid.
func _notification(what: int) -> void:
	if what != NOTIFICATION_LOCAL_TRANSFORM_CHANGED or not Engine.is_editor_hint():
		return
	var tower := get_parent()
	if tower == null or not tower.has_method("snap_step"):   # not inside a Tower
		return
	var step: Vector2 = tower.snap_step()
	if step == Vector2.ZERO:
		return
	var on_grid := position.snapped(step)
	if on_grid != position:
		position = on_grid


# The room's area in world coordinates.
func get_world_rect() -> Rect2:
	return Rect2(global_position, SCREEN * Vector2(size_in_screens))


# --- Editor: Fill Background With Wall --------------------------------------

func fill_background_with_wall() -> void:
	var background := get_node_or_null("Background") as BackgroundAutotileLayer
	if background == null:
		push_warning("%s: needs a Background TileMapLayer with scripts/tiles/background_autotile.gd on it." % name)
		return
	var source := background.source_id()
	if source == -1:
		push_warning("%s: the Background layer's tile set has no \"Background\" atlas (use an office_*_tileset)." % name)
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
		push_warning("%s: left the cells under the props on the Background layer empty. Move those props to the Props layer to put wall behind them." % name)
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


# Cells that a bigger-than-one-cell tile (a prop) on `layer` is drawn over.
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


# Editor only: the outline, with dashed lines where each screen ends.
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
