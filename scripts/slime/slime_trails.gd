class_name SlimeTrails
extends Node2D

const Canvas := preload("res://scripts/slime/slime_canvas.gd")

const MAIN := Color("5faa54")
const LIGHT := Color("8dcf7f")
const DARK := Color("417f37")
const SURFACE_LAYERS := 1 | 32
const NO_PIXEL := Vector2i(1 << 30, 1 << 30)
const CLIMB := 3

const EDGE_SHARE := 0.25
const DRIP_CHANCE := 0.07
const DRIP_LENGTH := 3
const CEILING_DROP_CHANCE := 0.03
const SPLASH_SPREAD := 12.0
const SPLASH_DROPS := 14
const DROP_GRAVITY := 700.0
const DROP_LIFE := 1.5
const FAST_DROP := 150.0
const MAX_DROPS := 400

static var _instance: SlimeTrails


class Region:
	var rect: Rect2
	var layers: Array[TileMapLayer]
	var canvas: Canvas


class Drop:
	var pos: Vector2
	var vel: Vector2
	var life: float
	var color: Color


var _regions: Array[Region] = []
var _regions_found := false
var _last_region: Region
var _surface_ids := {}
var _drops: Array[Drop] = []


static func smear(from: Node, a: Vector2, b: Vector2, normal: Vector2, density := 1.0, reach := 1) -> int:
	var slime := instance(from)
	return slime._smear(a, b, normal, density, reach) if slime else 0


static func splash(from: Node, at: Vector2, normal: Vector2, strength: float, width := 0.0) -> void:
	var slime := instance(from)
	if slime:
		slime._splash(at, normal, strength, width)


static func burst(from: Node, at: Vector2, count: int, speed := 200.0) -> void:
	var slime := instance(from)
	if slime:
		for i in count:
			var dir := Vector2.from_angle(randf() * TAU)
			slime._launch(at + dir * 3.0, dir * speed * randf_range(0.35, 1.0))


static func erase(from: Node, area: Rect2) -> void:
	var slime := instance(from)
	if slime:
		slime._erase(area)


static func instance(from: Node) -> SlimeTrails:
	if is_instance_valid(_instance) and _instance.is_inside_tree() and not _instance.is_queued_for_deletion():
		return _instance
	if Engine.is_editor_hint() or from == null or not from.is_inside_tree():
		return null
	var scene := from.get_tree().current_scene
	if scene == null or not scene.is_node_ready():
		return null
	_instance = load("res://scripts/slime/slime_trails.gd").new()
	_instance.name = "SlimeTrails"
	scene.add_child(_instance)
	return _instance


func _ready() -> void:
	top_level = true
	z_index = 5


func _smear(a: Vector2, b: Vector2, normal: Vector2, density: float, reach: int) -> int:
	var count := maxi(1, roundi(a.distance_to(b)))
	var touching := 0
	for i in count:
		var t := (i + 0.5) / count
		var px := _surface_pixel(a.lerp(b, t), normal, reach)
		if px == NO_PIXEL:
			continue
		touching += 1
		var middle := 1.0 - absf(t * 2.0 - 1.0)
		if randf() < density * lerpf(EDGE_SHARE, 1.0, middle):
			_slime_pixel(px, normal)
	return touching


func _splash(at: Vector2, normal: Vector2, strength: float, width: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	var along := Vector2(-normal.y, normal.x)
	var spread := SPLASH_SPREAD * s
	var half := width / 2.0 + spread
	var count := maxi(1, ceili(half * 2.0))
	for i in count:
		var offset := -half + (i + 0.5) * half * 2.0 / count
		var past := 0.0
		if spread > 0.0:
			past = clampf((absf(offset) - width / 2.0) / spread, 0.0, 1.0)
		if randf() > lerpf(1.0, 0.15, past):
			continue
		var px := _surface_pixel(at + along * offset, normal, CLIMB)
		if px == NO_PIXEL:
			continue
		_slime_pixel(px, normal)
		if past < 0.5 and randf() < s * 0.5:
			_drip(px, normal, randi_range(1, 1 + roundi(s * 2.0)))
	var drops := roundi(strength * SPLASH_DROPS * randf_range(0.7, 1.3))
	for i in drops:
		var side := randf_range(-1.0, 1.0)
		var vel := along * side * randf_range(40.0, lerpf(70.0, 200.0, s)) \
			+ normal * randf_range(30.0, lerpf(60.0, 230.0, s))
		_launch(at + normal * 1.5 + along * side * width * 0.5, vel)


func _surface_pixel(point: Vector2, normal: Vector2, reach: int) -> Vector2i:
	var out := Vector2i(normal.round())
	for k in reach:
		var px := Vector2i((point - normal * (k + 0.5)).floor())
		if not _is_tile(px):
			continue
		for climb in CLIMB:
			if not _is_tile(px + out):
				return px
			px += out
		return NO_PIXEL
	return NO_PIXEL


func _slime_pixel(px: Vector2i, normal: Vector2) -> void:
	var canvas := _canvas_at(px)
	if canvas == null or canvas.is_painted(px):
		return
	canvas.paint(px, _pick_color())
	if randf() < DRIP_CHANCE:
		_drip(px, normal, randi_range(1, DRIP_LENGTH))
	if normal.y > 0.5 and randf() < CEILING_DROP_CHANCE:
		_launch(Vector2(px) + Vector2(0.5, 1.5), Vector2(0.0, 10.0))


func _drip(px: Vector2i, normal: Vector2, length: int) -> void:
	if absf(normal.x) > 0.5:
		var out := Vector2i(roundi(normal.x), 0)
		for j in range(1, length + 1):
			var p := px + Vector2i(0, j)
			if not _is_tile(p) or _is_tile(p + out):
				return
			_paint(p, DARK)
	elif normal.y < -0.5:
		for j in range(1, mini(length, 2) + 1):
			var p := px + Vector2i(0, j)
			if not _is_tile(p):
				return
			_paint(p, DARK)


func _pick_color() -> Color:
	var roll := randf()
	if roll < 0.18:
		return LIGHT
	if roll < 0.28:
		return DARK
	return MAIN


func _launch(pos: Vector2, vel: Vector2) -> void:
	if _drops.size() >= MAX_DROPS or _is_tile(Vector2i(pos.floor())):
		return
	var drop := Drop.new()
	drop.pos = pos
	drop.vel = vel
	drop.life = DROP_LIFE
	drop.color = LIGHT if randf() < 0.3 else MAIN
	_drops.append(drop)


func _physics_process(delta: float) -> void:
	if _drops.is_empty():
		return
	for i in range(_drops.size() - 1, -1, -1):
		if not _fly(_drops[i], delta):
			_drops.remove_at(i)
	queue_redraw()


func _fly(drop: Drop, delta: float) -> bool:
	drop.life -= delta
	if drop.life <= 0.0:
		return false
	drop.vel.y += DROP_GRAVITY * delta
	var step := drop.vel * delta
	var steps := maxi(1, ceili(step.length()))
	for i in steps:
		var next := drop.pos + step / steps
		var from := Vector2i(drop.pos.floor())
		var px := Vector2i(next.floor())
		if px != from and _is_tile(px):
			_land(drop, from, px)
			return false
		drop.pos = next
	return true


func _land(drop: Drop, air: Vector2i, px: Vector2i) -> void:
	var out := (air - px).clampi(-1, 1)
	if out.x != 0 and out.y != 0:
		out = Vector2i(0, out.y) if not _is_tile(px + Vector2i(0, out.y)) else Vector2i(out.x, 0)
	var normal := Vector2(out)
	_paint(px, drop.color)
	if drop.vel.length() > FAST_DROP:
		var along := Vector2i(-out.y, out.x) * (1 if randf() < 0.5 else -1)
		var next := px + along
		if _is_tile(next) and not _is_tile(next + out):
			_paint(next, MAIN)
	if absf(normal.x) > 0.5 and randf() < 0.4:
		_drip(px, normal, randi_range(1, DRIP_LENGTH))


func _draw() -> void:
	for drop in _drops:
		draw_rect(Rect2(drop.pos.floor(), Vector2.ONE), drop.color)


func _erase(area: Rect2) -> void:
	var pixels := Rect2i(Vector2i(area.position.floor()), Vector2i(area.size.ceil()))
	for region in _regions:
		if is_instance_valid(region.canvas) and region.rect.intersects(area):
			region.canvas.erase(pixels)


func _is_tile(px: Vector2i) -> bool:
	var p := Vector2(px) + Vector2(0.5, 0.5)
	var region := _region_at(p)
	if region == null:
		return false
	for layer in region.layers:
		if not is_instance_valid(layer) or not layer.collision_enabled:
			continue
		var local := layer.to_local(p)
		var cell := layer.local_to_map(local)
		var data := layer.get_cell_tile_data(cell)
		if data == null:
			continue
		var in_tile := local - layer.map_to_local(cell)
		for id: int in _surface_ids_of(layer.tile_set):
			for i in data.get_collision_polygons_count(id):
				if Geometry2D.is_point_in_polygon(in_tile, data.get_collision_polygon_points(id, i)):
					return true
	return false


func _paint(px: Vector2i, color: Color) -> void:
	var canvas := _canvas_at(px)
	if canvas:
		canvas.paint(px, color)


func _surface_ids_of(tile_set: TileSet) -> Array:
	if not _surface_ids.has(tile_set):
		var ids := []
		for i in tile_set.get_physics_layers_count():
			if tile_set.get_physics_layer_collision_layer(i) & SURFACE_LAYERS:
				ids.append(i)
		_surface_ids[tile_set] = ids
	return _surface_ids[tile_set]


func _region_at(p: Vector2) -> Region:
	if _last_region and _last_region.rect.has_point(p):
		return _last_region
	if not _regions_found:
		_find_regions()
	for region in _regions:
		if region.rect.has_point(p):
			_last_region = region
			return region
	return null


func _find_regions() -> void:
	_regions_found = true
	for room in get_tree().get_nodes_in_group("rooms"):
		if room.has_method("get_world_rect"):
			_add_region(room.get_world_rect(), room.get_children())
	if _regions.is_empty():
		_add_region(Rect2(-1e6, -1e6, 2e6, 2e6), get_parent().find_children("*", "TileMapLayer", true, false))


func _add_region(rect: Rect2, nodes: Array) -> void:
	var region := Region.new()
	region.rect = rect
	for node in nodes:
		var layer := node as TileMapLayer
		if layer and layer.collision_enabled and layer.tile_set and not _surface_ids_of(layer.tile_set).is_empty():
			region.layers.append(layer)
	if not region.layers.is_empty():
		_regions.append(region)


func _canvas_at(px: Vector2i) -> Canvas:
	var region := _region_at(Vector2(px) + Vector2(0.5, 0.5))
	if region == null:
		return null
	if is_instance_valid(region.canvas):
		return region.canvas
	var anchor: TileMapLayer = region.layers[-1]
	for layer in region.layers:
		if layer.name == &"Foreground":
			anchor = layer
	var canvas := Canvas.new()
	canvas.name = "Slime"
	canvas.z_index = anchor.z_index
	canvas.z_as_relative = anchor.z_as_relative
	anchor.add_sibling(canvas)
	canvas.global_position = Vector2.ZERO
	region.canvas = canvas
	return canvas
