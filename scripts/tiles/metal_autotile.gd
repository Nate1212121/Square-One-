@tool
class_name MetalAutotileLayer
extends SpikeLayer

const TILESET := preload("res://assets/tile sets/office_lobby_tileset.tres")
const SOURCE_ID := 0

const TL := Vector2i(0, 0)
const TR := Vector2i(4, 0)
const BL := Vector2i(0, 4)
const BR := Vector2i(4, 4)
const TOP: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
const BOTTOM: Array[Vector2i] = [Vector2i(1, 4), Vector2i(2, 4), Vector2i(3, 4)]
const LEFT: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3)]
const RIGHT: Array[Vector2i] = [Vector2i(4, 1), Vector2i(4, 2), Vector2i(4, 3)]
const IN_TL := Vector2i(1, 1)
const IN_T := Vector2i(2, 1)
const IN_TR := Vector2i(3, 1)
const IN_L := Vector2i(1, 2)
const CENTER := Vector2i(2, 2)
const IN_R := Vector2i(3, 2)
const IN_BL := Vector2i(1, 3)
const IN_B := Vector2i(2, 3)
const IN_BR := Vector2i(3, 3)
const NOTCH_BR := Vector2i(6, 0)
const NOTCH_BL := Vector2i(7, 0)
const NOTCH_TR := Vector2i(6, 1)
const NOTCH_TL := Vector2i(7, 1)
const PILLAR_TOP := Vector2i(5, 0)
const PILLAR_MID: Array[Vector2i] = [Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3)]
const PILLAR_BOTTOM := Vector2i(5, 4)
const SINGLE := PILLAR_TOP
const PLATFORM_LEFT := Vector2i(4, 5)
const PLATFORM_MID := Vector2i(5, 5)
const PLATFORM_RIGHT := Vector2i(6, 5)

const TRANSPOSE := TileSetAtlasSource.TRANSFORM_TRANSPOSE

const N := Vector2i(0, -1)
const S := Vector2i(0, 1)
const E := Vector2i(1, 0)
const W := Vector2i(-1, 0)

@export_tool_button("Retile everything", "Reload") var retile_button := retile_all

var _block_tiles := {}
var _pending := {}
var _flush_queued := false


func _init() -> void:
	if tile_set == null:
		tile_set = TILESET
	for c in [TL, TR, BL, BR, IN_TL, IN_T, IN_TR, IN_L, CENTER, IN_R, IN_BL, IN_B, IN_BR,
			NOTCH_BR, NOTCH_BL, NOTCH_TR, NOTCH_TL, PILLAR_TOP, PILLAR_BOTTOM]:
		_block_tiles[c] = true
	for list in [TOP, BOTTOM, LEFT, RIGHT, PILLAR_MID]:
		for c in list:
			_block_tiles[c] = true


func _enter_tree() -> void:
	if tile_set == null:
		tile_set = TILESET


func _update_cells(coords: Array[Vector2i], forced_cleanup: bool) -> void:
	if forced_cleanup:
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
	var targets := {}
	for c: Vector2i in changed:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				targets[c + Vector2i(dx, dy)] = true
	_retile(targets.keys())


func retile_all() -> void:
	_retile(get_used_cells())


func _retile(cells: Array) -> void:
	for p: Vector2i in cells:
		var pick: Array
		if _is_solid(p):
			pick = _pick_tile(p)
		elif _is_platform(p):
			pick = [_platform_tile(p), 0]
		else:
			continue
		var coords: Vector2i = pick[0]
		var alt: int = pick[1]
		if get_cell_atlas_coords(p) != coords or get_cell_alternative_tile(p) != alt:
			set_cell(p, SOURCE_ID, coords, alt)


func _is_solid(p: Vector2i) -> bool:
	return get_cell_source_id(p) == SOURCE_ID and _block_tiles.has(get_cell_atlas_coords(p))


func _is_platform(p: Vector2i) -> bool:
	if get_cell_source_id(p) != SOURCE_ID:
		return false
	var c := get_cell_atlas_coords(p)
	return c == PLATFORM_LEFT or c == PLATFORM_MID or c == PLATFORM_RIGHT


func _platform_tile(p: Vector2i) -> Vector2i:
	var left := _is_platform(p + W) or _is_solid(p + W)
	var right := _is_platform(p + E) or _is_solid(p + E)
	if right and not left:
		return PLATFORM_LEFT
	if left and not right:
		return PLATFORM_RIGHT
	return PLATFORM_MID


func _is_edge(p: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dy != 0) and not _is_solid(p + Vector2i(dx, dy)):
				return true
	return false


func _pick_tile(p: Vector2i) -> Array:
	if _is_edge(p):
		return _outer_tile(p)
	return [CENTER, 0]


func _outer_tile(p: Vector2i) -> Array:
	var n := _is_solid(p + N)
	var s := _is_solid(p + S)
	var e := _is_solid(p + E)
	var w := _is_solid(p + W)

	if n and s and e and w:
		if not _is_solid(p + S + E): return [NOTCH_BR, 0]
		if not _is_solid(p + S + W): return [NOTCH_BL, 0]
		if not _is_solid(p + N + E): return [NOTCH_TR, 0]
		return [NOTCH_TL, 0]
	if s and e and w: return [_vary_edge(TOP, p), 0]
	if n and e and w: return [_vary_edge(BOTTOM, p), 0]
	if n and s and e: return [_vary_edge(LEFT, p), 0]
	if n and s and w: return [_vary_edge(RIGHT, p), 0]
	if s and e: return [TL, 0]
	if s and w: return [TR, 0]
	if n and e: return [BL, 0]
	if n and w: return [BR, 0]
	if n and s: return [_vary(PILLAR_MID, p), 0]
	if e and w: return [_vary(PILLAR_MID, p), TRANSPOSE]
	if s: return [PILLAR_TOP, 0]
	if n: return [PILLAR_BOTTOM, 0]
	if e: return [PILLAR_TOP, TRANSPOSE]
	if w: return [PILLAR_BOTTOM, TRANSPOSE]
	return [SINGLE, 0]


func _vary_edge(options: Array[Vector2i], p: Vector2i) -> Vector2i:
	var r := posmod(_roll(p, 1), 100)
	if r < 86:
		return options[1]
	if r < 93:
		return options[0]
	return options[2]


func _vary(options: Array[Vector2i], p: Vector2i) -> Vector2i:
	return options[posmod(_roll(p, 2), options.size())]


func _roll(p: Vector2i, salt: int) -> int:
	return hash(Vector3i(p.x, p.y, salt))
