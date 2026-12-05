class_name RoomPortal
extends Area2D
## A way between two parts of the Tower that aren't built side by side (2026-12-04: the tutorial's
## last hatch leads into the friend's award hall, and the trophy room's exit door onto the first
## climb floor). When Dad touches it he's put at the target room's PlayerStart, and the room camera
## snaps there, like after a death. The Tower sees him in the new room and does the rest (the kids
## come home, the room's countdown starts...).

## The room to go to (a Room under the Tower), relative to this node: e.g. "../AwardRoom".
@export var target_room: NodePath
## The area that sends him, centred on this node.
@export var size := Vector2(32, 24)

const PLAYER_LAYER := 2   # the player's collision layer (scenes/player.tscn)

var _sending := false


func _ready() -> void:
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
