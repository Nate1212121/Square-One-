class_name TimeUpSwarm
extends Node
# Time's up: the hatch under the player bursts and the guards fly straight at the
# player (through walls). Emits `caught` when the first one gets there.

signal caught

const SWARM_SIZE := 26
const CRASH_SOUND := preload("res://assets/sound effects/crash.wav")
const BANG_SOUND := preload("res://assets/sound effects/bang.wav")


# Plays the swarm; await it if you need to know when the last guard has set off.
func play(room: Node2D, player: CharacterBody2D) -> void:
	var world: Node2D = player.get_parent()
	var rect: Rect2 = room.get_world_rect()
	var hatch_at := Vector2(CutsceneTools.hatch_x(room), rect.end.y - 8.0)

	# 1. The hatch below bursts
	_burst_hatches(room)
	CutsceneTools.throw_debris(world, hatch_at, 22.0, 55)
	CutsceneTools.play_sound(self, CRASH_SOUND, 1.0)
	CutsceneTools.shake_camera(self, 7.0)
	await _wait(0.35)

	# 2. The guards fly at the player, one every 0.05 s
	var target := player.global_position
	for i in SWARM_SIZE:
		_send_guard(world, hatch_at, target, i == 0)
		await _wait(0.05)


# Hides the hatch under the player and turns off its collisions.
func _burst_hatches(room: Node2D) -> void:
	for hatch in CutsceneTools.hatches_under(room):
		hatch.hide()
		hatch.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in hatch.find_children("*", "CollisionShape2D", true, false):
			shape.set_deferred("disabled", true)


# One guard flies on a curve from the hatch to the player, speeding up and spinning.
func _send_guard(world: Node2D, hatch_at: Vector2, target: Vector2, is_first: bool) -> void:
	var from := hatch_at + Vector2(randf_range(-28, 28), randf_range(6, 60))
	var guard := CutsceneTools.guard_puppet()
	guard.z_index = 60
	world.add_child(guard)
	guard.global_position = from
	var bend := Vector2(randf_range(-90, 90), randf_range(-40, 20))
	var landing := target + Vector2(randf_range(-9, 9), randf_range(-9, 7))
	var middle := (from + landing) / 2.0 + bend
	var time := randf_range(0.55, 0.85) * clampf(from.distance_to(target) / 150.0, 0.6, 1.6)

	var tween := guard.create_tween()
	tween.tween_method(_move_on_curve.bind(guard, from, middle, landing), 0.0, 1.0, time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_guard_landed.bind(guard))
	if is_first:
		tween.tween_callback(caught.emit)


# Position on a curve (a quadratic bezier) at t = 0..1, with 1.5 spins on the way.
func _move_on_curve(t: float, guard: Node2D, from: Vector2, middle: Vector2, to: Vector2) -> void:
	guard.global_position = from.lerp(middle, t).lerp(middle.lerp(to, t), t)
	guard.rotation = t * TAU * 1.5


func _guard_landed(guard: Node2D) -> void:
	guard.rotation = 0.0
	CutsceneTools.play_sound(self, BANG_SOUND, randf_range(1.2, 1.5))
	CutsceneTools.shake_camera(self, 2.0)


# Waits in real time, even if the game is slowed down.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
