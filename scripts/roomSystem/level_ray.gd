extends RefCounted
# Raycasts against the level that see straight through one-way platforms, the
# way you can see (and shoot) through them. Use with:
#   const LevelRay := preload("res://scripts/roomSystem/level_ray.gd")
#   var hit := LevelRay.cast(get_world_2d(), from, to, [get_rid()])

const MAX_PLATFORMS := 8   # at most this many platforms passed in one ray


# The first solid thing between `from` and `to` on the level's collision layer
# (layer 1), as from intersect_ray(); empty if nothing's in the way.
static func cast(world: World2D, from: Vector2, to: Vector2, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1, exclude)
	var space := world.direct_space_state
	var dir := (to - from).normalized()
	for i in MAX_PLATFORMS:
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not is_platform(hit, dir):
			return hit
		# Carry on from just inside the platform. Rays ignore shapes they start
		# inside of, so this one is skipped.
		query.from = hit.position + dir * 0.5
		if query.from.distance_squared_to(to) < 0.01:
			break
	return {}


# Did this ray (going along `dir`) hit a one-way platform tile?
static func is_platform(hit: Dictionary, dir: Vector2) -> bool:
	var layer := hit.collider as TileMapLayer
	if layer == null or layer.tile_set == null:
		return false
	# Nudge into the tile, since the hit point is right on its edge.
	var cell := layer.local_to_map(layer.to_local(hit.position + dir * 0.5))
	var data := layer.get_cell_tile_data(cell)
	if data == null:
		return false
	for physics_layer in layer.tile_set.get_physics_layers_count():
		for polygon in data.get_collision_polygons_count(physics_layer):
			if data.is_collision_polygon_one_way(physics_layer, polygon):
				return true
	return false
