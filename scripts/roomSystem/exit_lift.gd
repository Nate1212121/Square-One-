extends Node

const LIFT_TIME := 0.8
const EXIT_DEPTH := 22.0
const MARKER_HALF_WIDTH := 18.0
const RISE := 38.0
const TOP_EDGE := 8.0
const SETTLE_TIME := 0.15

var player: Node2D
var tower: Node
var room: Node2D
var target_y := 0.0
var lifting := false
var time_left := 0.0
var settle := 0.0


func _ready() -> void:
	add_to_group("exit_lift")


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
		lifting = false
		return
	if not lifting and is_instance_valid(room):
		var line = _exit_overhead()
		if line != null:
			carry_up_to(line)
	if lifting:
		_carry(delta)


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


func _portal_at(point: Vector2) -> bool:
	for portal in get_tree().get_nodes_in_group("room_portals"):
		if portal.covers(point):
			return true
	return false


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
		lifting = false
		settle = SETTLE_TIME
		return
	var rise: float = body.global_position.y - target_y
	var speed := sqrt(2.0 * body.get_gravity().y * rise) + 20.0
	body.velocity.y = minf(body.velocity.y, -speed)
