class_name Execution
extends Node2D
# Caught (time ran out): Dad stands in the Council's security office, his trophy inside him (he
# gulped it down in the steal), guards on both sides. They pile on him one after another, the
# trophy is squeezed out of him and pops out of the heap, and the guard on top catches it. "back to square one." and the game restarts.
# Holding Space skips it (after the first moment): HoldToSkip, in the bottom-right corner.

const GAME_SCENE := "res://scenes/game.tscn"
const CAPTION := "back to square one."

const LEFT_XS := [-84.0, -68.0, -52.0]      # the guards standing round Dad
const RIGHT_XS := [52.0, 68.0, 84.0]
const GUARD_Y := -7.0                        # a standing guard's middle
# The heap on Dad, in the order the guards land: three across, two on them, one on top
const HEAP := [Vector2(-13, -12), Vector2(13, -12), Vector2(0, -13),
	Vector2(-7, -25), Vector2(7, -25), Vector2(0, -37)]
const HEAP_TILT := [-0.2, 0.25, 0.0, -0.12, 0.15, 0.0]
const LEAP_TIME := 0.32
const LEAP_GAP := 0.2
const TROPHY_APEX := Vector2(10, -78)

const LEAP_SOUND := preload("res://assets/sound effects/jump.wav")
const HURT_SOUND := preload("res://assets/sound effects/playerhurt.wav")
const CATCH_SOUND := preload("res://assets/sound effects/button.wav")
const HOLD_TO_SKIP := preload("res://scripts/ui/hold_to_skip.gd")

@onready var dad: Sprite2D = $Slime
@onready var kids: Array[Sprite2D] = [$LeftHand, $RightHand]
@onready var trophy: Sprite2D = $Trophy
@onready var screen: CaptionScreen = $CaptionScreen

var guards: Array[Node2D] = []   # in the order they jump
var _landed := 0
var _done := false
var _skip_prompt: HOLD_TO_SKIP


func _ready() -> void:
	Engine.time_scale = 1.0
	# His trophy is inside him (he gulped it down in the steal): the first guard to land squeezes it out.
	trophy.position = Vector2(0, -6)   # (his middle)
	trophy.scale = Vector2.ZERO
	_add_guards()
	_skip_prompt = HOLD_TO_SKIP.new()
	add_child(_skip_prompt)
	_skip_prompt.skipped.connect(_restart)
	_play_story()


# Left and right in turn, so the heap builds from both sides.
func _add_guards() -> void:
	for i in 3:
		guards.append(_add_guard(LEFT_XS[2 - i], 1))
		guards.append(_add_guard(RIGHT_XS[i], -1))


func _add_guard(x: float, facing: int) -> Node2D:
	var guard := CutsceneTools.guard_puppet()
	guard.position = Vector2(x, GUARD_Y)
	guard.scale.x = facing
	$Guards.add_child(guard)
	return guard


func _play_story() -> void:
	screen.fade_in(0.5)
	await _wait(0.7)
	_skip_prompt.open()   # (skippable from here)
	await _dad_trembles()
	if _done:
		return
	await _guards_close_in()
	if _done:
		return
	await _pile_on()
	if _done:
		return
	await _wait(1.2)
	_restart()


func _dad_trembles() -> void:
	var shake := create_tween()
	for i in 5:
		shake.tween_property(dad, "position:x", 1.0, 0.05)
		shake.tween_property(dad, "position:x", -1.0, 0.05)
	shake.tween_property(dad, "position:x", 0.0, 0.05)
	for guard in guards:
		var glare := guard.create_tween()
		glare.tween_property(guard, "scale:y", 0.85, 0.12)
		glare.tween_property(guard, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await shake.finished
	await _wait(0.3)


func _guards_close_in() -> void:
	var step := create_tween().set_parallel()
	for guard in guards:
		step.tween_property(guard, "position:x", guard.position.x + 8.0 * guard.scale.x, 0.4)
	await step.finished
	await _wait(0.25)


# One after another they dive onto Dad.
func _pile_on() -> void:
	for i in guards.size():
		if _done:
			return   # (skipped: no more leaps under the caption)
		_leap(guards[i], i)
		await _wait(LEAP_GAP)
	while _landed < guards.size() and not _done:
		await get_tree().process_frame
	await _catch_the_trophy()


func _leap(guard: Node2D, i: int) -> void:
	CutsceneTools.play_sound(self, LEAP_SOUND, randf_range(1.0, 1.3), -8.0)
	var from := guard.position
	var to: Vector2 = HEAP[i]
	var peak := Vector2((from.x + to.x) / 2.0, minf(from.y, to.y) - 26.0)
	guard.z_index = i
	var tween := guard.create_tween()
	tween.tween_method(_move_on_arc.bind(guard, from, peak, to), 0.0, 1.0, LEAP_TIME)
	tween.parallel().tween_property(guard, "rotation", HEAP_TILT[i], LEAP_TIME)
	tween.tween_callback(_guard_lands.bind(i))


func _move_on_arc(t: float, guard: Node2D, from: Vector2, peak: Vector2, to: Vector2) -> void:
	guard.position = from.lerp(peak, t).lerp(peak.lerp(to, t), t)


# Each one that lands squashes Dad flatter. The first squeezes the trophy out of him.
func _guard_lands(i: int) -> void:
	if _done:
		return   # (skipped: no thuds under the caption)
	_landed += 1
	Sfx.play(self, "pile_thud")
	CutsceneTools.shake_camera(self, 2.0 + i * 0.5)
	var flat := minf(_landed / 6.0, 1.0)
	var squash := create_tween().set_parallel()
	squash.tween_property(dad, "scale", Vector2(1.0 + 0.6 * flat, 1.0 - 0.55 * flat), 0.08)
	for k in kids.size():
		var side := -1.0 if k == 0 else 1.0
		squash.tween_property(kids[k], "position", Vector2(side * (9.0 + 8.0 * flat), -4.0 + 2.5 * flat), 0.08)
	if i == 0:
		CutsceneTools.play_sound(self, HURT_SOUND, 1.1, -4.0)
		_trophy_flies()
	if _landed == guards.size():
		_kids_flail()


func _trophy_flies() -> void:
	Sfx.play(self, "trophy_gulp", 1.6)   # (squeezed back up out of him)
	var up := create_tween().set_parallel()
	up.tween_property(trophy, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	up.tween_property(trophy, "position", TROPHY_APEX, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	up.tween_property(trophy, "rotation", TAU * 1.5, 1.1)


# It comes down on the heap and the guard on top grabs it and holds it up.
func _catch_the_trophy() -> void:
	var top: Node2D = guards[guards.size() - 1]
	var hands := top.position + Vector2(0, -11)
	var fall := create_tween().set_parallel()
	fall.tween_property(trophy, "position", hands, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(trophy, "rotation", TAU * 2.0, 0.35)
	await fall.finished
	if _done:
		return
	trophy.rotation = 0.0
	CutsceneTools.play_sound(self, CATCH_SOUND, 1.6, -6.0)
	trophy.reparent(top)
	trophy.scale.x = top.scale.x       # don't mirror it
	for hop in 3:
		var tween := top.create_tween()
		tween.tween_property(top, "position:y", top.position.y - 7.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(top, "position:y", top.position.y, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tween.finished


# Under the heap, the kids wave about.
func _kids_flail() -> void:
	for kid in kids:
		var y := kid.position.y
		var tween := kid.create_tween().set_loops()
		tween.tween_property(kid, "position:y", y - 2.0, 0.09)
		tween.tween_property(kid, "position:y", y, 0.09)


func _restart() -> void:
	if _done:
		return
	_done = true
	_skip_prompt.close()
	await screen.fade_out(0.6).finished
	await screen.type_caption(CAPTION, CAPTION.length() * 0.05).finished
	await _wait(1.4)
	get_tree().change_scene_to_file(GAME_SCENE)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
