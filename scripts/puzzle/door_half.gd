class_name DoorHalf
extends AnimatableBody2D
# One sliding half of a piston door: a solid stone slab with an iron frame and rivets.
# PistonDoor makes two of these in code and slides them between closed and open.

const SLAB := preload("res://assets/TEMP/sprites/door_slab.png")   # dungeon brick with iron bands
const IRON := Color(0.15, 0.16, 0.2)
const RIVET := Color(0.77, 0.79, 0.86)

var closed_position: Vector2
var open_position: Vector2
var _size: Vector2
var _gap: Rect2   # the door's gap, in the parent's coordinates: the hitbox never leaves it
var _shape: CollisionShape2D
var _box: RectangleShape2D


# size: this half's size. index: 0 = left/top half, 1 = right/bottom half.
# vertical: the door is in a wall, so the halves slide up and down.
# gap: the whole door opening (parent coordinates). Anything outside it is cut off.
func setup(size: Vector2, index: int, vertical: bool, gap: Rect2) -> void:
	sync_to_physics = false   # the collision moves exactly with the picture
	collision_layer = 1       # World: solid for the player and the babies
	collision_mask = 0
	_size = size
	_gap = gap
	_place(size, index, vertical)
	_add_collision(size)
	_add_slab(size)
	_add_frame(size, index, vertical)
	_add_rivets(size)


# Moves the half (the door tweens this) and trims its hitbox to match.
func slide_to(pos: Vector2) -> void:
	position = pos
	clip_collision()


# Shrinks the hitbox to the part of this half still inside the gap.
func clip_collision() -> void:
	var inside := Rect2(position - _size / 2.0, _size).intersection(_gap)
	if inside.size.x < 0.5 or inside.size.y < 0.5:
		_shape.set_deferred("disabled", true)
		return
	_box.size = inside.size
	_shape.position = inside.get_center() - position
	_shape.set_deferred("disabled", false)


func get_target(open: bool) -> Vector2:
	if open:
		return open_position
	return closed_position


# Closed: each half fills its own side of the gap.
# Open: it has slid one half-width away from the middle, into the wall.
func _place(size: Vector2, index: int, vertical: bool) -> void:
	closed_position = size / 2.0
	var slide := Vector2.ZERO
	if vertical:
		closed_position.y += size.y * index
		slide.y = size.y
	else:
		closed_position.x += size.x * index
		slide.x = size.x
	if index == 0:
		slide = -slide
	open_position = closed_position + slide
	position = closed_position


func _add_collision(size: Vector2) -> void:
	_box = RectangleShape2D.new()
	_box.size = size
	_shape = CollisionShape2D.new()
	_shape.shape = _box
	add_child(_shape)


func _add_slab(size: Vector2) -> void:
	var slab := Polygon2D.new()
	slab.texture = SLAB
	slab.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	slab.polygon = _rect(-size / 2.0, size)
	slab.texture_offset = size / 2.0
	add_child(slab)


# Iron bars down both sides. In a wall door the seam between the halves gets one too
# (the slab texture already has bands across the top and bottom).
func _add_frame(size: Vector2, index: int, vertical: bool) -> void:
	var top_left := -size / 2.0
	_add_bar(Rect2(top_left.x, top_left.y, 1, size.y))
	_add_bar(Rect2(size.x / 2.0 - 1, top_left.y, 1, size.y))
	if vertical:
		var seam_y := top_left.y
		if index == 0:
			seam_y = size.y / 2.0 - 1
		_add_bar(Rect2(top_left.x, seam_y, size.x, 1))


func _add_bar(area: Rect2) -> void:
	var bar := Polygon2D.new()
	bar.color = IRON
	bar.polygon = _rect(area.position, area.size)
	add_child(bar)


func _add_rivets(size: Vector2) -> void:
	var inset := size / 2.0 - Vector2(2.5, 0.5)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var rivet := Polygon2D.new()
		rivet.color = RIVET
		rivet.polygon = _rect(corner * inset - Vector2(0.5, 0.5), Vector2.ONE)
		add_child(rivet)


func _rect(pos: Vector2, size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])
