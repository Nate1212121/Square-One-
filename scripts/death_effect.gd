extends Node
## Player death, Celeste style:
##   1. the player freezes and vanishes in a ring of blue dots bursting outward,
##   2. a slanted black band slides in from the left and covers the screen,
##   3. while the screen is black, the player goes back to the room's PlayerStart
##      and the room resets (its guards come back),
##   4. the band slides off to the right, revealing the player, who can move again.
##
## Anything that kills the player calls:
##     DeathEffect.kill(player)
## with   const DeathEffect := preload("res://scripts/death_effect.gd")

const RING_COLOR := Color(0.25, 0.65, 1.0)   # the player's blue, a bit brighter
const RING_DOTS := 10
const RING_RADIUS := 30.0      # how far the dots fly (pixels)
const RING_TIME := 0.45        # seconds for the burst
const WIPE_DELAY := 0.3        # seconds after the burst starts before the black slides in
const WIPE_IN_TIME := 0.3      # black slides in until it covers the screen
const WIPE_HOLD_TIME := 0.12   # fully black (the respawn happens here)
const WIPE_OUT_TIME := 0.35    # black slides off, revealing the player
const SLANT := 0.5             # how slanted the band's edges are (0 = straight, 1 = 45 degrees)
const DEATH_SOUND := preload("res://assets/sound effects/crash.wav")
const DEATH_SOUND_VOLUME_DB := 0.0

var player: CharacterBody2D


## Start the death sequence. Does nothing if the player is already dying.
static func kill(target: CharacterBody2D) -> void:
	if target == null or target.has_meta("dying"):
		return
	target.set_meta("dying", true)
	var fx: Node = load("res://scripts/death_effect.gd").new()
	fx.name = "DeathEffect"
	fx.player = target
	target.get_tree().root.add_child(fx)


## True while the player is in the middle of dying (hazards should leave them alone).
static func is_dying(target: Node) -> bool:
	return target != null and target.has_meta("dying")


func _ready() -> void:
	_run()


func _run() -> void:
	# 1. Freeze, vanish, burst
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	player.set_process(false)
	player.hide()
	_play_death_sound()
	_burst(player.global_position)
	await get_tree().create_timer(WIPE_DELAY).timeout

	# 2. Black slides in
	var screen := get_viewport().get_visible_rect().size
	var slant := screen.y * SLANT
	var band_width := screen.x + slant   # just wide enough to cover the whole screen at once
	var layer := CanvasLayer.new()
	layer.layer = 100                    # above everything
	add_child(layer)
	var band := Polygon2D.new()
	band.color = Color.BLACK
	# A parallelogram leaning right: the top edge is shifted right by `slant`
	band.polygon = PackedVector2Array([
		Vector2(slant, 0), Vector2(slant + band_width, 0),
		Vector2(band_width, screen.y), Vector2(0, screen.y)])
	band.position.x = -(band_width + slant)   # fully off the left side
	layer.add_child(band)
	var wipe_in := create_tween()
	wipe_in.tween_property(band, "position:x", -slant, WIPE_IN_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await wipe_in.finished

	# 3. Screen is black: respawn
	if not _respawn():
		return   # not in a room: the whole scene is restarting
	await get_tree().create_timer(WIPE_HOLD_TIME).timeout

	# 4. Black slides off to the right, then the player can move again
	var wipe_out := create_tween()
	wipe_out.tween_property(band, "position:x", screen.x, WIPE_OUT_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await wipe_out.finished
	player.set_physics_process(true)
	player.set_process(true)
	player.remove_meta("dying")
	queue_free()


## Crash sound on death. It lives on the tree root so it keeps playing even if
## this effect ends early or the scene restarts.
func _play_death_sound() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = DEATH_SOUND
	p.volume_db = DEATH_SOUND_VOLUME_DB
	get_tree().root.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## Ring of blue dots flying outward from the spot where the player died.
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


## Back to the PlayerStart of the room the player died in; that room resets.
## Outside every room (or with no PlayerStart), the whole scene restarts.
func _respawn() -> bool:
	for room in get_tree().get_nodes_in_group("rooms"):
		if not room.get_world_rect().has_point(player.global_position):
			continue
		var start := room.get_node_or_null("PlayerStart") as Node2D
		if start == null:
			break
		player.global_position = start.global_position
		player.velocity = Vector2.ZERO
		if "is_ground_pounding" in player:
			player.is_ground_pounding = false
		player.show()
		if room.has_signal("reset"):
			room.emit_signal("reset")
		# Snap the room camera straight to the player instead of sliding there
		var cam := get_viewport().get_camera_2d()
		if cam and "has_room" in cam:
			cam.has_room = false
		return true
	player.remove_meta("dying")
	get_tree().reload_current_scene.call_deferred()
	queue_free()
	return false
