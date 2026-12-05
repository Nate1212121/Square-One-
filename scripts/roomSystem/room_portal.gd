class_name RoomPortal
extends Area2D

@export var target_room: NodePath
@export var size := Vector2(32, 24)

const PLAYER_LAYER := 2

var _sending := false


func _ready() -> void:
	add_to_group("room_portals")
	collision_layer = 0
	collision_mask = PLAYER_LAYER
	monitorable = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	add_child(shape)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if _sending or body.name != "Player" or not body is CharacterBody2D or DeathEffect.is_dying(body):
		return
	var room := get_node_or_null(target_room)
	var start: Node2D = null
	if room:
		start = room.get_node_or_null("PlayerStart") as Node2D
	if start == null:
		push_warning("RoomPortal %s: no PlayerStart in %s" % [name, target_room])
		return
	_sending = true
	var lift := get_tree().get_first_node_in_group("exit_lift")
	if lift:
		lift.lifting = false
	var dad := body as CharacterBody2D
	dad.global_position = start.global_position
	dad.velocity = Vector2.ZERO
	if "is_ground_pounding" in dad:
		dad.is_ground_pounding = false
	var cam := get_viewport().get_camera_2d()
	if cam and "has_room" in cam:
		cam.has_room = false
	await get_tree().physics_frame
	_sending = false


func covers(point: Vector2) -> bool:
	return Rect2(global_position - size / 2.0, size).has_point(point)
