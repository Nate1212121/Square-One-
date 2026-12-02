@tool
class_name SpikeLayer
extends TileMapLayer
# Tiles with the "hazard" custom data kill the player, and pop thrown hands
# (Hand.pop: they burst and come back to the player a few seconds later). The metal block layer
# (MetalAutotileLayer) extends this, so spikes can be painted right on it.
# The deadly area is the tile's hazard shape: its polygon on the tileset's
# physics layer whose collision layer is HAZARD_COLLISION_LAYER (64).

const PLAYER_HALF := Vector2(6, 6)   # the player is 12 x 12
const HAZARD_COLLISION_LAYER := 64

var player: CharacterBody2D
var _hazard_layer := -1
var _hazard_physics_layer := -1


func _ready() -> void:
	if tile_set:
		_hazard_layer = tile_set.get_custom_data_layer_by_name("hazard")
		for i in tile_set.get_physics_layers_count():
			if tile_set.get_physics_layer_collision_layer(i) == HAZARD_COLLISION_LAYER:
				_hazard_physics_layer = i
				break


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _hazard_layer < 0:
		return
	_pop_hands()
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return
	if DeathEffect.is_dying(player):
		return
	# A pixel of forgiveness on every side
	if _touching_hazard(Rect2(player.global_position - PLAYER_HALF, PLAYER_HALF * 2.0).grow(-1.0)):
		DeathEffect.kill(player)


# Thrown hands out in the level pop on spikes. Hands flying home pass through walls,
# so they're left alone (popping them on the way back would just be unfair).
func _pop_hands() -> void:
	var half := Vector2.ONE * Hand.RADIUS
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		if hand.is_going_home() or hand.is_popped():
			continue
		if _touching_hazard(Rect2(hand.global_position - half, half * 2.0).grow(-0.5)):
			hand.pop()


func _touching_hazard(body: Rect2) -> bool:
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
	if _hazard_physics_layer >= 0 and data.get_collision_polygons_count(_hazard_physics_layer) > 0:
		var points := data.get_collision_polygon_points(_hazard_physics_layer, 0)
		var box := Rect2(points[0], Vector2.ZERO)
		for point in points:
			box = box.expand(point)
		return Rect2(center + box.position, box.size)
	var ts := Vector2(tile_set.tile_size)     # no hazard shape: the bottom half, 1 px in from the sides
	return Rect2(center + Vector2(-ts.x / 2.0 + 1.0, 0.0), Vector2(ts.x - 2.0, ts.y / 2.0))
