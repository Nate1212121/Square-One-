extends Node2D
## Execution cutscene (time ran out): the square slime in a small room, guards on
## the left shooting it again and again, one on the right stabbing it with a knife.
## It collapses, "back to square one.", and the game restarts from the first room.
## Any key skips to the restart.

const THEME := preload("res://assets/ui/pixel_theme.tres")
const TILES := preload("res://assets/tile sets/dungeon_tileset.tres")
const BODY := preload("res://assets/sprites/slime_body.png")
const BABY := preload("res://assets/sprites/slime_baby.png")
const GUARD := preload("res://scenes/guard.tscn")
const GUN := preload("res://assets/sprites/gun.png")
const KNIFE := preload("res://assets/sprites/knife.png")
const FLASH := preload("res://assets/sprites/muzzle_flash.png")
const GREEN := Color(0.45, 0.86, 0.33)

@export var game_scene := "res://scenes/game.tscn"
@export var shooting_time := 3.2       # seconds of shooting and stabbing
@export var shot_gap := Vector2(0.08, 0.2)   # random time between shots (min, max)
@export var stab_gap := 0.32
@export var caption := "back to square one."
@export_group("Sounds")
@export var gun_sound: AudioStream = preload("res://assets/sound effects/gunshot.wav")
@export var stab_sound: AudioStream = preload("res://assets/sound effects/stab.wav")
@export var hurt_sound: AudioStream = preload("res://assets/sound effects/playerhurt.wav")

var player: Sprite2D
var hands: Array[Sprite2D] = []
var gunners: Array[Node2D] = []
var guns: Array[Sprite2D] = []
var knifer: Node2D
var black: ColorRect
var text: Label
var _done := false
var _skippable := false


func _ready() -> void:
	Engine.time_scale = 1.0
	_build()
	_run()


func _unhandled_input(event: InputEvent) -> void:
	if _skippable and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton):
		_restart()


func _run() -> void:
	# Fade in on the slime, surrounded
	var t := create_tween()
	t.tween_property(black, "color:a", 0.0, 0.5)
	await _wait(0.8)
	_skippable = true
	# Guns come up
	for gun in guns:
		create_tween().tween_property(gun, "rotation", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.45)
	# Shoot and stab
	var end := shooting_time
	var next_shot := 0.0
	var next_stab := 0.15
	var clock := 0.0
	while clock < end and not _done:
		if clock >= next_shot:
			_shoot(randi() % gunners.size())
			next_shot = clock + randf_range(shot_gap.x, shot_gap.y)
		if clock >= next_stab:
			_stab()
			next_stab = clock + stab_gap
		await get_tree().process_frame
		clock += get_process_delta_time()
	if _done:
		return
	# Silence... then it collapses
	await _wait(0.6)
	var fall := create_tween().set_parallel()
	fall.tween_property(player, "scale", Vector2(1.7, 0.25), 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	fall.tween_property(player, "position:y", -1.5, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	fall.tween_property(player, "modulate", GREEN.darkened(0.45), 0.35)
	for hand in hands:
		fall.tween_property(hand, "position:y", -2.5, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await _wait(1.0)
	_restart()


func _restart() -> void:
	if _done:
		return
	_done = true
	var t := create_tween()
	t.tween_property(black, "color:a", 1.0, 0.6)
	await t.finished
	text.text = caption
	text.visible_ratio = 0.0
	var type := create_tween()
	type.tween_property(text, "visible_ratio", 1.0, caption.length() * 0.05)
	await type.finished
	await _wait(1.4)
	get_tree().change_scene_to_file(game_scene)


func _shoot(i: int) -> void:
	var gun := guns[i]
	var muzzle := gun.global_position + Vector2(5, -2).rotated(gun.global_rotation)
	_play(gun_sound, randf_range(0.85, 1.15), -4.0)
	# kick back
	var kick := gun.create_tween()
	gun.position.x = gun.get_meta("x") - 2.0
	kick.tween_property(gun, "position:x", gun.get_meta("x"), 0.08)
	# muzzle flash
	var flash := Sprite2D.new()
	flash.texture = FLASH
	flash.position = muzzle + Vector2(2, 0)
	flash.z_index = 5
	add_child(flash)
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)
	# the bullet
	var bullet := Line2D.new()
	bullet.points = PackedVector2Array([Vector2(-3, 0), Vector2.ZERO])
	bullet.width = 1.0
	bullet.default_color = Color(1.0, 0.9, 0.5)
	bullet.position = muzzle
	add_child(bullet)
	var hit := player.position + Vector2(-5, randf_range(-9, -2))
	var fly := bullet.create_tween()
	fly.tween_property(bullet, "position", hit, 0.05)
	fly.tween_callback(bullet.queue_free)
	fly.tween_callback(_hit.bind(hit, 1.0))


func _stab() -> void:
	var home: float = knifer.get_meta("x")
	var t := knifer.create_tween()
	t.tween_property(knifer, "position:x", home - 7.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_play(stab_sound, randf_range(0.9, 1.15), -2.0)
		_hit(player.position + Vector2(5, randf_range(-7, -3)), -1.0))
	t.tween_property(knifer, "position:x", home, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## The slime gets hit at `at`, pushed in direction `dir` (1 = right, -1 = left).
func _hit(at: Vector2, dir: float) -> void:
	if _done:
		return
	if randf() < 0.25:
		_play(hurt_sound, randf_range(0.9, 1.3), -6.0)
	player.modulate = Color(4, 4, 4)
	player.position.x = dir * 1.5
	player.scale = Vector2(randf_range(0.85, 1.15), randf_range(0.85, 1.15))
	var t := player.create_tween().set_parallel()
	t.tween_property(player, "modulate", GREEN, 0.08)
	t.tween_property(player, "position:x", 0.0, 0.1)
	t.tween_property(player, "scale", Vector2.ONE, 0.12)
	# slime drops spray out the other side
	for k in 3:
		var drop := Polygon2D.new()
		drop.polygon = PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		drop.color = GREEN
		drop.position = at
		add_child(drop)
		var v := Vector2(dir * randf_range(30, 90), randf_range(-80, -20))
		var p0 := at
		var d := drop.create_tween()
		d.tween_method(func(k2: float) -> void: drop.position = p0 + v * k2 + Vector2(0, 260) * k2 * k2, 0.0, 0.45, 0.45)
		d.tween_callback(drop.queue_free)


func _build() -> void:
	var cam := Camera2D.new()
	cam.zoom = Vector2(2, 2)
	cam.position = Vector2(0, -26)
	add_child(cam)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.086, 0.15)
	bg.position = Vector2(-200, -150)
	bg.size = Vector2(400, 300)
	bg.z_index = -10
	add_child(bg)
	# A small stone room: floor, ceiling, two walls
	var room := TileMapLayer.new()
	room.tile_set = TILES
	add_child(room)
	for x in range(-8, 8):
		room.set_cell(Vector2i(x, 0), 0, Vector2i(2, 1))     # floor
		room.set_cell(Vector2i(x, 1), 0, Vector2i(2, 2))
		room.set_cell(Vector2i(x, -5), 0, Vector2i(2, 3))    # ceiling
		room.set_cell(Vector2i(x, -6), 0, Vector2i(2, 2))
	for y in range(-6, 2):
		room.set_cell(Vector2i(-7, y), 0, Vector2i(2, 2))
		room.set_cell(Vector2i(6, y), 0, Vector2i(2, 2))
		if y > -5 and y < 0:
			room.set_cell(Vector2i(-6, y), 0, Vector2i(3, 2))   # left wall face
			room.set_cell(Vector2i(5, y), 0, Vector2i(1, 2))    # right wall face
	# The square slime and its two baby hands
	player = _sprite(BODY, Vector2(0, -6))
	player.modulate = GREEN
	player.offset = Vector2(0, -6)   # scale from the feet so collapsing squashes it into the floor
	player.position = Vector2(0, 0)
	for side in [-1, 1]:
		var hand := _sprite(BABY, Vector2(side * 9, -4))
		hand.modulate = GREEN
		hands.append(hand)
	# Gunners on the left (one standing on another's head), the knife on the right
	for spot in [Vector2(-60, -6), Vector2(-38, -6), Vector2(-60, -22)]:
		var s := _guard(spot)
		gunners.append(s)
		var gun := _sprite(GUN, spot + Vector2(11, 0))
		gun.set_meta("x", gun.position.x)
		gun.rotation = 0.9   # pointing at the floor until they raise them
		guns.append(gun)
	knifer = _guard(Vector2(27, -6))
	knifer.scale.x = -1   # facing left, at the slime
	knifer.set_meta("x", knifer.position.x)
	var knife := Sprite2D.new()
	knife.texture = KNIFE
	knife.position = Vector2(12, 2)   # held in the front fist
	knifer.add_child(knife)
	# Black screen + caption on top
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := Control.new()
	ui.theme = THEME
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(ui)
	black = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(black)
	text = Label.new()
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(text)


## The guard's look (scenes/guard.tscn's Visual), without its brain.
func _guard(at: Vector2) -> Node2D:
	var guard := GUARD.instantiate()
	var look: Node2D = guard.get_node("Visual").duplicate()
	guard.free()
	look.position = at
	add_child(look)
	return look


func _sprite(tex: Texture2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = at
	add_child(s)
	return s


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _play(stream: AudioStream, pitch: float, volume_db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = volume_db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
