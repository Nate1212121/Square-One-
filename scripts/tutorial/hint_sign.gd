@tool
class_name HintSign
extends TutorialSign

@export var text_color := Color(1.0, 0.86, 0.45):
	set(value):
		text_color = value
		_build()

@export_group("When It Shows")
@export var appear_after := 30.0
@export var fade_time := 0.6

var _room: Room
var _room_looked_up := false
var _stuck_time := 0.0
var _revealed := false


func _init() -> void:
	show_distance = 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var here := _player_is_here()
	if here and not _revealed:
		_stuck_time += delta
		_revealed = _stuck_time >= appear_after
	var target := 1.0 if _revealed and here else 0.0
	modulate.a = move_toward(modulate.a, target, delta / maxf(fade_time, 0.01))


func _build() -> void:
	super._build()
	if is_inside_tree() and _label and is_instance_valid(_label):
		_label.add_theme_color_override("default_color", text_color)


func _player_is_here() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
		if _player == null:
			return false
	if not _room_looked_up:
		_room_looked_up = true
		var node := get_parent()
		while node and not node is Room:
			node = node.get_parent()
		_room = node as Room
	var spot := _player.global_position
	if _room and not _room.get_world_rect().has_point(spot):
		return false
	return show_distance <= 0.0 or spot.distance_to(global_position + Vector2(0, -12)) <= show_distance
