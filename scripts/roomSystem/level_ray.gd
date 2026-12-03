extends RefCounted
# Raycasts against the level that see straight through one-way platforms, the
# way you can see (and shoot) through them. Use with:
#   const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")
#   var hit := LevelRay.cast(get_world_2d(), from, to, [get_rid()])

const LEVEL_LAYER := 1     # the World physics layer
const MAX_PLATFORMS := 8   # at most this many platforms passed in one ray
# How many cells away from a hit point the tile it hit can be. A big prop's
# tabletop reaches up to 28 px from the middle of its own cell (4 cells of 8 px).
const SEARCH_CELLS := 4
const EDGE_SLOP := 0.1     # a hit point this close to a polygon's edge is on it


# The first solid thing between `from` and `to` on the level's collision layer
# (layer 1), as from intersect_ray(); empty if nothing's in the way.
static func cast(world: World2D, from: Vector2, to: Vector2, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, LEVEL_LAYER, exclude)
	var space := world.direct_space_state
	var dir := (to - from).normalized()
	for i in MAX_PLATFORMS:
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not is_platform(hit):
			return hit
		# Carry on from just inside the platform. Rays ignore shapes they start
		# inside of, so this one is skipped.
		query.from = hit.position + dir * 0.5
		if solid_at(world, query.from, LEVEL_LAYER, exclude):
			return hit   # clipped the end of a platform where it runs into a wall
		if query.from.distance_squared_to(to) < 0.01:
			break
	return {}


# Did this ray hit a one-way platform tile (and nothing solid right there)?
# `mask` is the collision mask the ray was cast with.
#
# The hit point is checked against the real collision polygons of the tiles around
# it, not just the tile in the cell it's in: a ray that clips the very end of a
# platform hits on the cell edge, and a big prop's tabletop (a desk, a shelf) is
# stored in one cell but reaches over the cells next to it.
static func is_platform(hit: Dictionary, mask: int = LEVEL_LAYER) -> bool:
	var layer := hit.collider as TileMapLayer
	return layer != null and tile_kind(layer, hit.position, mask) == Kind.PLATFORM


# Is this point inside something solid (not a one-way platform) on `mask`? A ray
# carrying on past a platform from here would skip it, since rays ignore shapes
# they start inside of.
static func solid_at(world: World2D, point: Vector2, mask: int, exclude: Array[RID] = []) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = mask
	query.exclude = exclude
	for found in world.direct_space_state.intersect_point(query):
		var layer := found.collider as TileMapLayer
		if layer == null or tile_kind(layer, point, mask) == Kind.SOLID:
			return true   # a tile wall, or a door, a printer...
	return false


enum Kind { NONE, PLATFORM, SOLID }

# What the tiles of `layer` have at this point (inside or on the edge of their
# collision polygons, on physics layers in `mask`). Solid wins over platform.
# The player's ground pound uses this too, to check what's under his feet.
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
					continue   # a layer this ray doesn't hit
				for polygon in data.get_collision_polygons_count(physics_layer):
					if not _touches(tile_point, data.get_collision_polygon_points(physics_layer, polygon)):
						continue
					if not data.is_collision_polygon_one_way(physics_layer, polygon):
						return Kind.SOLID
					kind = Kind.PLATFORM
	return kind


# A point in a placed tile's frame, mapped back into the tile's own (unflipped)
# frame, where its collision polygons are defined. Tiles can be placed flipped or
# transposed (the flags are in the alternative id); the tile's polygons get
# transposed first, then flipped, so this undoes the flips first.
static func _untransform(p: Vector2, alternative: int) -> Vector2:
	if alternative & TileSetAtlasSource.TRANSFORM_FLIP_H:
		p.x = -p.x
	if alternative & TileSetAtlasSource.TRANSFORM_FLIP_V:
		p.y = -p.y
	if alternative & TileSetAtlasSource.TRANSFORM_TRANSPOSE:
		p = Vector2(p.y, p.x)
	return p


# Is the point inside this polygon or on its edge?
static func _touches(p: Vector2, polygon: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(p, polygon):
		return true
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= EDGE_SLOP:
			return true
	return false
