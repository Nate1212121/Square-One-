@tool
class_name HintSign
extends TutorialSign
# A puzzle hint on a tutorial sign's panel (2026-12-04, the user: "a sign that fades in like the
# ghost mechanic that gives a prescribed hint to the player if they can't [solve] a puzzle").
# It works like TrickGhost: hidden until Dad has spent Appear After seconds in this sign's room
# (he looks stuck), then it fades in. Once it has shown, it fades out when he leaves the room and
# straight back in when he returns.
# Drop scenes/tutorial/hint_sign.tscn into a room and type the hint into Text. [E], [SPACE],
# [LMB]... become key caps, same as TutorialSign. Position = the middle of the panel's BOTTOM edge.
# Show Distance (under Tutorial Sign): 0 = anywhere in the room. Set it higher and Dad also has to
# be that close to the sign, both for the clock to run and for the sign to show.

@export var text_color := Color(1.0, 0.86, 0.45):   # yellow, so hints read apart from the tutorial signs
	set(value):
		text_color = value
		_build()

@export_group("When It Shows")
@export var appear_after := 30.0  # seconds Dad has to spend in this room before the hint fades in (0 = right away)
@export var fade_time := 0.6      # seconds to fade fully in or out

var _room: Room
var _room_looked_up := false
var _stuck_time := 0.0   # seconds Dad has spent here so far
var _revealed := false   # appear_after has passed: from now on it only depends on where Dad is


func _init() -> void:
	show_distance = 0.0   # a hint covers the whole room unless you say otherwise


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


# Is Dad in this sign's room (and within show_distance, if that's set)?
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
