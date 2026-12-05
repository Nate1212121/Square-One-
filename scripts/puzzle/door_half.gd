class_name DoorHalf
extends AnimatableBody2D
# One sliding half of a piston door: a 16x16 piece of the door's sprite sheet. In a floor or
# ceiling it's a steel hatch with a hazard stripe on top; in a wall it's a steel security
# shutter. PistonDoor makes two of these in code and animates them (see piston_door.gd).

const CELL := 16   # every frame on the door sheets is 16x16

var closed_position: Vector2
var open_position: Vector2
var _size: Vector2
var _gap: Rect2   # the door's gap, in the parent's coordinates: the hitbox never leaves it
var _lip := 0.0   # the strip left in the gap when open: drawn, but not solid (2026-12-03, the user:
                  # "they shouldnt stick out, maybe visually like it is but not hitbox")
var _shape: CollisionShape2D
var _box: RectangleShape2D
var _look: Sprite2D
var _row := 0
var _away := Vector2.ZERO   # the way this half slides open (away from the seam)


# size: this half's size. index: 0 = left/top half, 1 = right/bottom half.
# vertical: the door is in a wall, so the halves slide up and down.
# gap: the whole door opening (parent coordinates). Anything outside it is cut off.
# lip: how much of the half stays in the gap when open (so you can see there's a door).
# sheet / row: its frames are this row of the door's sprite sheet.
func setup(size: Vector2, index: int, vertical: bool, gap: Rect2, lip: float, sheet: Texture2D, row: int) -> void:
	sync_to_physics = false   # the collision moves exactly with the picture
	collision_layer = 1       # World: solid for the player and the babies
	collision_mask = 0
	_size = size
	_gap = gap
	_lip = lip
	_row = row
	_place(size, index, vertical, lip)
	_add_collision(size)
	_add_look(sheet)


# Moves the half (the door tweens this) and trims its hitbox to match.
func slide_to(pos: Vector2) -> void:
	position = pos
	clip_collision()


# Shrinks the hitbox to the part of this half still inside the gap. Once only the lip is left
# (open), there's no hitbox at all: the lip is just the picture of the door's edge.
func clip_collision() -> void:
	var inside := Rect2(position - _size / 2.0, _size).intersection(_gap)
	var along := inside.size.x if _away.x != 0.0 else inside.size.y   # how much of it is in the gap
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


# Which frame of its row the half shows (see piston_door.gd for what each one is).
func set_frame(frame: int) -> void:
	_look.region_rect = Rect2(frame * CELL, _row * CELL, CELL, CELL)


# Shifts the picture (never the hitbox) this many pixels away from the seam: the shudder
# before it opens and the bounce after it slams.
func set_nudge(pixels: float) -> void:
	_look.position = _away * roundf(pixels)


# Puts something on the half's picture (a keycard reader), so it shudders and slides with it.
# Its position is from the half's middle.
func attach(node: Node2D) -> void:
	_look.add_child(node)


# Closed: each half fills its own side of the gap.
# Open: it has slid away from the middle, into the wall, all but `lip` pixels.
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
