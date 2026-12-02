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


# size: this half's size. index: 0 = left/top half, 1 = right/bottom half.
# vertical: the door is in a wall, so the halves slide up and down.
func setup(size: Vector2, index: int, vertical: bool) -> void:
	sync_to_physics = false   # the collision moves exactly with the picture
	collision_layer = 1       # World: solid for the player and the babies
	collision_mask = 0
	_place(size, index, vertical)
	_add_collision(size)
	_add_look(size, vertical)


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
	var rect := RectangleShape2D.new()
	rect.size = size
	var shape := CollisionShape2D.new()
	shape.shape = rect
	add_child(shape)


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

