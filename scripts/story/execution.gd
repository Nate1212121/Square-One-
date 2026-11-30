class_name Execution
extends Node2D
# Execution cutscene (time ran out): guards on the left shoot the square slime, one on the
# right stabs it, it collapses, "back to square one." and the game restarts. Any key skips.

const GAME_SCENE := "res://scenes/game.tscn"
const CAPTION := "back to square one."
const SHOOTING_TIME := 3.2          # seconds of shooting and stabbing
const SHOT_GAP_MIN := 0.08          # random time between shots
const SHOT_GAP_MAX := 0.2
const STAB_GAP := 0.32
const GREEN := Color(0.45, 0.86, 0.33)

const GUN := preload("res://assets/TEMP/sprites/gun.png")
const KNIFE := preload("res://assets/TEMP/sprites/knife.png")
const FLASH := preload("res://assets/TEMP/sprites/muzzle_flash.png")
const GUN_SOUND := preload("res://assets/sound effects/gunshot.wav")
const STAB_SOUND := preload("res://assets/sound effects/stab.wav")
const HURT_SOUND := preload("res://assets/sound effects/playerhurt.wav")

# Gunners on the left (the third one stands on the first one's head)
const GUNNER_SPOTS := [Vector2(-60, -6), Vector2(-38, -6), Vector2(-60, -22)]
const KNIFER_SPOT := Vector2(27, -6)

@onready var slime: Sprite2D = $Slime
@onready var hands: Array[Sprite2D] = [$LeftHand, $RightHand]
@onready var screen: CaptionScreen = $CaptionScreen

var guns: Array[Sprite2D] = []
var gun_home_x: Array[float] = []   # where each gun rests (it kicks back when it fires)
var knifer: Node2D
var knifer_home_x := 0.0
var _done := false
var _skippable := false


func _ready() -> void:
	Engine.time_scale = 1.0
	_add_guards()
	_play_story()


func _unhandled_input(event: InputEvent) -> void:
	if _skippable and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton):
		_restart()


func _add_guards() -> void:
	for spot in GUNNER_SPOTS:
		var gunner := CutsceneTools.guard_puppet()
		gunner.position = spot
		$Guards.add_child(gunner)
		var gun := Sprite2D.new()
		gun.texture = GUN
		gun.position = spot + Vector2(11, 0)
		gun.rotation = 0.9   # pointing at the floor until they raise them
		$Guards.add_child(gun)
		guns.append(gun)
		gun_home_x.append(gun.position.x)
	knifer = CutsceneTools.guard_puppet()
	knifer.position = KNIFER_SPOT
	$Guards.add_child(knifer)
	knifer.scale.x = -1   # facing left, at the slime
	knifer_home_x = knifer.position.x
	var knife := Sprite2D.new()
	knife.texture = KNIFE
	knife.position = Vector2(12, 2)   # held in the front fist
	knifer.add_child(knife)


func _play_story() -> void:
	# Fade in on the slime, surrounded
	screen.fade_in(0.5)
	await _wait(0.8)
	_skippable = true
	_raise_guns()
	await _wait(0.45)
	await _shoot_and_stab()
	if _done:
		return
	# Silence... then it collapses
	await _wait(0.6)
	_collapse()
	await _wait(1.0)
	_restart()


func _raise_guns() -> void:
	for gun in guns:
		create_tween().tween_property(gun, "rotation", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shoot_and_stab() -> void:
	var next_shot := 0.0
	var next_stab := 0.15
	var clock := 0.0
	while clock < SHOOTING_TIME and not _done:
		if clock >= next_shot:
			_shoot(randi() % guns.size())
			next_shot = clock + randf_range(SHOT_GAP_MIN, SHOT_GAP_MAX)
		if clock >= next_stab:
			_stab()
			next_stab = clock + STAB_GAP
		await get_tree().process_frame
		clock += get_process_delta_time()


func _collapse() -> void:
	var fall := create_tween().set_parallel()
	fall.tween_property(slime, "scale", Vector2(1.7, 0.25), 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	fall.tween_property(slime, "position:y", -1.5, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	fall.tween_property(slime, "modulate", GREEN.darkened(0.45), 0.35)
	for hand in hands:
		fall.tween_property(hand, "position:y", -2.5, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _restart() -> void:
	if _done:
		return
	_done = true
	await screen.fade_out(0.6).finished
	await screen.type_caption(CAPTION, CAPTION.length() * 0.05).finished
	await _wait(1.4)
	get_tree().change_scene_to_file(GAME_SCENE)


func _shoot(i: int) -> void:
	var gun := guns[i]
	var muzzle := gun.global_position + Vector2(5, -2).rotated(gun.global_rotation)
	CutsceneTools.play_sound(self, GUN_SOUND, randf_range(0.85, 1.15), -4.0)
	# Kick back
	gun.position.x = gun_home_x[i] - 2.0
	gun.create_tween().tween_property(gun, "position:x", gun_home_x[i], 0.08)
	# Muzzle flash
	var flash := Sprite2D.new()
	flash.texture = FLASH
	flash.position = muzzle + Vector2(2, 0)
	flash.z_index = 5
	add_child(flash)
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)
	# The bullet
	var bullet := Line2D.new()
	bullet.points = PackedVector2Array([Vector2(-3, 0), Vector2.ZERO])
	bullet.width = 1.0
	bullet.default_color = Color(1.0, 0.9, 0.5)
	bullet.position = muzzle
	add_child(bullet)
	var hit := slime.position + Vector2(-5, randf_range(-9, -2))
	var fly := bullet.create_tween()
	fly.tween_property(bullet, "position", hit, 0.05)
	fly.tween_callback(bullet.queue_free)
	fly.tween_callback(_hit.bind(hit, 1.0))


func _stab() -> void:
	var tween := knifer.create_tween()
	tween.tween_property(knifer, "position:x", knifer_home_x - 7.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_knife_hits)
	tween.tween_property(knifer, "position:x", knifer_home_x, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _knife_hits() -> void:
	CutsceneTools.play_sound(self, STAB_SOUND, randf_range(0.9, 1.15), -2.0)
	_hit(slime.position + Vector2(5, randf_range(-7, -3)), -1.0)


# The slime gets hit at `at`, pushed in direction `dir` (1 = right, -1 = left).
func _hit(at: Vector2, dir: float) -> void:
	if _done:
		return
	if randf() < 0.25:
		CutsceneTools.play_sound(self, HURT_SOUND, randf_range(0.9, 1.3), -6.0)
	slime.modulate = Color(4, 4, 4)
	slime.position.x = dir * 1.5
	slime.scale = Vector2(randf_range(0.85, 1.15), randf_range(0.85, 1.15))
	var recover := slime.create_tween().set_parallel()
	recover.tween_property(slime, "modulate", GREEN, 0.08)
	recover.tween_property(slime, "position:x", 0.0, 0.1)
	recover.tween_property(slime, "scale", Vector2.ONE, 0.12)
	for i in 3:
		_spray_drop(at, dir)


# A drop of slime sprays out the other side.
func _spray_drop(at: Vector2, dir: float) -> void:
	var drop := Polygon2D.new()
	drop.polygon = PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	drop.color = GREEN
	drop.position = at
	add_child(drop)
	var velocity := Vector2(dir * randf_range(30, 90), randf_range(-80, -20))
	var tween := drop.create_tween()
	tween.tween_method(_move_drop.bind(drop, at, velocity), 0.0, 0.45, 0.45)
	tween.tween_callback(drop.queue_free)


func _move_drop(t: float, drop: Polygon2D, start: Vector2, velocity: Vector2) -> void:
	drop.position = start + velocity * t + Vector2(0, 260) * t * t


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
