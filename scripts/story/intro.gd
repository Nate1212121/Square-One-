class_name Intro
extends Node2D
# Story intro (after Play on the title screen). Since 2026-12-04 it only sets the scene: the
# World's Best Dad ceremony is the award hall's (scenes/rooms/award_hall/award_room.tscn), which
# comes after the tutorial, so nothing here shows the contest, the spotlight or the theft.
#  1. Night. Up from black on the top of the Council's tower, its sign lit against the sky, then
#     down past the dark floors to the lobby, the trophy glinting in its case.
#  2. Dad's car (Dad and his two kids in the windows) pulls up, the barrier lifts, and it rolls
#     down the ramp into the garage under the lobby, the camera closing in on it.
# Shot like a film: black bars top and bottom, the captions in the bottom bar (one line each:
# PIXY at 20 px in 384 px). Any key skips (it says so in the top bar). About 8.5 s.

const GAME_SCENE := "res://scenes/game.tscn"
const LINES := [
	"the council's tower.",
	"it's world's best dad night.",
	"dad's on his way."]

const SCREEN := Vector2(400, 225)
const BAR_H := 16.0              # the black bars at the top and bottom (the captions go in the bottom one)

# --- the tower
const CAM_BOTTOM_Y := 421.0      # the camera's y at the end of the pan: the lobby, the street and the garage
const PAN_TIME := 2.4
const GARAGE_LOOK := Vector2(196, 466)  # the camera closes in here as the car rolls into the garage...
const GARAGE_ZOOM := 2.0                # ...this close (a whole number, so the pixels stay even)
const STREET_Y := 470.0
const RAMP_TOP := Vector2(56, 470)     # the ramp down to the garage, from the barrier...
const RAMP_FOOT := Vector2(130, 512)   # ...to the garage floor
const WHEEL_GAP := 15.0          # each wheel is this far from the car's middle
const STOP_X := 26.0             # the car waits here for the barrier
const PARK_X := 196.0            # and parks here, under the lobby
const GUARD_WALK := Vector2(150, 206)  # the lobby guard walks between these x's

const BARRIER_SOUND := preload("res://assets/sound effects/trapdoor.wav")

@onready var cam: Camera2D = $Camera2D
@onready var car: Sprite2D = $Car
@onready var arm: Node2D = $BarrierArm
@onready var glint: Sprite2D = $Lobby/Glint
@onready var caption: Label = $Overlay/Screen/Caption
@onready var black: ColorRect = $Overlay/Screen/Black

var guard: Node2D
var _done := false


func _ready() -> void:
	Engine.time_scale = 1.0
	guard = CutsceneTools.guard_puppet()
	guard.position = Vector2(GUARD_WALK.x, STREET_Y - 7.0)
	$Lobby.add_child(guard)
	_guard_paces()
	_build_letterbox()
	_play_story()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_start_game()


func _play_story() -> void:
	await _open()
	await _down_the_tower()
	await _the_trophy()
	await _dad_pulls_up()
	await _into_the_garage()
	_start_game()


# Black bars top and bottom, the caption in the bottom one, "any key: skip" in the top one.
func _build_letterbox() -> void:
	var screen := $Overlay/Screen as Control
	for y in [0.0, SCREEN.y - BAR_H]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.position = Vector2(0, y)
		bar.size = Vector2(SCREEN.x, BAR_H)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(bar)
		screen.move_child(bar, 0)
	# (PIXY's 20 px line is 21 px tall, so the label grows down past the 16 px bar: its letters have
	# no descenders, so lift it to sit them in the bar instead of off the bottom of the screen)
	caption.position = Vector2(8, SCREEN.y - BAR_H - 5)
	caption.size = Vector2(SCREEN.x - 16, BAR_H)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	screen.move_child(caption, -1)
	screen.move_child(black, -1)     # (fades cover everything)
	var skip := Label.new()
	skip.text = "any key: skip"
	skip.add_theme_font_size_override("font_size", 10)
	skip.modulate = Color(1, 1, 1, 0.45)
	skip.autowrap_mode = TextServer.AUTOWRAP_OFF
	skip.position = Vector2(SCREEN.x - 156, 0)
	skip.size = Vector2(150, BAR_H)
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	screen.add_child(skip)
	screen.move_child(skip, black.get_index())


# --- the tower ----------------------------------------------------------------------

# Up from black on the top of the tower: the Council's sign against the night sky.
func _open() -> void:
	create_tween().tween_property(black, "color:a", 0.0, 0.6)
	await _wait(0.2)
	_say(LINES[0])
	await _wait(0.7)


# Down past the Council's dark floors to the lobby.
func _down_the_tower() -> void:
	var pan := create_tween()
	pan.tween_property(cam, "position:y", CAM_BOTTOM_Y, PAN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(1.1)
	_say(LINES[1])
	await pan.finished


# The lobby: the trophy in its case, catching the light.
func _the_trophy() -> void:
	_glint()
	await _wait(0.3)


func _glint() -> void:
	Sfx.play(self, "glint")
	glint.show()
	glint.frame = 0
	var tween := create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(func(): glint.frame = 1)
	tween.tween_interval(0.12)
	tween.tween_callback(func(): glint.frame = 0)
	tween.tween_interval(0.08)
	tween.tween_callback(glint.hide)


# Dad's car comes along the street and stops at the barrier, and the barrier lifts.
func _dad_pulls_up() -> void:
	var drive := create_tween()
	drive.tween_method(_place_car, car.position.x, STOP_X, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bob_car(1.1)
	await drive.finished
	await _wait(0.4)
	_say(LINES[2])
	CutsceneTools.play_sound(self, BARRIER_SOUND, 1.6, -6.0)
	var lift := create_tween()
	lift.tween_property(arm, "rotation", -1.4, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.4)


# Down the ramp and into the garage under the lobby.
func _into_the_garage() -> void:
	var drive := create_tween()
	drive.tween_method(_place_car, STOP_X, PARK_X, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_car(1.8)
	var close := create_tween().set_parallel()   # the camera follows him down, closing in
	close.tween_property(cam, "position", GARAGE_LOOK, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	close.tween_property(cam, "zoom", Vector2(GARAGE_ZOOM, GARAGE_ZOOM), 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await drive.finished
	await _wait(0.6)


# The car at x, its wheels on the street, the ramp or the garage floor.
func _place_car(x: float) -> void:
	var back := _ground_y(x - WHEEL_GAP)
	var front := _ground_y(x + WHEEL_GAP)
	car.position = Vector2(x, (back + front) / 2.0)
	car.rotation = atan2(front - back, WHEEL_GAP * 2.0)


func _ground_y(x: float) -> float:
	if x <= RAMP_TOP.x:
		return STREET_Y
	if x >= RAMP_FOOT.x:
		return RAMP_FOOT.y
	return lerpf(RAMP_TOP.y, RAMP_FOOT.y, (x - RAMP_TOP.x) / (RAMP_FOOT.x - RAMP_TOP.x))


# An old car: it bounces a little on its springs while it drives.
func _bob_car(seconds: float) -> void:
	var sprite_y := car.offset.y
	var tween := create_tween()
	var bumps := int(seconds / 0.24)
	for i in bumps:
		tween.tween_property(car, "offset:y", sprite_y - 1.0, 0.12)
		tween.tween_property(car, "offset:y", sprite_y, 0.12)


# The guard walks up and down the lobby, by the trophy.
func _guard_paces() -> void:
	var tween := guard.create_tween().set_loops()
	tween.tween_callback(func(): guard.scale.x = 1)
	tween.tween_property(guard, "position:x", GUARD_WALK.y, 2.4)
	tween.tween_interval(0.8)
	tween.tween_callback(func(): guard.scale.x = -1)
	tween.tween_property(guard, "position:x", GUARD_WALK.x, 2.4)
	tween.tween_interval(0.8)


# --- helpers ---------------------------------------------------------------------------

func _start_game() -> void:
	if _done:
		return
	_done = true
	var fade := create_tween()
	fade.tween_property(black, "color:a", 1.0, 0.6)
	await fade.finished
	get_tree().change_scene_to_file(GAME_SCENE)


# Types out a line in the bottom bar.
func _say(line: String) -> void:
	caption.text = line
	caption.visible_ratio = 0.0
	create_tween().tween_property(caption, "visible_ratio", 1.0, line.length() * 0.04)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
