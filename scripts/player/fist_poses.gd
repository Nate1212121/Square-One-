class_name PlayerFists
extends Node

const SPRINT_FIST_BACK := 11.0
const SPRINT_FIST_TOP := -1.0
const SPRINT_FIST_BOTTOM := 4.0
const WALL_GRAB := Vector2(4.0, -9.0)
const POUND_FIST_HEIGHT := -14.0
const POUND_FIST_SPREAD := 4.0
const POUND_FOLLOW_BOOST := 2.5

@export var bob_height := 1.0
@export var bob_speed := 5.0
@export var trail := 0.025
@export var max_trail := 4.0
@export var follow := 18.0

var bob_time := 0.0
var left_home := Vector2.ZERO
var right_home := Vector2.ZERO
var smooth_position := {}
var half_size := {}

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var left_fist: Polygon2D = player.get_node("LeftFist")
@onready var right_fist: Polygon2D = player.get_node("RightFist")


func _ready() -> void:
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
	var bob := Vector2(0, sin(bob_time) * bob_height)

	var drift := (-player.velocity * trail).limit_length(max_trail)
	var left_target := Vector2(left_home.x * body.scale.x, left_home.y) + drift
	var right_target := Vector2(right_home.x * body.scale.x, right_home.y) + drift
	var speed := follow

	var sprint := player.sprint_amount()
	if sprint > 0.0:
		var back := -signf(player.velocity.x) * SPRINT_FIST_BACK
		left_target = left_target.lerp(Vector2(back, SPRINT_FIST_TOP), sprint)
		right_target = right_target.lerp(Vector2(back, SPRINT_FIST_BOTTOM), sprint)

	if player.is_wall_sliding:
		var grab := Vector2(-player.wall_normal_x * WALL_GRAB.x, WALL_GRAB.y)
		if player.wall_normal_x > 0.0:
			left_target = grab
		else:
			right_target = grab

	if player.is_ground_pounding:
		left_target = Vector2(-POUND_FIST_SPREAD, POUND_FIST_HEIGHT)
		right_target = Vector2(POUND_FIST_SPREAD, POUND_FIST_HEIGHT)
		speed = follow * POUND_FOLLOW_BOOST

	_move_fist(left_fist, left_target + bob, delta, speed)
	_move_fist(right_fist, right_target + bob, delta, speed)


func _move_fist(fist: Polygon2D, target: Vector2, delta: float, speed: float) -> void:
	var smooth: Vector2 = smooth_position.get(fist, fist.position)
	smooth = smooth.lerp(target, 1.0 - exp(-speed * delta))
	smooth_position[fist] = smooth
	var half: Vector2 = half_size.get(fist, Vector2.ZERO)
	fist.position = Vector2(round(smooth.x - half.x) + half.x, round(smooth.y - half.y) + half.y)
