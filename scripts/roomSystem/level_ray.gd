extends RefCounted

const LEVEL_LAYER := 1
const MAX_PLATFORMS := 8
const SEARCH_CELLS := 4
const EDGE_SLOP := 0.1


static func cast(world: World2D, from: Vector2, to: Vector2, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, LEVEL_LAYER, exclude)
	var space := world.direct_space_state
	var dir := (to - from).normalized()
	for i in MAX_PLATFORMS:
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not is_platform(hit):
			return hit
		query.from = hit.position + dir * 0.5
		if solid_at(world, query.from, LEVEL_LAYER, exclude):
			return hit
		if query.from.distance_squared_to(to) < 0.01:
			break
	return {}


static func is_platform(hit: Dictionary, mask: int = LEVEL_LAYER) -> bool:
	var layer := hit.collider as TileMapLayer
	return layer != null and tile_kind(layer, hit.position, mask) == Kind.PLATFORM


static func solid_at(world: World2D, point: Vector2, mask: int, exclude: Array[RID] = []) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = mask
	query.exclude = exclude
	for found in world.direct_space_state.intersect_point(query):
		var layer := found.collider as TileMapLayer
		if layer == null or tile_kind(layer, point, mask) == Kind.SOLID:
			return true
	return false


enum Kind { NONE, PLATFORM, SOLID }

static func tile_kind(layer: TileMapLayer, global_point: Vector2, mask: int) -> Kind:
	var tile_set := layer.tile_set
	if tile_set == null:
		return Kind.NONE
	var point := layer.to_local(global_point)
	var center := layer.local_to_map(point)
	var kind := Kind.NONE
	for dy in range(-SEARCH_CELLS, SEARCH_CELLS + 1):
		for dx in range(-SEARCH_CELLS, SEARCH_CELLS + 1):
			var cell := center + Vector2i(dx, dy)
			var data := layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var tile_point := _untransform(point - layer.map_to_local(cell), layer.get_cell_alternative_tile(cell))
			for physics_layer in tile_set.get_physics_layers_count():
				if tile_set.get_physics_layer_collision_layer(physics_layer) & mask == 0:
					continue
				for polygon in data.get_collision_polygons_count(physics_layer):
					if not _touches(tile_point, data.get_collision_polygon_points(physics_layer, polygon)):
						continue
					if not data.is_collision_polygon_one_way(physics_layer, polygon):
						return Kind.SOLID
					kind = Kind.PLATFORM
	return kind


static func _untransform(p: Vector2, alternative: int) -> Vector2:
	if alternative & TileSetAtlasSource.TRANSFORM_FLIP_H:
		p.x = -p.x
	if alternative & TileSetAtlasSource.TRANSFORM_FLIP_V:
		p.y = -p.y
	if alternative & TileSetAtlasSource.TRANSFORM_TRANSPOSE:
		p = Vector2(p.y, p.x)
	return p


static func _touches(p: Vector2, polygon: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(p, polygon):
		return true
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= EDGE_SLOP:
			return true
	return false
