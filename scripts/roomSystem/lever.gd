class_name Lever
extends Node2D
# Lever that shuts turrets off and opens doors. Flick it by pressing E ("interact")
# next to it, or by hitting it with a thrown hand. Resets when its room resets.

signal flipped   # turrets (and their wires) listen for this

const HIT_SIZE := Vector2(12, 14)   # box around the lever's origin that counts as "at the lever"
const PLAYER_REACH := 6.0           # the player can be this much outside the box and still press E
const HAND_REACH := 2.0             # a thrown hand this much outside the box still hits it
const HAND_HIT_SPEED := 40.0        # a thrown hand at least this fast flicks it
const OFF_COLOR := Color(0.95, 0.2, 0.2)
const ON_COLOR := Color(0.3, 0.95, 0.4)

## Doors with the same Channel (or Close Channel) listen to this lever from
## any room in the tower. Leave empty to only link doors by their trigger paths.
@export var channel := ""

var is_flipped := false
var player: CharacterBody2D

@onready var handle: Node2D = $HandlePivot
@onready var light: Polygon2D = $Light
@onready var off_angle := handle.rotation


func _ready() -> void:
	add_to_group("puzzle_triggers")
	var room := _my_room()
	if room:
		room.reset.connect(reset)


func _physics_process(_delta: float) -> void:
	if is_flipped:
		return
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return
	if _player_pressed_e() or _hit_by_hand():
		flip()


func is_on() -> bool:
	return is_flipped


func flip() -> void:
	if is_flipped:
		return
	is_flipped = true
	var tween := create_tween()
	tween.tween_property(handle, "rotation", -off_angle, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	light.color = ON_COLOR
	flipped.emit()


func reset() -> void:
	is_flipped = false
	handle.rotation = off_angle
	light.color = OFF_COLOR


func _hit_box() -> Rect2:
	return Rect2(global_position - HIT_SIZE / 2.0, HIT_SIZE)


func _player_pressed_e() -> bool:
	if DeathEffect.is_dying(player):
		return false
	if not _hit_box().grow(PLAYER_REACH).has_point(player.global_position):
		return false
	return Input.is_action_just_pressed("interact")


func _hit_by_hand() -> bool:
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		if hand.is_going_home():
			continue
		if hand.linear_velocity.length() < HAND_HIT_SPEED:
			continue
		if _hit_box().grow(HAND_REACH).has_point(hand.global_position):
			return true
	return false


func _my_room() -> Room:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	return node as Room
