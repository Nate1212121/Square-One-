extends Area2D
## Floor button for puzzle rooms. It's held down while anything rests on it:
## the player or a thrown baby slime. Piston doors listen to it (see piston_door.gd).
## The scene's origin is the floor surface: place it at the bottom of a floor cell.

signal active_changed(active: bool)

@export var color := Color(0.94, 0.77, 0.25)   # matches the lamp on the door(s) it opens

var active := false
var _bodies := {}   # things resting on the button right now

@onready var plate: Polygon2D = $Plate


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 4   # layer 1: player, layer 3: thrown babies
	plate.color = color
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node) -> void:
	# Only movable things count (not the floor tiles, walls or doors)
	if body is CharacterBody2D or body is RigidBody2D:
		if body is RigidBody2D:
			# a baby slime landing on a button sticks to it instead of rolling off
			body.linear_velocity = Vector2.ZERO
			body.angular_velocity = 0.0
		_bodies[body] = true
		_update()


func _on_body_exited(body: Node) -> void:
	_bodies.erase(body)
	_update()


func _update() -> void:
	var now := not _bodies.is_empty()
	if now == active:
		return
	active = now
	plate.position.y = 1.0 if active else 0.0   # pushed down
	active_changed.emit(active)
