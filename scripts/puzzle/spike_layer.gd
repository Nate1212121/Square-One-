@tool
class_name SpikeLayer
extends TileMapLayer

const PLAYER_HALF := Vector2(6, 6)
const PASS_THROUGH_SPEED := 1.0
const HAZARD_COLLISION_LAYER := 64
const PLAIN_SPIKES := Vector2i(0, 6)
const SLIMED_SPIKES := Vector2i(1, 6)
const SLIME_REACH := 8.0
const TRANSFORM_FLAGS := TileSetAtlasSource.TRANSFORM_FLIP_H | TileSetAtlasSource.TRANSFORM_FLIP_V \
	| TileSetAtlasSource.TRANSFORM_TRANSPOSE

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
	var body := Rect2(player.global_position - PLAYER_HALF, PLAYER_HALF * 2.0).grow(-1.0)
	if _touching_hazard(body, player.velocity):
		_slime_spikes(body.grow(SLIME_REACH))
		DeathEffect.kill(player)


func _slime_spikes(area: Rect2) -> void:
	var first := local_to_map(to_local(area.position))
	var last := local_to_map(to_local(area.end))
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var cell := Vector2i(x, y)
			if get_cell_atlas_coords(cell) != PLAIN_SPIKES:
				continue
			var data := get_cell_tile_data(cell)
			if data == null or not data.get_custom_data_by_layer_id(_hazard_layer) \
					or not _hurt_box(cell, data).intersects(area):
				continue
			var source := get_cell_source_id(cell)
			var alternative := get_cell_alternative_tile(cell)
			var atlas := tile_set.get_source(source) as TileSetAtlasSource
			if atlas and atlas.has_tile(SLIMED_SPIKES) \
					and atlas.has_alternative_tile(SLIMED_SPIKES, alternative & ~TRANSFORM_FLAGS):
				set_cell(cell, source, SLIMED_SPIKES, alternative)


func _pop_hands() -> void:
	var half := Vector2.ONE * Hand.RADIUS
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		if hand.is_going_home() or hand.is_popped():
			continue
		if _touching_hazard(Rect2(hand.global_position - half, half * 2.0).grow(-0.5)):
			hand.pop()


func _touching_hazard(body: Rect2, velocity := Vector2.ZERO) -> bool:
	var first := local_to_map(to_local(body.position))
	var last := local_to_map(to_local(body.end))
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var cell := Vector2i(x, y)
			var data := get_cell_tile_data(cell)
			if data == null or not data.get_custom_data_by_layer_id(_hazard_layer):
				continue
			var hurt := _hurt_box(cell, data)
			if hurt.intersects(body) and velocity.dot(_point_direction(cell, hurt)) < PASS_THROUGH_SPEED:
				return true
	return false


func _point_direction(cell: Vector2i, hurt: Rect2) -> Vector2:
	var offset := hurt.get_center() - to_global(map_to_local(cell))
	if absf(offset.x) > absf(offset.y):
		return Vector2(-signf(offset.x), 0.0)
	return Vector2(0.0, -signf(offset.y))


func _hurt_box(cell: Vector2i, data: TileData) -> Rect2:
	var center := to_global(map_to_local(cell))
	if _hazard_physics_layer >= 0 and data.get_collision_polygons_count(_hazard_physics_layer) > 0:
		var points := data.get_collision_polygon_points(_hazard_physics_layer, 0)
		var box := Rect2(points[0], Vector2.ZERO)
		for point in points:
			box = box.expand(point)
		return Rect2(center + box.position, box.size)
	var ts := Vector2(tile_set.tile_size)
	return Rect2(center + Vector2(-ts.x / 2.0 + 1.0, 0.0), Vector2(ts.x - 2.0, ts.y / 2.0))
