class_name SpikeLayer
extends TileMapLayer
# Goes on a room's "Hazards" layer: tiles with the "hazard" custom data kill the player.
# The deadly area is the tile's hazard shape (the tileset's physics layer 1).

const PLAYER_HALF := Vector2(6, 6)   # the player is 12 x 12

var player: CharacterBody2D
var _hazard_layer := -1


func _ready() -> void:
	if tile_set:
		_hazard_layer = tile_set.get_custom_data_layer_by_name("hazard")


func _physics_process(_delta: float) -> void:
	if _hazard_layer < 0:
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return
	if DeathEffect.is_dying(player):
		return
	if _touching_hazard():
		DeathEffect.kill(player)


func _touching_hazard() -> bool:
	# A pixel of forgiveness on every side
	var body := Rect2(player.global_position - PLAYER_HALF, PLAYER_HALF * 2.0).grow(-1.0)
	var first := local_to_map(to_local(body.position))
	var last := local_to_map(to_local(body.end))
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var cell := Vector2i(x, y)
			var data := get_cell_tile_data(cell)
			if data and data.get_custom_data_by_layer_id(_hazard_layer) and _hurt_box(cell, data).intersects(body):
				return true
	return false


# The deadly part of a hazard tile, in world space (its hazard shape, or the bottom half).
func _hurt_box(cell: Vector2i, data: TileData) -> Rect2:
	var center := to_global(map_to_local(cell))
	if tile_set.get_physics_layers_count() > 1 and data.get_collision_polygons_count(1) > 0:
		var points := data.get_collision_polygon_points(1, 0)
		var box := Rect2(points[0], Vector2.ZERO)
		for point in points:
			box = box.expand(point)
		return Rect2(center + box.position, box.size)
	var ts := Vector2(tile_set.tile_size)     # no hazard shape: the bottom half, 1 px in from the sides
	return Rect2(center + Vector2(-ts.x / 2.0 + 1.0, 0.0), Vector2(ts.x - 2.0, ts.y / 2.0))
