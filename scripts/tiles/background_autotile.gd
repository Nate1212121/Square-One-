@tool
class_name BackgroundAutotileLayer
extends TileMapLayer
## Auto-tiles the office background tiles (the "Background" atlas of every
## office_*_tileset.tres, laid out the same in every theme; see
## art/generators/office_backgrounds.py). Put it on a room's Background layer.
##
## Wall: paint with any of the four wall tiles (top-left of the atlas) or the
## crown, and every cell is re-picked: a crown molding right under a ceiling of
## the room's Foreground layer, plain wall everywhere else (mostly the first
## tile, now and then one of the other three). Move the foreground around later
## and the crowns follow it.
##
## Windows: paint a rectangle, at least 2x2, with the clear glass tile (or any
## window piece) and its outside ring becomes the frame. For bars, paint a
## line of the | mullion or - transom tile inside the window: bars join each
## other (+ where they cross) and the frame (T joints). Paint glass over a bar
## to take it out.
##
## Blinds: paint the blinds tiles over the top rows of a window. Their ends
## become the frame and the window's top row gets the head rail. Each row keeps
## the kind you painted: open slats, the bottom bar (with the pull cord), or
## shut slats. The window's bottom row is always the sill.
##
## Everything else (ceiling shadow, chair rail, baseboard, vent, outlet,
## switch, sconce, pillar, props) is left as painted, and windows treat it as wall.
##
## It only re-tiles in the editor; the game shows the tiles as saved.

# --- Atlas coordinates (8x8 tiles) -------------------------------------------
# Wall
const WALLS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
const CROWN := Vector2i(0, 1)
# Window pieces. Where the atlas has two of a piece (the 5x5 window repeats
# some), either one counts and stays put; new cells get the first.
const TL := Vector2i(4, 0)
const TR := Vector2i(8, 0)
const BL := Vector2i(4, 4)
const BR := Vector2i(8, 4)
const TOP: Array[Vector2i] = [Vector2i(7, 0), Vector2i(5, 0)]
const BOTTOM: Array[Vector2i] = [Vector2i(5, 4), Vector2i(7, 4)]
const LEFT: Array[Vector2i] = [Vector2i(4, 3), Vector2i(4, 1)]
const RIGHT: Array[Vector2i] = [Vector2i(8, 1), Vector2i(8, 3)]
const TOP_T := Vector2i(6, 0)      # a mullion meets the top of the frame
const BOTTOM_T := Vector2i(6, 4)
const LEFT_T := Vector2i(4, 2)     # a transom meets a side of the frame
const RIGHT_T := Vector2i(8, 2)
const MULLION: Array[Vector2i] = [Vector2i(6, 1), Vector2i(6, 3)]   # | bar
const TRANSOM: Array[Vector2i] = [Vector2i(5, 2), Vector2i(7, 2)]   # - bar
const CROSS := Vector2i(6, 2)
# The glass tile, then the 5x5 window's panes (the same glass)
const GLASS: Array[Vector2i] = [Vector2i(2, 3), Vector2i(5, 1), Vector2i(7, 1), Vector2i(5, 3), Vector2i(7, 3)]
# Blinds: columns 9, 10, 11 are the left end, middle and right end; rows are
const BLINDS_LEFT := 9
const BLINDS_TOP := 0     # head rail, with the frame above it
const BLINDS_SLATS := 1
const BLINDS_BAR := 2     # bottom bar and pull cord
const BLINDS_SHUT := 3
# Not auto-tiled (listed so you can find them)
const SHADOW := Vector2i(1, 1)
const RAIL := Vector2i(2, 1)
const BASEBOARD := Vector2i(3, 1)
const VENT := Vector2i(0, 2)
const OUTLET := Vector2i(1, 2)
const SWITCH := Vector2i(2, 2)
const SCONCE := Vector2i(3, 2)
const PILLAR := Vector2i(0, 3)     # 2 wide: capital, shaft (repeat), base

# In the game this layer sits on the back wall's z (our rooms' BackWall is at -10 too), under
# the wires (z -3, scripts/puzzle/conduit.gd), the props and the doors. The friend's rooms save
# it at z -2, which drew the wall over every wire in them. Game only: in the editor the saved
# value stays as it is, so the scenes don't change when saved.
const BACK_WALL_Z := -10

const N := Vector2i(0, -1)
const S := Vector2i(0, 1)
const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)

enum { OTHER, WALL, WINDOW, BLINDS }
const V := 1   # a bar running up and down
const H := 2   # a bar running across

@export_tool_button("Retile everything", "Reload") var retile_button := retile_all

var _kinds := {}          # atlas coords -> WALL / WINDOW / BLINDS
var _bar_tiles := {}      # atlas coords -> the bars painted in it (V, H)
var _source := -1         # the "Background" atlas's id in the tile set
var _pending := {}
var _flush_queued := false
# Editor: the Foreground, last we looked (Godot doesn't say when its cells change)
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


# Editor: a few times a second, see if the Foreground changed.
func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.25
		_check_foreground()


## Called by Godot whenever cells change (painting, erasing, undo, loading).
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
	if changed.size() > 400:   # loading, or a new tile set: just do all of it
		retile_all()
		return
	# A window piece depends on cells up to 2 away (the bar next to it, and
	# whether that bar joins up), so re-pick that far around each change.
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


## The id of the tile set's "Background" atlas, or -1 if it has none.
func source_id() -> int:
	if tile_set == null:
		return -1
	for i in tile_set.get_source_count():
		var id := tile_set.get_source_id(i)
		if tile_set.get_source(id).resource_name == "Background":
			return id
	return -1


# --- Wall --------------------------------------------------------------------

## The wall tile for a cell: crown under a ceiling, or one of the plain ones
## (the same one every time for the same cell).
func wall_tile_for(p: Vector2i) -> Vector2i:
	# behind a block nobody sees it, so keep it plain
	if not _is_solid(p) and _is_solid(p + N):
		return CROWN
	var roll := posmod(hash(Vector3i(p.x, p.y, 7)), 10)
	return WALLS[0] if roll < 7 else WALLS[roll - 6]


func _foreground() -> TileMapLayer:
	var room := get_parent()
	return room.get_node_or_null(^"Foreground") as TileMapLayer if room else null


## A Foreground block you can stand on from every side (not a thin platform).
func _is_solid(p: Vector2i) -> bool:
	var fg := _foreground()
	if fg == null or fg.tile_set == null or fg.tile_set.get_physics_layers_count() == 0:
		return false
	var data := fg.get_cell_tile_data(p)
	return data != null and data.get_collision_polygons_count(0) > 0 and not data.is_collision_polygon_one_way(0, 0)


# Editor: when blocks are added to or taken off the Foreground, the crowns
# under them get re-picked.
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
			if now.has(c) != _solid.has(c):   # a block added or taken away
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


# --- Windows -----------------------------------------------------------------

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
	if not _is_window(p + S):   # the window's bottom row is the sill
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


## A bar inside a window (not on its frame): the cell was painted with a tile
## that has one, and there's window on all four sides.
func _is_bar(p: Vector2i) -> bool:
	return _kind(p) == WINDOW and _bar_tiles.has(get_cell_atlas_coords(p)) \
			and _is_window(p + N) and _is_window(p + S) and _is_window(p + E) and _is_window(p + W)


## Which way the bar in cell p runs once it joins the bars next to it
## (V, H, both, or 0 if there's no bar). A lone bar keeps the way it was painted.
func _bars(p: Vector2i) -> int:
	if not _is_bar(p):
		return 0
	var v := _is_bar(p + N) or _is_bar(p + S)
	var h := _is_bar(p + E) or _is_bar(p + W)
	if not v and not h:
		return _bar_tiles[get_cell_atlas_coords(p)]
	return (V if v else 0) | (H if h else 0)


## The cell's current tile if it's one of `looks`, otherwise the first.
func _keep(looks: Array[Vector2i], p: Vector2i) -> Vector2i:
	var now := get_cell_atlas_coords(p)
	return now if now in looks else looks[0]
