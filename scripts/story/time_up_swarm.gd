class_name TimeUpSwarm
extends Node

signal caught

const SWARM_SIZE := 26
const CRASH_SOUND := preload("res://assets/sound effects/crash.wav")


func play(room: Node2D, player: CharacterBody2D) -> void:
	var world: Node2D = player.get_parent()
	var rect: Rect2 = room.get_world_rect()
	var hatch_at := Vector2(CutsceneTools.hatch_x(room), rect.end.y - 8.0)

	_burst_hatches(room)
	CutsceneTools.throw_debris(world, hatch_at, 22.0, 55)
	CutsceneTools.play_sound(self, CRASH_SOUND, 1.0)
	CutsceneTools.shake_camera(self, 7.0)
	await _wait(0.35)

	var target := player.global_position
	for i in SWARM_SIZE:
		_send_guard(world, hatch_at, target, i == 0)
		await _wait(0.05)


func _burst_hatches(room: Node2D) -> void:
	for hatch in CutsceneTools.hatches_under(room):
		hatch.hide()
		hatch.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in hatch.find_children("*", "CollisionShape2D", true, false):
			shape.set_deferred("disabled", true)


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


func _move_on_curve(t: float, guard: Node2D, from: Vector2, middle: Vector2, to: Vector2) -> void:
	guard.global_position = from.lerp(middle, t).lerp(middle.lerp(to, t), t)
	guard.rotation = t * TAU * 1.5


func _guard_landed(guard: Node2D) -> void:
	guard.rotation = 0.0
	Sfx.play(self, "pile_thud", 1.15)
	CutsceneTools.shake_camera(self, 2.0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
