class_name Lever
extends Node2D
# Lever that shuts turrets off and opens doors. Flick it by pressing E ("interact")
# next to it, or by hitting it with a thrown hand. Resets when its room resets
# (unless Stays Flicked is on).

signal flipped   # turrets (and their wires) listen for this

# The lever as drawn: the base sits on the floor (the origin) and the handle leans up to 14 px
# above it, to either side. A kid touching any of that flips it.
const HIT_SIZE := Vector2(16, 14)
const HIT_OFFSET := Vector2(0, -7)   # the box's middle, from the origin: all of it above the floor
const PLAYER_REACH := 6.0           # the player can be this much outside the box and still press E
const HAND_REACH := 2.5             # a kid's radius: a kid whose edge touches the box hits it
const HAND_HIT_SPEED := 40.0        # a thrown hand at least this fast flicks it

## Doors with the same Channel (or Close Channel) listen to this lever from
## any room in the tower. Leave empty to only link doors by their trigger paths.
@export var channel := ""
## Doors to show the first time it's flicked: the camera cuts to each in turn (in this
## order) and watches it shut or open, then cuts back to Dad (see DoorReveal).
@export var reveal_doors: Array[NodePath] = []
## Once flicked, it stays flicked when the room resets (the player dying or restarting),
## so its doors stay as it left them and its turrets stay off.
@export var stays_flicked := false

var is_flipped := false
var player: CharacterBody2D

@onready var handle: Node2D = $HandlePivot
@onready var base: Sprite2D = $Base   # frame 0: its light red (not pulled), frame 1: green (pulled)
@onready var off_angle := handle.rotation


func _ready() -> void:
	add_to_group("puzzle_triggers")
	if not Engine.is_editor_hint():
		add_to_group("interactable")   # InteractPrompt shows an E over it (scripts/ui/interact_prompt.gd)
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
	if _player_pressed_e():
		flip()
		return
	var hand := _hand_hitting()
	if hand:
		flip()
		KidQuip.maybe_say(hand, "lever")


func is_on() -> bool:
	return is_flipped


func flip() -> void:
	if is_flipped:
		return
	is_flipped = true
	var tween := create_tween()
	tween.tween_property(handle, "rotation", -off_angle, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	base.frame = 1
	Sfx.play(self, "lever")
	if not reveal_doors.is_empty():
		DoorReveal.start(self, reveal_doors)   # before anything hears it: holds the doors for the camera
	flipped.emit()


func reset() -> void:
	if stays_flicked and is_flipped:
		return
	is_flipped = false
	handle.rotation = off_angle
	base.frame = 0


# The drawn lever's box in the world; it turns with the lever (some are mounted on walls).
func _hit_box() -> Rect2:
	return global_transform * Rect2(HIT_OFFSET - HIT_SIZE / 2.0, HIT_SIZE)


## Would E flick it right now? It's still up and `by` (Dad) is alive and next to it. (Any up
## lever can be flicked: there's no "nothing to switch" check.) InteractPrompt asks this too.
func can_interact(by: Node2D) -> bool:
	if is_flipped or by == null or DeathEffect.is_dying(by):
		return false
	return _hit_box().grow(PLAYER_REACH).has_point(by.global_position)


## Where InteractPrompt's E goes (the key cap's bottom middle): just above the drawn lever.
func prompt_position() -> Vector2:
	var box := _hit_box()
	return Vector2(box.get_center().x, box.position.y - 2.0)


func _player_pressed_e() -> bool:
	return can_interact(player) and Input.is_action_just_pressed("interact")


# A thrown kid hitting the lever hard enough to flick it (or null).
func _hand_hitting() -> Hand:
	for hand: Hand in get_tree().get_nodes_in_group("thrown_hands"):
		if hand.is_going_home():
			continue
		if hand.linear_velocity.length() < HAND_HIT_SPEED:
			continue
		if _hit_box().grow(HAND_REACH).has_point(hand.global_position):
			return hand
	return null


func _my_room() -> Room:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	return node as Room
