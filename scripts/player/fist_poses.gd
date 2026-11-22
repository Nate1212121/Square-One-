class_name PlayerFists
extends Node
# Moves Dad's two fists: bobbing at his sides, swung back when sprinting,
# grabbing the wall when sliding, and raised up during a ground pound.
# PlayerMovement calls update() every frame (after the squash, which pushes the fists out).

const SPRINT_FIST_BACK := 11.0    # sprinting: how far behind the body the fists go
const SPRINT_FIST_TOP := -1.0     # sprinting: height of the upper fist
const SPRINT_FIST_BOTTOM := 4.0   # sprinting: height of the lower fist
const WALL_GRAB := Vector2(4.0, -9.0)   # wall slide: just above the head, toward the wall
const POUND_FIST_HEIGHT := -14.0  # ground pound: fists raised above the head...
const POUND_FIST_SPREAD := 4.0    # ...this far apart
const POUND_FOLLOW_BOOST := 2.5   # ground pound: fists move this much faster

@export var bob_height := 1.0     # pixels up/down while floating
@export var bob_speed := 5.0      # how fast they bob
@export var trail := 0.025        # how much they lag behind when moving
@export var max_trail := 4.0      # never lag more than this many pixels
@export var follow := 18.0        # how quickly they catch up (higher = snappier)

var bob_time := 0.0
var left_home := Vector2.ZERO     # resting spots, as placed in the editor
var right_home := Vector2.ZERO
var smooth_position := {}         # fist -> smooth position; fist.position is this snapped to pixels
var half_size := {}               # fist -> half its width and height

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var left_fist: Polygon2D = player.get_node("LeftFist")
@onready var right_fist: Polygon2D = player.get_node("RightFist")


func _ready() -> void:
	# The fists may be placed with "offset" in the editor. Move that into position,
	# because the poses work in positions (the hands use offset while aiming).
	for fist: Polygon2D in [left_fist, right_fist]:
		fist.position += fist.offset
		fist.offset = Vector2.ZERO
		var half := Vector2.ZERO
		for point in fist.polygon:
			half = half.max(point.abs())
		half_size[fist] = half
	left_home = left_fist.position
	right_home = right_fist.position


func update(delta: float) -> void:
	bob_time += delta * bob_speed
	var bob := Vector2(0, sin(bob_time) * bob_height)   # same bob for both = in sync

	# Normal: at his sides (pushed out when the body is wide), drifting behind the movement
	var drift := (-player.velocity * trail).limit_length(max_trail)
	var left_target := Vector2(left_home.x * body.scale.x, left_home.y) + drift
	var right_target := Vector2(right_home.x * body.scale.x, right_home.y) + drift
	var speed := follow

	# Sprinting: both fists swing straight back, ninja-run style
	var sprint := player.sprint_amount()
	if sprint > 0.0:
		var back := -signf(player.velocity.x) * SPRINT_FIST_BACK
		left_target = left_target.lerp(Vector2(back, SPRINT_FIST_TOP), sprint)
		right_target = right_target.lerp(Vector2(back, SPRINT_FIST_BOTTOM), sprint)

	# Wall slide: the fist on the wall side grabs the wall
	if player.is_wall_sliding:
		var grab := Vector2(-player.wall_normal_x * WALL_GRAB.x, WALL_GRAB.y)
		if player.wall_normal_x > 0.0:
			left_target = grab
		else:
			right_target = grab

	# Ground pound: both fists thrown straight up, fast
	if player.is_ground_pounding:
		left_target = Vector2(-POUND_FIST_SPREAD, POUND_FIST_HEIGHT)
		right_target = Vector2(POUND_FIST_SPREAD, POUND_FIST_HEIGHT)
		speed = follow * POUND_FOLLOW_BOOST

	_move_fist(left_fist, left_target + bob, delta, speed)
	_move_fist(right_fist, right_target + bob, delta, speed)


func _move_fist(fist: Polygon2D, target: Vector2, delta: float, speed: float) -> void:
	# This smoothing works the same at any frame rate
	var smooth: Vector2 = smooth_position.get(fist, fist.position)
	smooth = smooth.lerp(target, 1.0 - exp(-speed * delta))
	smooth_position[fist] = smooth
	# Put the fist's edges on whole pixels. Rounding the edge (not the center) keeps
	# the odd-sized left and right fists mirror images of each other.
	var half: Vector2 = half_size.get(fist, Vector2.ZERO)
	fist.position = Vector2(round(smooth.x - half.x) + half.x, round(smooth.y - half.y) + half.y)
