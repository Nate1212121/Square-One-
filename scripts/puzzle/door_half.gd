class_name DoorHalf
extends AnimatableBody2D
# One sliding half of a piston door. In a floor or ceiling it's a steel hatch with a hazard
# stripe on top; in a wall it's a steel security shutter. PistonDoor makes two of these in
# code and slides them between closed and open.

const HATCH := preload("res://assets/sprites/pieces/hatch.png")       # floor/ceiling half
const SHUTTER := preload("res://assets/sprites/pieces/shutter.png")   # wall half
const EDGE := 2   # the art's ends (2 px) stay as they are; the middle repeats to fit the half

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
	_add_look(size, vertical)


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


# The art (assets/sprites/pieces), stretched to the half's size: the ends stay, the middle repeats.
func _add_look(size: Vector2, vertical: bool) -> void:
	var look := NinePatchRect.new()
	look.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		look.texture = SHUTTER
		look.patch_margin_top = EDGE
		look.patch_margin_bottom = EDGE
		look.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	else:
		look.texture = HATCH
		look.patch_margin_left = EDGE
		look.patch_margin_right = EDGE
		look.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	look.position = -size / 2.0
	look.size = size
	add_child(look)

