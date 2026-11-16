extends Node2D
## Lever that shuts turrets off. Flick it by standing next to it and pressing E
## ("interact"), or by hitting it with a thrown fist. Its light goes from red to
## green and it sends `flipped`.
##
## Which turrets: each turret picks its lever (the turret's "Lever" setting in the
## Inspector), and a wire is drawn between them. One lever can run several turrets.
## Dying resets the room: the lever flips back, turrets come back on.

signal flipped

const DeathEffect := preload("res://scripts/death_effect.gd")

@export var hit_size := Vector2(12, 14)    # stand in this box (centered just above the base) and press E to flick it
@export var fist_hit_speed := 40.0         # a thrown fist this fast flicks it

var is_flipped := false
var player: CharacterBody2D

@onready var handle: Node2D = $HandlePivot
@onready var light: Polygon2D = $Light
@onready var off_angle := handle.rotation


func _ready() -> void:
	if not InputMap.has_action("interact"):   # E, unless the Input Map already has "interact"
		InputMap.add_action("interact")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("interact", key)
	var room := _my_room()
	if room:
		if not room.has_signal("reset"):
			room.add_user_signal("reset")   # still works if room.gd is an old copy without it
		room.connect("reset", reset)


func reset() -> void:
	is_flipped = false
	handle.rotation = off_angle
	light.color = Color(0.95, 0.2, 0.2)


func _physics_process(_delta: float) -> void:
	if is_flipped:
		return
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return
	var box := Rect2(global_position + Vector2(0, -hit_size.y / 2) - Vector2(hit_size.x / 2, 0), hit_size)
	# The player standing next to it and pressing E
	if not DeathEffect.is_dying(player) and box.grow(6).has_point(player.global_position) \
			and Input.is_action_just_pressed("interact"):
		flip()
		return
	# A thrown fist flying into it
	var thrower := player.get_node_or_null("HandThrower")
	if thrower and "thrown" in thrower:
		for fist in thrower.thrown:
			var hand = thrower.thrown[fist]
			if is_instance_valid(hand) and not thrower.returning.has(fist) \
					and hand.linear_velocity.length() >= fist_hit_speed and box.grow(2).has_point(hand.global_position):
				flip()
				return


func flip() -> void:
	if is_flipped:
		return
	is_flipped = true
	var t := create_tween()
	t.tween_property(handle, "rotation", -off_angle, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	light.color = Color(0.3, 0.95, 0.4)
	flipped.emit()   # linked turrets (and their wires) listen for this


func _my_room() -> Node2D:
	var n := get_parent()
	while n != null and not n.has_method("get_world_rect"):
		n = n.get_parent()
	return n as Node2D
