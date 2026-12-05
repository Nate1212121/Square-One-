extends Node
# Carries the player up through an open hatch in the ceiling onto the floor of the
# room above, so they don't drop straight back down. The Tower creates it and keeps
# `room` set to the room the player is in.
#
# A hatch in the ceiling is either an open PistonDoor on the room's top edge (not an
# entrance hatch), or a Marker2D whose name starts with "Exit" at the middle of a gap.

const LIFT_TIME := 0.8          # give up after this long
const EXIT_DEPTH := 22.0        # how far below the ceiling line the lift kicks in
const MARKER_HALF_WIDTH := 18.0 # an Exit marker's reach to each side
const RISE := 38.0              # carry the player this far above the line between the rooms
const TOP_EDGE := 8.0           # an opening this close to the room's top counts as in the ceiling
const SETTLE_TIME := 0.15       # after a carry, the hatch under him needs this long to slam shut

var player: Node2D
var tower: Node                 # the Tower that made us (for finding the room above)
var room: Node2D                # the room the player is in
var target_y := 0.0             # carrying the player up to this y
var lifting := false
var time_left := 0.0
var settle := 0.0               # just after a carry: a hatch below is still slamming (no pound yet)


func _ready() -> void:
	add_to_group("exit_lift")   # (the player won't start a ground pound while we carry him)


# Start carrying the player up past this line (the y between two rooms).
func carry_up_to(line_y: float) -> void:
	if not lifting:
		lifting = true
		target_y = line_y - RISE
		time_left = LIFT_TIME


func _physics_process(delta: float) -> void:
	settle = maxf(settle - delta, 0.0)
	if player == null or not player is CharacterBody2D:
		return
	if DeathEffect.is_dying(player):
		lifting = false   # dead or frozen: no lift now, and none carried over to the respawn
		return
	if not lifting and is_instance_valid(room):
		var line = _exit_overhead()
		if line != null:
			carry_up_to(line)
	if lifting:
		_carry(delta)


# The y of the ceiling line if the player's head is in an open hatch with a room
# above it, else null.
func _exit_overhead():
	var top: float = room.get_world_rect().position.y
	var pos := player.global_position
	if pos.y >= top + EXIT_DEPTH:
		return null
	for opening in ceiling_openings(room):
		var middle: float = opening.x
		var reach: float = opening.y
		var above := Vector2(middle, top - 4.0)
		if absf(pos.x - middle) < reach and (tower.room_at(above) != null or _portal_at(above)):
			return top
	return null


# A RoomPortal over the hatch counts as a room above it (2026-12-04: the tutorial's last hatch
# leads up into the award hall through one): carry him up into it like any other hatch.
func _portal_at(point: Vector2) -> bool:
	for portal in get_tree().get_nodes_in_group("room_portals"):
		if portal.covers(point):
			return true
	return false


# Every way up out of this room: Vector2(middle x in world, reach to each side).
static func ceiling_openings(in_room: Node2D) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for child in in_room.get_children():
		if child is PistonDoor:
			if child.vertical or child.entrance or not child.is_open or child.position.y > TOP_EDGE:
				continue
			var width: float = child.get_gap_size().x
			found.append(Vector2(child.global_position.x + width / 2.0, width / 2.0 - 6.0))
		elif child is Marker2D and String(child.name).begins_with("Exit") and child.position.y <= TOP_EDGE:
			found.append(Vector2(child.global_position.x, MARKER_HALF_WIDTH))
	return found


func _carry(delta: float) -> void:
	var body := player as CharacterBody2D
	time_left -= delta
	if time_left <= 0.0 or body.global_position.y <= target_y + 1.0 or body.is_on_ceiling():
		lifting = false   # (a low ceiling: stop pushing him into it)
		settle = SETTLE_TIME
		return
	# Just enough upward speed to reach the target against gravity
	var rise: float = body.global_position.y - target_y
	var speed := sqrt(2.0 * body.get_gravity().y * rise) + 20.0
	body.velocity.y = minf(body.velocity.y, -speed)
