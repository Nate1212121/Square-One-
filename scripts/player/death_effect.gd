class_name DeathEffect
extends Node

const RING_COLOR := Color("8dcf7f")
const RING_DOTS := 10
const RING_RADIUS := 30.0
const RING_TIME := 0.45
const WIPE_DELAY := 0.3
const WIPE_IN_TIME := 0.3
const WIPE_HOLD_TIME := 0.12
const WIPE_OUT_TIME := 0.35
const SLANT := 0.5
const SLIME_DROPS := 28
const SLIME_DROP_SPEED := 220.0
const Slime := preload("res://scripts/slime/slime_trails.gd")

var player: CharacterBody2D


static func kill(target: CharacterBody2D) -> void:
	if target == null or target.has_meta("dying"):
		return
	target.set_meta("dying", true)
	var fx: Node = DeathEffect.new()
	fx.name = "DeathEffect"
	fx.player = target
	target.get_tree().root.add_child(fx)


static func is_dying(target: Node) -> bool:
	return target != null and target.has_meta("dying")


func _ready() -> void:
	_run()


func _run() -> void:
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	player.set_process(false)
	player.hide()
	_play_death_sound()
	_burst(player.global_position)
	Slime.burst(player, player.global_position, SLIME_DROPS, SLIME_DROP_SPEED)
	await get_tree().create_timer(WIPE_DELAY).timeout

	var screen := get_viewport().get_visible_rect().size
	var slant := screen.y * SLANT
	var band_width := screen.x + slant
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var band := Polygon2D.new()
	band.color = Color.BLACK
	band.polygon = PackedVector2Array([
		Vector2(slant, 0), Vector2(slant + band_width, 0),
		Vector2(band_width, screen.y), Vector2(0, screen.y)])
	band.position.x = -(band_width + slant)
	layer.add_child(band)
	var wipe_in := create_tween()
	wipe_in.tween_property(band, "position:x", -slant, WIPE_IN_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await wipe_in.finished

	if not _respawn():
		return
	await get_tree().create_timer(WIPE_HOLD_TIME).timeout

	var wipe_out := create_tween()
	wipe_out.tween_property(band, "position:x", screen.x, WIPE_OUT_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await wipe_out.finished
	player.set_physics_process(true)
	player.set_process(true)
	player.remove_meta("dying")
	queue_free()


func _play_death_sound() -> void:
	Sfx.play(player, "death")
	Sfx.play(player, "death_crash")


func _burst(at: Vector2) -> void:
	var world := player.get_parent()
	var dot_shape := PackedVector2Array()
	for i in 8:
		dot_shape.append(Vector2.from_angle(TAU * i / 8.0) * 3.0)
	for i in RING_DOTS:
		var dot := Polygon2D.new()
		dot.polygon = dot_shape
		dot.color = RING_COLOR
		dot.global_position = at
		dot.z_index = 50
		world.add_child(dot)
		var dir := Vector2.from_angle(TAU * i / RING_DOTS - PI / 2.0)
		var t := dot.create_tween().set_parallel()
		t.tween_property(dot, "position", dot.position + dir * RING_RADIUS, RING_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(dot, "scale", Vector2(0.3, 0.3), RING_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(dot, "modulate:a", 0.0, RING_TIME * 0.5).set_delay(RING_TIME * 0.5)
		t.chain().tween_callback(dot.queue_free)


func _respawn() -> bool:
	for room in get_tree().get_nodes_in_group("rooms"):
		if not room.get_world_rect().has_point(player.global_position):
			continue
		var spot = null
		var tower := room.get_parent()
		if tower and tower.has_method("respawn_point"):
			spot = tower.respawn_point(room)
		if spot == null:
			var start := room.get_node_or_null("PlayerStart") as Node2D
			if start == null:
				break
			spot = start.global_position
		player.global_position = spot
		player.velocity = Vector2.ZERO
		if "is_ground_pounding" in player:
			player.is_ground_pounding = false
		player.show()
		if room.has_signal("reset"):
			room.emit_signal("reset")
		var cam := get_viewport().get_camera_2d()
		if cam and "has_room" in cam:
			cam.has_room = false
		return true
	player.remove_meta("dying")
	get_tree().reload_current_scene.call_deferred()
	queue_free()
	return false
