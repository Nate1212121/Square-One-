class_name HatchBangCutscene
extends Node
# The warning cutscene: the camera drops to the room below, where guards jump up and
# bang on the hatch the player just came through. Then the camera goes back up.

const GUARD_COUNT := 5
const BANGS := 4                 # how many times each guard jumps at the hatch
const JUMP_TIME := 0.32          # seconds up (and the same down)
const GUARD_DELAY := 0.13        # each guard starts this much after the one before
const BANG_SOUND := preload("res://assets/sound effects/bang.wav")

var _room: Node2D                # the room the player just climbed into


# Plays the whole cutscene; await it.
func play(room: Node2D, player: CharacterBody2D) -> void:
	_room = room
	var world := player.get_parent()
	var rect: Rect2 = room.get_world_rect()
	var x := CutsceneTools.hatch_x(room)
	var hatch_bottom := rect.end.y + 16.0       # the underside of the hatch, seen from below
	var floor_y := _floor_under(player, Vector2(x, rect.end.y + 20.0), rect.end.y + 200.0)

	# 1. The camera looks at the room below
	var look := Node2D.new()
	world.add_child(look)
	look.global_position = Vector2(x, rect.end.y + 112.0)
	var cam := get_viewport().get_camera_2d()
	var old_target: Node2D = null
	if cam:
		old_target = cam.get("target")
	if cam and "target" in cam:
		cam.target = look
	await _wait(0.6)

	# 2. The guards jump at the hatch
	var guards: Array[Node2D] = []
	for i in GUARD_COUNT:
		var guard_x := x + (i - (GUARD_COUNT - 1) / 2.0) * 12.0
		var guard := _add_guard(world, Vector2(guard_x, floor_y - 6.0))
		guards.append(guard)
		_jump_at_hatch(guard, i * GUARD_DELAY, hatch_bottom + 10.0, floor_y - 6.0)
	await _wait(GUARD_COUNT * GUARD_DELAY + BANGS * JUMP_TIME * 2.0 + 0.3)

	# 3. The camera goes back to the player
	if cam and "target" in cam:
		if old_target:
			cam.target = old_target
		else:
			cam.target = player
	await _wait(0.5)
	for guard in guards:
		guard.queue_free()
	look.queue_free()


func _add_guard(world: Node, at: Vector2) -> Node2D:
	var guard := CutsceneTools.guard_puppet()
	guard.z_index = 40
	world.add_child(guard)
	guard.global_position = at
	return guard


func _jump_at_hatch(guard: Node2D, delay: float, top_y: float, floor_y: float) -> void:
	var tween := guard.create_tween()
	tween.tween_interval(delay)
	for b in BANGS:
		tween.tween_property(guard, "global_position:y", top_y, JUMP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_callback(_thud)
		tween.tween_property(guard, "global_position:y", floor_y, JUMP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# A guard hits the hatch: bang, shake, and the hatch jumps a pixel.
func _thud() -> void:
	CutsceneTools.play_sound(self, BANG_SOUND, randf_range(0.85, 1.1))
	CutsceneTools.shake_camera(self, 3.0)
	for hatch in CutsceneTools.hatches_under(_room):
		if not hatch.has_meta("rest_y"):
			hatch.set_meta("rest_y", hatch.position.y)
		var rest_y: float = hatch.get_meta("rest_y")
		var tween := hatch.create_tween()
		tween.tween_property(hatch, "position:y", rest_y - 1.0, 0.04)
		tween.tween_property(hatch, "position:y", rest_y, 0.08)


# The first floor straight down from `from`, or `fallback` if there's none.
func _floor_under(player: CharacterBody2D, from: Vector2, fallback: float) -> float:
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 220), 1)
	var hit := player.get_world_2d().direct_space_state.intersect_ray(query)
	if hit:
		return hit.position.y
	return fallback


# Waits in real time, even if the game is slowed down.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
