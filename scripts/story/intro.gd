class_name Intro
extends Node2D
# Story intro (after Play on the title screen): all the slimes are red guards except one
# green one. They shove it into a hole and slam the hatch. Then the game starts. Any key skips.

const GAME_SCENE := "res://scenes/game.tscn"
const LINES := [
	"all the slimes were red.",
	"except one.",
	"so they threw it in the dungeon.",
	"now it has to climb back up."]
const GUARD_XS := [-84.0, -66.0, -48.0, -30.0]
const HOP_SOUND := preload("res://assets/sound effects/jump.wav")
const BUMP_SOUND := preload("res://assets/sound effects/bang.wav")
const HATCH_SOUND := preload("res://assets/sound effects/trapdoor.wav")

@onready var square: Sprite2D = $Square
@onready var slab: Sprite2D = $HatchSlab
@onready var caption: Label = $Overlay/Screen/Caption
@onready var black: ColorRect = $Overlay/Screen/Black

var guards: Array[Node2D] = []
var _done := false


func _ready() -> void:
	Engine.time_scale = 1.0
	for x in GUARD_XS:
		var guard := CutsceneTools.guard_puppet()
		guard.position = Vector2(x, -6)
		$Guards.add_child(guard)
		guards.append(guard)
	_play_story()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_start_game()


func _play_story() -> void:
	create_tween().tween_property(black, "color:a", 0.0, 0.6)
	await _everyone_hops_along()
	await _they_turn_on_it()
	await _they_shove_it_in_the_hole()
	await _the_hatch_slams_shut()
	_start_game()


func _everyone_hops_along() -> void:
	_say(LINES[0])
	for i in 4:
		for slime in guards + [square]:
			_hop(slime, 6.0, 0.22)
		CutsceneTools.play_sound(self, HOP_SOUND, 1.3, -14.0)
		await _wait(0.6)


# ...except one: they stop, glare at it, and edge closer.
func _they_turn_on_it() -> void:
	_say(LINES[1])
	await _wait(0.5)
	for guard in guards:
		var glare := guard.create_tween()
		glare.tween_property(guard, "scale", Vector2(1.15, 0.85), 0.12)
		glare.tween_property(guard, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.6)
	var edge_closer := create_tween().set_parallel()
	for guard in guards:
		edge_closer.tween_property(guard, "position:x", guard.position.x + 6.0, 0.5)
	await _wait(1.2)


func _they_shove_it_in_the_hole() -> void:
	_say(LINES[2])
	var shove := create_tween().set_parallel()
	for guard in guards:
		shove.tween_property(guard, "position:x", guard.position.x + 10.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await shove.finished
	CutsceneTools.play_sound(self, BUMP_SOUND, 1.4, -4.0)

	var slide := create_tween()
	slide.tween_property(square, "position:x", 64.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slide.parallel().tween_property(square, "rotation", 0.5, 0.55)
	await slide.finished

	square.z_index = -1   # behind the floor while it falls
	var drop := create_tween()
	drop.tween_property(square, "position:y", 60.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.parallel().tween_property(square, "rotation", 2.5, 0.45)
	await _wait(0.6)


# The hatch slams shut and the guards hop on it.
func _the_hatch_slams_shut() -> void:
	CutsceneTools.play_sound(self, HATCH_SOUND, 1.0, 0.0)
	var shut := create_tween()
	shut.tween_property(slab, "position:x", 64.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await shut.finished
	_say(LINES[3])
	for i in 3:
		for guard in guards:
			_hop(guard, 5.0, 0.18)
		await _wait(0.5)
	await _wait(1.2)


func _start_game() -> void:
	if _done:
		return
	_done = true
	var fade := create_tween()
	fade.tween_property(black, "color:a", 1.0, 0.5)
	await fade.finished
	get_tree().change_scene_to_file(GAME_SCENE)


func _hop(slime: Node2D, height: float, time: float) -> void:
	var y := slime.position.y
	var tween := slime.create_tween()
	tween.tween_property(slime, "position:y", y - height, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(slime, "position:y", y, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(slime, "scale", Vector2(1.2, 0.8), 0.05)
	tween.tween_property(slime, "scale", Vector2.ONE, 0.12)


# Types out a line at the top of the screen.
func _say(line: String) -> void:
	caption.text = line
	caption.visible_ratio = 0.0
	create_tween().tween_property(caption, "visible_ratio", 1.0, line.length() * 0.04)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
