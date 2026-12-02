class_name PuzzleButton
extends Area2D
# Floor button for puzzle rooms: held down while the player or a thrown baby rests on it.
# The scene's origin is the floor surface. Piston doors check is_on().

signal active_changed(active: bool)

@export var color := Color(0.94, 0.77, 0.25)   # matches the lamp on the door(s) it opens

var active := false
var _bodies := {}   # things resting on the button right now

@onready var plate: Polygon2D = $Plate


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 4   # Player + Hand (thrown babies)
	plate.color = color
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func is_on() -> bool:
	return active


func _on_body_entered(body: Node) -> void:
	# Only movable things count (not the floor tiles, walls or doors)
	if not (body is CharacterBody2D or body is RigidBody2D):
		return
	if body is Hand:
		body.stick()
		if not body.is_going_home():
			KidQuip.maybe_say(body, "button")
	elif body is RigidBody2D:
		_stick(body)
	_bodies[body] = true
	_update()


func _on_body_exited(body: Node) -> void:
	_bodies.erase(body)
	_update()


# A thrown baby landing on the button sticks to it instead of rolling off
func _stick(body: RigidBody2D) -> void:
	body.linear_velocity = Vector2.ZERO
	body.angular_velocity = 0.0


func _update() -> void:
	var pressed := not _bodies.is_empty()
	if pressed == active:
		return
	active = pressed
	if active:
		plate.position.y = 1.0   # pushed down
		Sfx.play(self, "button_down")
	else:
		plate.position.y = 0.0
		Sfx.play(self, "button_up")
	active_changed.emit(active)
