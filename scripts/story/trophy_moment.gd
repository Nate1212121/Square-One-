class_name TrophyMoment
extends Node
# The old, all-code version of the trophy cutscene: the story director plays it for a trophy
# with no RoomCutscene watching it. The keyframed one is in scenes/rooms/penthouse/trophy_room.tscn.
#
# Dad takes his trophy back. The camera closes in, the
# trophy rises off its pedestal and Dad holds it up over his head in a burst of light:
# "world's best dad." Then the building wakes up: a cut outside to the tower, where the alarm
# light on the roof flares and the guards march in (AlarmCutaway). Back inside, the room
# flashes red, shutters slam down over the windows, the camera pulls back out, and Dad tucks
# the trophy away.

const ZOOM := Vector2(2.4, 2.4)
const CAPTION := "world's best dad."
const LIFT_SOUND := preload("res://assets/sound effects/spring.wav")
const CRASH_SOUND := preload("res://assets/sound effects/crash.wav")
const BANG_SOUND := preload("res://assets/sound effects/bang.wav")
const ALARM_RED := Color(0.81, 0.34, 0.24)

var cutaway: AlarmCutaway


func _ready() -> void:
	cutaway = AlarmCutaway.new()
	add_child(cutaway)


# Plays the whole moment; await it. caption: a big label on the HUD; flash: a full-screen rect.
func play(trophy: Node2D, player: CharacterBody2D, caption: Label, flash: ColorRect) -> void:
	var sprite := trophy.get_node_or_null("Sprite") as Node2D
	var shine := trophy.get_node_or_null("Shine") as Node2D
	var cam := get_viewport().get_camera_2d()
	var old_target: Node2D = null
	var old_zoom := Vector2.ONE
	var look := Node2D.new()
	player.get_parent().add_child(look)
	look.global_position = player.global_position.lerp(trophy.global_position, 0.5) + Vector2(0, -30)
	if cam:
		old_zoom = cam.zoom
		if "target" in cam:
			old_target = cam.target
			cam.target = look

	# 1. Everything goes quiet and the camera closes in on Dad and the trophy
	if cam:
		create_tween().tween_property(cam, "zoom", ZOOM, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(1.0)

	# 2. The trophy rises off its pedestal and Dad holds it up over his head
	var held := player.global_position + Vector2(0, -8)   # the trophy's base, just above Dad's head
	if sprite:
		CutsceneTools.play_sound(self, LIFT_SOUND, 1.4, -6.0)
		var lift := create_tween()
		lift.tween_property(sprite, "global_position", sprite.global_position + Vector2(0, -10), 0.3) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		lift.tween_property(sprite, "global_position", held, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await lift.finished
	_squash(player)
	if shine:
		shine.global_position = held + Vector2(0, -20)
		shine.scale = Vector2.ZERO
		shine.show()
		var burst := create_tween()
		burst.tween_property(shine, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var spin := shine.create_tween().set_loops()
		spin.tween_property(shine, "rotation", TAU / 8.0, 1.2).as_relative()
	Sfx.play(self, "trophy_chime")   # a two-note ding (sound_bank.gd)
	await _wait(0.12)
	caption.text = CAPTION
	caption.visible_ratio = 0.0
	caption.show()
	create_tween().tween_property(caption, "visible_ratio", 1.0, CAPTION.length() * 0.06)
	await _wait(2.2)

	# 3. Outside: the alarm on the roof, the guards marching in (short after the first time)
	caption.hide()
	if shine:
		shine.hide()
	await cutaway.play(StoryDirector.warned)

	# 4. Back inside: red light, shutters down, the camera pulls back out
	CutsceneTools.play_sound(self, CRASH_SOUND, 0.8)
	CutsceneTools.play_sound(self, BANG_SOUND, 0.7)
	CutsceneTools.shake_camera(self, 6.0)
	var white := flash.color
	flash.color = Color(ALARM_RED, 0.0)
	flash.show()
	var shutters := get_tree().get_nodes_in_group("lockdown")
	for i in shutters.size():
		shutters[i].slam(0.15 + i * 0.18)
	if cam:
		var back := create_tween()
		back.tween_property(cam, "zoom", old_zoom, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if sprite:   # Dad tucks the trophy away
		var tuck := create_tween().set_parallel()
		tuck.tween_property(sprite, "global_position", player.global_position, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tuck.tween_property(sprite, "scale", Vector2(0.2, 0.2), 0.35)
		tuck.chain().tween_callback(sprite.hide)
	for pulse in 3:
		var red := flash.create_tween()
		red.tween_property(flash, "color:a", 0.45, 0.1)
		red.tween_property(flash, "color:a", 0.0, 0.35)
		if pulse > 0:
			CutsceneTools.shake_camera(self, 2.5)
		await red.finished
	flash.hide()
	flash.color = white
	if cam and "target" in cam:
		cam.target = old_target if old_target else player
	look.queue_free()
	await _wait(0.3)


# (The tween is ours: Dad is frozen for the cutscene, so his own tweens wouldn't run.)
func _squash(player: Node2D) -> void:
	var squash := create_tween()
	squash.tween_property(player, "scale", Vector2(1.25, 0.8), 0.08)
	squash.tween_property(player, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Waits in real time, even if the game is slowed down.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
