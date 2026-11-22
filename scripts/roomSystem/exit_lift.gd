extends Node
# Carries the player up through an open exit hatch onto the next room's floor,
# so they can't drop back into the room below. The level generator creates it.

const TILE := 16.0
const LIFT_TIME := 0.8      # give up after this long
const EXIT_HALF_WIDTH := 18.0
const EXIT_DEPTH := 22.0    # how far below the room's top edge the lift starts

var player: Node2D
var exit_point := Vector2.ZERO   # middle of the current room's exit, on its top edge
var room_above: Node2D           # null at the top of the tower
var lifting_into: Node2D         # the room we're carrying the player into (null = not lifting)
var time_left := 0.0


# Called by the generator whenever the player is in a new room.
func watch_exit(exit: Vector2, above: Node2D) -> void:
	exit_point = exit
	room_above = above


# Start carrying the player onto this room's floor, unless already carrying them.
func carry_into(room: Node2D) -> void:
	if lifting_into == null:
		lifting_into = room
		time_left = LIFT_TIME


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if is_instance_valid(room_above) and _head_in_exit():
		carry_into(room_above)
	_carry(delta)


func _head_in_exit() -> bool:
	var pos := player.global_position
	return absf(pos.x - exit_point.x) < EXIT_HALF_WIDTH and pos.y < exit_point.y + EXIT_DEPTH


func _carry(delta: float) -> void:
	if lifting_into == null or not is_instance_valid(lifting_into) or not player is CharacterBody2D:
		lifting_into = null
		return
	time_left -= delta
	var body := player as CharacterBody2D
	var target: float = lifting_into.get_world_rect().end.y - TILE - 22.0   # a little above the new room's floor
	if time_left <= 0.0 or body.global_position.y <= target + 1.0:
		lifting_into = null
		return
	# Just enough upward speed to reach the target against gravity
	var rise: float = body.global_position.y - target
	var speed := sqrt(2.0 * body.get_gravity().y * rise) + 20.0
	body.velocity.y = minf(body.velocity.y, -speed)
