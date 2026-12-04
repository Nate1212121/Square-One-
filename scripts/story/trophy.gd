class_name Trophy
extends Node2D
# Dad's trophy (scenes/story/big_trophy.tscn, on its pedestal). Touching it takes it, and
# the chase begins. If a RoomCutscene in the room has it as its trigger, that plays (the
# trophy room: scenes/rooms/penthouse/trophy_room.tscn); if not, the story director plays
# the old built-in moment (scripts/story/trophy_moment.gd). It also works as a trigger for
# piston doors (is_on() is true once it's taken), so the way out unlocks then.
# The node's position is the middle of the trophy's base, on top of its stand.

signal stolen

const DAD_SIZE := Vector2(12, 12)
const GRAB_SOUND := preload("res://assets/sound effects/button.wav")

# Dad touching this box takes it: the art of the trophy and its stand, down to the floor.
# (The small trophy in its glass case: the case is 22 x 40 and its plinth 20 px up.)
@export var touch_size := Vector2(22, 40)
@export var touch_offset := Vector2(-11, -20)   # the box's top-left corner, from the node's position

var taken := false
var player: Node2D

@onready var sprite: Sprite2D = $Sprite


func _ready() -> void:
	add_to_group("trophy")


func is_on() -> bool:
	return taken


func _physics_process(_delta: float) -> void:
	if taken:
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as Node2D
		if player == null:
			return
	var case_box := Rect2(global_position + touch_offset, touch_size)
	var dad := Rect2(player.global_position - DAD_SIZE / 2.0, DAD_SIZE)
	if case_box.intersects(dad):
		_take()


func _take() -> void:
	taken = true
	CutsceneTools.play_sound(self, GRAB_SOUND, 0.8)
	stolen.emit()
	if not get_tree().get_nodes_in_group("story_director").is_empty():
		get_tree().call_group("story_director", "trophy_stolen", self)   # the big moment shows Dad taking it
		return
	if RoomCutscene.for_trigger(get_tree(), self):
		return   # its cutscene plays (it's watching us)
	# No story running (a test scene): it hops up off its stand and vanishes
	var tween := create_tween()
	tween.tween_property(sprite, "position:y", sprite.position.y - 12.0, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.2)
