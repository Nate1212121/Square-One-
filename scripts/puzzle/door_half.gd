class_name DoorHalf
extends AnimatableBody2D

const CELL := 16

var closed_position: Vector2
var open_position: Vector2
var _size: Vector2
var _gap: Rect2
var _lip := 0.0
var _shape: CollisionShape2D
var _box: RectangleShape2D
var _look: Sprite2D
var _row := 0
var _away := Vector2.ZERO


func setup(size: Vector2, index: int, vertical: bool, gap: Rect2, lip: float, sheet: Texture2D, row: int) -> void:
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	_size = size
	_gap = gap
	_lip = lip
	_row = row
	_place(size, index, vertical, lip)
	_add_collision(size)
	_add_look(sheet)


func slide_to(pos: Vector2) -> void:
	position = pos
	clip_collision()


func clip_collision() -> void:
	var inside := Rect2(position - _size / 2.0, _size).intersection(_gap)
	var along := inside.size.x if _away.x != 0.0 else inside.size.y
	if inside.size.x < 0.5 or inside.size.y < 0.5 or along <= _lip + 0.5:
		_shape.set_deferred("disabled", true)
		return
	_box.size = inside.size
	_shape.position = inside.get_center() - position
	_shape.set_deferred("disabled", false)


func get_target(open: bool) -> Vector2:
	if open:
		return open_position
	return closed_position


func set_frame(frame: int) -> void:
	_look.region_rect = Rect2(frame * CELL, _row * CELL, CELL, CELL)


func set_nudge(pixels: float) -> void:
	_look.position = _away * roundf(pixels)


func attach(node: Node2D) -> void:
	_look.add_child(node)


func _place(size: Vector2, index: int, vertical: bool, lip: float) -> void:
	closed_position = size / 2.0
	if vertical:
		closed_position.y += size.y * index
		_away = Vector2.DOWN
	else:
		closed_position.x += size.x * index
		_away = Vector2.RIGHT
	if index == 0:
		_away = -_away
	var length := size.y if vertical else size.x
	open_position = closed_position + _away * (length - lip)
	position = closed_position


func _add_collision(size: Vector2) -> void:
	_box = RectangleShape2D.new()
	_box.size = size
	_shape = CollisionShape2D.new()
	_shape.shape = _box
	add_child(_shape)


func _add_look(sheet: Texture2D) -> void:
	_look = Sprite2D.new()
	_look.texture = sheet
	_look.region_enabled = true
	add_child(_look)
	set_frame(0)
