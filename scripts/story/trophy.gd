class_name Trophy
extends Node2D

const DAD_SIZE := Vector2(12, 12)
const GRAB_SOUND := preload("res://assets/sound effects/button.wav")

@export var touch_size := Vector2(22, 40)
@export var touch_offset := Vector2(-11, -20)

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
	if not get_tree().get_nodes_in_group("story_director").is_empty():
		get_tree().call_group("story_director", "trophy_stolen", self)
		return
	if RoomCutscene.for_trigger(get_tree(), self):
		return
	var tween := create_tween()
	tween.tween_property(sprite, "position:y", sprite.position.y - 12.0, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.2)
