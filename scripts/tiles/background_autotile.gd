@tool
class_name BackgroundAutotileLayer
extends TileMapLayer

const WALLS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
const CROWN := Vector2i(0, 1)
const TL := Vector2i(4, 0)
const TR := Vector2i(8, 0)
const BL := Vector2i(4, 4)
const BR := Vector2i(8, 4)
const TOP: Array[Vector2i] = [Vector2i(7, 0), Vector2i(5, 0)]
const BOTTOM: Array[Vector2i] = [Vector2i(5, 4), Vector2i(7, 4)]
const LEFT: Array[Vector2i] = [Vector2i(4, 3), Vector2i(4, 1)]
const RIGHT: Array[Vector2i] = [Vector2i(8, 1), Vector2i(8, 3)]
const TOP_T := Vector2i(6, 0)
const BOTTOM_T := Vector2i(6, 4)
const LEFT_T := Vector2i(4, 2)
const RIGHT_T := Vector2i(8, 2)
const MULLION: Array[Vector2i] = [Vector2i(6, 1), Vector2i(6, 3)]
const TRANSOM: Array[Vector2i] = [Vector2i(5, 2), Vector2i(7, 2)]
const CROSS := Vector2i(6, 2)
const GLASS: Array[Vector2i] = [Vector2i(2, 3), Vector2i(5, 1), Vector2i(7, 1), Vector2i(5, 3), Vector2i(7, 3)]
const BLINDS_LEFT := 9
const BLINDS_TOP := 0
const BLINDS_SLATS := 1
const BLINDS_SHUT := 3

const BACK_WALL_Z := -10

const N := Vector2i(0, -1)
const S := Vector2i(0, 1)
const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)

enum { OTHER, WALL, WINDOW, BLINDS }
const V := 1
const H := 2

@export_tool_button("Retile everything", "Reload") var retile_button := retile_all

var _kinds := {}
var _bar_tiles := {}
var _source := -1
var _pending := {}
var _flush_queued := false
var _fg_data := PackedByteArray()
var _solid := {}
var _watching := false
var _look_in := 0.0


func _init() -> void:
	for c in WALLS + [CROWN]:
		_kinds[c] = WALL
	for x in range(4, 9):
		for y in 5:
			_kinds[Vector2i(x, y)] = WINDOW
	for c in GLASS:
		_kinds[c] = WINDOW
	for x in range(BLINDS_LEFT, BLINDS_LEFT + 3):
		for y in range(BLINDS_TOP, BLINDS_SHUT + 1):
			_kinds[Vector2i(x, y)] = BLINDS
	for c in MULLION + [TOP_T, BOTTOM_T]:
		_bar_tiles[c] = V
	for c in TRANSOM + [LEFT_T, RIGHT_T]:
		_bar_tiles[c] = H
	_bar_tiles[CROSS] = V | H


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		z_index = mini(z_index, BACK_WALL_Z)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.25
		_check_foreground()


func _update_cells(coords: Array[Vector2i], forced_cleanup: bool) -> void:
	if forced_cleanup or not Engine.is_editor_hint():
		return
	for c in coords:
		_pending[c] = true
	if not _flush_queued:
		_flush_queued = true
		_flush.call_deferred()


func _flush() -> void:
	_flush_queued = false
	var changed := _pending
	_pending = {}
	if changed.size() > 400:
		retile_all()
		return
	var targets := {}
	for c: Vector2i in changed:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				targets[c + Vector2i(dx, dy)] = true
	_retile(targets.keys())


func retile_all() -> void:
	_retile(get_used_cells())


func _retile(cells: Array) -> void:
	_source = source_id()
	if _source == -1:
		return
	for p: Vector2i in cells:
		if get_cell_source_id(p) != _source or not _kinds.has(get_cell_atlas_coords(p)):
			continue
		var tile := _pick(p)
		if tile != get_cell_atlas_coords(p):
			set_cell(p, _source, tile)


func source_id() -> int:
	if tile_set == null:
		return -1
	for i in tile_set.get_source_count():
		var id := tile_set.get_source_id(i)
		if tile_set.get_source(id).resource_name == "Background":
			return id
	return -1


func wall_tile_for(p: Vector2i) -> Vector2i:
	if not _is_solid(p) and _is_solid(p + N):
		return CROWN
	var roll := posmod(hash(Vector3i(p.x, p.y, 7)), 10)
	return WALLS[0] if roll < 7 else WALLS[roll - 6]


func _foreground() -> TileMapLayer:
	var room := get_parent()
	return room.get_node_or_null(^"Foreground") as TileMapLayer if room else null


func _is_solid(p: Vector2i) -> bool:
	var fg := _foreground()
	if fg == null or fg.tile_set == null or fg.tile_set.get_physics_layers_count() == 0:
		return false
	var data := fg.get_cell_tile_data(p)
	return data != null and data.get_collision_polygons_count(0) > 0 and not data.is_collision_polygon_one_way(0, 0)


func _check_foreground() -> void:
	var fg := _foreground()
	if fg == null:
		return
	var data := fg.tile_map_data
	if _watching and data == _fg_data:
		return
	_fg_data = data
	var now := _solid_cells(fg)
	if _watching:
		var targets := {}
		for c: Vector2i in now.keys() + _solid.keys():
			if now.has(c) != _solid.has(c):
				for d in [Vector2i.ZERO, S]:
					targets[c + d] = true
		if not targets.is_empty():
			_retile(targets.keys())
	_solid = now
	_watching = true


func _solid_cells(fg: TileMapLayer) -> Dictionary:
	var out := {}
	for c in fg.get_used_cells():
		if _is_solid(c):
			out[c] = true
	return out


func _pick(p: Vector2i) -> Vector2i:
	match _kinds[get_cell_atlas_coords(p)]:
		WALL:
			return wall_tile_for(p)
		WINDOW:
			return _window_tile(p)
		BLINDS:
			return _blinds_tile(p)
	return get_cell_atlas_coords(p)


func _window_tile(p: Vector2i) -> Vector2i:
	var n := _is_window(p + N)
	var s := _is_window(p + S)
	var e := _is_window(p + E)
	var w := _is_window(p + W)
	if not n:
		if not w:
			return TL
		if not e:
			return TR
		return TOP_T if _bars(p + S) & V else _keep(TOP, p)
	if not s:
		if not w:
			return BL
		if not e:
			return BR
		return BOTTOM_T if _bars(p + N) & V else _keep(BOTTOM, p)
	if not w:
		return LEFT_T if _bars(p + E) & H else _keep(LEFT, p)
	if not e:
		return RIGHT_T if _bars(p + W) & H else _keep(RIGHT, p)
	var bars := _bars(p)
	if bars == V | H:
		return CROSS
	if bars == V:
		return _keep(MULLION, p)
	if bars == H:
		return _keep(TRANSOM, p)
	return _keep(GLASS, p)


func _blinds_tile(p: Vector2i) -> Vector2i:
	if not _is_window(p + S):
		return _window_tile(p)
	var x := BLINDS_LEFT + 1
	if not _is_window(p + W):
		x = BLINDS_LEFT
	elif not _is_window(p + E):
		x = BLINDS_LEFT + 2
	if not _is_window(p + N):
		return Vector2i(x, BLINDS_TOP)
	var row := get_cell_atlas_coords(p).y
	return Vector2i(x, BLINDS_SLATS if row == BLINDS_TOP else row)


func _kind(p: Vector2i) -> int:
	if get_cell_source_id(p) != _source:
		return OTHER
	return _kinds.get(get_cell_atlas_coords(p), OTHER)


func _is_window(p: Vector2i) -> bool:
	var k := _kind(p)
	return k == WINDOW or k == BLINDS


func _is_bar(p: Vector2i) -> bool:
	return _kind(p) == WINDOW and _bar_tiles.has(get_cell_atlas_coords(p)) \
			and _is_window(p + N) and _is_window(p + S) and _is_window(p + E) and _is_window(p + W)


func _bars(p: Vector2i) -> int:
	if not _is_bar(p):
		return 0
	var v := _is_bar(p + N) or _is_bar(p + S)
	var h := _is_bar(p + E) or _is_bar(p + W)
	if not v and not h:
		return _bar_tiles[get_cell_atlas_coords(p)]
	return (V if v else 0) | (H if h else 0)


func _keep(looks: Array[Vector2i], p: Vector2i) -> Vector2i:
	var now := get_cell_atlas_coords(p)
	return now if now in looks else looks[0]
