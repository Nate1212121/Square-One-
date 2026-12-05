class_name PuzzleButton
extends Area2D

@export var color := Color(0.94, 0.77, 0.25)
@export var channel := ""

var active := false
var _bodies := {}

@onready var plate: Polygon2D = $Plate


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 4
	plate.color = color
	add_to_group("puzzle_triggers")
	if channel != "":
		process_mode = Node.PROCESS_MODE_ALWAYS
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func is_on() -> bool:
	return active


func _on_body_entered(body: Node) -> void:
	if not (body is CharacterBody2D or body is RigidBody2D):
		return
	if body is Hand and not body.is_going_home():
		KidQuip.maybe_say(body, "button")
	if body is RigidBody2D:
		_stick(body)
	_bodies[body] = true
	_update()


func _physics_process(_delta: float) -> void:
	for body in _bodies:
		if body is Hand and is_instance_valid(body) and body.state == Hand.State.ROLLING:
			body.stick()


func _on_body_exited(body: Node) -> void:
	_bodies.erase(body)
	_update()


func _stick(body: RigidBody2D) -> void:
	body.linear_velocity = Vector2.ZERO
	body.angular_velocity = 0.0


func _update() -> void:
	var pressed := not _bodies.is_empty()
	if pressed == active:
		return
	active = pressed
	if active:
		plate.position.y = 1.0
		Sfx.play(self, "button_down")
	else:
		plate.position.y = 0.0
		Sfx.play(self, "button_up")
