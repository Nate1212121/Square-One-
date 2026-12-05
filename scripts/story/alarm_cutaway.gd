class_name AlarmCutaway
extends CanvasLayer

const SKY := preload("res://assets/sprites/story/night_sky.png")
const SKYLINE_FAR := preload("res://assets/sprites/story/skyline_far.png")
const SKYLINE_NEAR := preload("res://assets/sprites/story/skyline_near.png")
const TOWER := preload("res://assets/sprites/story/council_tower.png")
const LOBBY_GLASS := preload("res://assets/sprites/story/lobby_glass.png")
const GROUND := preload("res://assets/sprites/story/ground.png")
const PARKING_SIGN := preload("res://assets/sprites/story/parking_sign.png")
const BARRIER_POST := preload("res://assets/sprites/story/barrier_post.png")
const BARRIER_ARM := preload("res://assets/sprites/story/barrier_arm.png")
const CAR := preload("res://assets/sprites/story/dad_car.png")
const BEACON := preload("res://assets/sprites/story/alarm_beacon.png")
const BEAM := preload("res://assets/sprites/story/alarm_beam.png")
const RED_WINDOWS := preload("res://assets/sprites/story/alarm_windows.png")
const HOLD_TO_SKIP := preload("res://scripts/ui/hold_to_skip.gd")

const SCREEN_MIDDLE := Vector2(200, 112)
const SKY_AT := Vector2(-8, -56)
const TOWER_X := 112.0
const FLOOR_TOP := 62.0
const FLOOR_H := 24.0
const FLOORS := 14
const STREET_Y := 470.0
const DOOR_X := 200.0
const TOP_Y := 64.0
const BOTTOM_Y := 413.0
const BEACON_AT := Vector2(200, -4)
const ALARM_RED := Color(0.81, 0.34, 0.24)
const TROOPS_PER_SIDE := 6
const MARCH_SPEED := 90.0
const STEP_TIME := 0.3

var world: Node2D
var beacon: Sprite2D
var beams: Array[Sprite2D] = []
var red_floors: Array[Sprite2D] = []
var glow: ColorRect
var black: ColorRect
var _skipped := false
var _skip_prompt: HOLD_TO_SKIP
var _ringing := false
var _siren: AudioStreamPlayer
var _marching := 0
var _time := 0.0


func _ready() -> void:
	layer = 15
	_build()
	_skip_prompt = HOLD_TO_SKIP.new()
	add_child(_skip_prompt)
	_skip_prompt.skipped.connect(func(): _skipped = true)
	hide()


func _build() -> void:
	world = Node2D.new()
	add_child(world)
	_sprite(SKY, SKY_AT, -20)
	for beam_i in 2:
		var beam := _sprite(BEAM, Vector2.ZERO, -12)
		beam.offset = Vector2(0, -BEAM.get_height() / 2.0)
		beam.position = BEACON_AT
		beam.hide()
		beams.append(beam)
	_sprite(SKYLINE_FAR, Vector2(0, 320), -15)
	_sprite(SKYLINE_NEAR, Vector2(0, 380), -14)
	_sprite(TOWER, Vector2(TOWER_X, 0), -10)
	for f in FLOORS:
		var floor_red := _sprite(RED_WINDOWS, Vector2(TOWER_X, FLOOR_TOP + f * FLOOR_H), -10)
		floor_red.hide()
		red_floors.append(floor_red)
	_sprite(LOBBY_GLASS, Vector2(118, 418), -8)
	_sprite(GROUND, Vector2(0, STREET_Y), -5)
	_sprite(PARKING_SIGN, Vector2(8, 436), -6)
	_sprite(BARRIER_POST, Vector2(48, 450), -3)
	var arm := _sprite(BARRIER_ARM, Vector2(53, 455), -3)
	arm.offset = Vector2(0, -2)
	var car := _sprite(CAR, Vector2(196, 512), -4)
	car.centered = true
	car.offset = Vector2(0, -12)
	beacon = _sprite(BEACON, BEACON_AT + Vector2(-7, -8), -9)
	beacon.hframes = 2
	glow = ColorRect.new()
	glow.color = Color(ALARM_RED, 0.0)
	glow.size = Vector2(400, 225)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 1)
	black.size = Vector2(400, 225)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)


func _sprite(texture: Texture2D, at: Vector2, z: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	sprite.z_index = z
	world.add_child(sprite)
	return sprite


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	for i in beams.size():
		beams[i].rotation = _time * 4.0 + i * PI


func play(short := false) -> void:
	_skipped = false
	_time = 0.0
	_look_at(TOP_Y)
	beacon.frame = 0
	for beam in beams:
		beam.hide()
	for floor_red in red_floors:
		floor_red.hide()
	show()
	if short:
		_skip_prompt.open()
	await _fade(black, 0.0, 0.15)
	await _beat(0.35)
	_alarm_on()
	if short:
		await _beat(1.6)
	else:
		await _beat(1.0)
		await _down_the_tower()
		await _troops_march_in()
	_skip_prompt.close()
	_ringing = false
	_siren_off(0.35)
	await _fade(black, 1.0, 0.2)
	hide()
	for child in world.get_children():
		if child.has_meta("troop"):
			child.queue_free()


func _alarm_on() -> void:
	beacon.frame = 1
	for beam in beams:
		beam.show()
	_ringing = true
	_siren = Sfx.play(self, "alarm_siren")
	_pulse()


func _siren_off(seconds: float) -> void:
	var siren := _siren
	_siren = null
	if siren == null or not is_instance_valid(siren):
		return
	var fade := siren.create_tween() if siren.is_inside_tree() else create_tween()
	fade.tween_property(siren, "volume_db", siren.volume_db - 40.0, seconds)
	fade.tween_callback(siren.queue_free)


func _exit_tree() -> void:
	if _siren and is_instance_valid(_siren):
		_siren.queue_free()


func _pulse() -> void:
	while _ringing and is_inside_tree():
		beacon.frame = 1
		var red := create_tween()
		red.tween_property(glow, "color:a", 0.28, 0.12)
		red.tween_property(glow, "color:a", 0.0, 0.3)
		await red.finished
		beacon.frame = 0
		await get_tree().create_timer(0.08, true, false, true).timeout
	glow.color.a = 0.0
	beacon.frame = 1


func _down_the_tower() -> void:
	var pan := create_tween()
	pan.tween_method(_look_at, TOP_Y, BOTTOM_Y, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for f in FLOORS:
		_light_floor_when_seen(f)
	while pan.is_running() and not _skipped:
		await get_tree().process_frame
	if _skipped:
		pan.kill()


func _light_floor_when_seen(f: int) -> void:
	var y := FLOOR_TOP + f * FLOOR_H
	while is_inside_tree() and visible and not _skipped:
		if -world.position.y + 225.0 * 0.7 > y:
			red_floors[f].show()
			Sfx.play(self, "door_close", 1.6, -14.0)
			return
		await get_tree().process_frame


func _troops_march_in() -> void:
	for side in [-1, 1]:
		for i in TROOPS_PER_SIDE:
			_send_troop(side, i)
	_stomp()
	await _beat((_start_gap(TROOPS_PER_SIDE - 1)) / MARCH_SPEED + 0.4)


func _start_gap(i: int) -> float:
	return 205.0 + i * 16.0


func _send_troop(side: int, i: int) -> void:
	var troop := CutsceneTools.guard_puppet()
	troop.set_meta("troop", true)
	troop.z_index = -2
	troop.position = Vector2(DOOR_X + side * _start_gap(i), STREET_Y - 7.0)
	troop.scale.x = -side
	world.add_child(troop)
	_marching += 1
	var to_door := absf(troop.position.x - DOOR_X) / MARCH_SPEED
	var walk := troop.create_tween()
	walk.tween_property(troop, "position:x", DOOR_X, to_door)
	walk.tween_callback(func(): troop.z_index = -9)
	walk.tween_property(troop, "position:x", DOOR_X - side * 30.0, 0.4)
	walk.parallel().tween_property(troop, "modulate:a", 0.0, 0.4)
	walk.tween_callback(func(): _marching -= 1)
	var y := troop.position.y
	var bob := troop.create_tween().set_loops(int(to_door / STEP_TIME) + 2)
	bob.tween_property(troop, "position:y", y - 2.0, STEP_TIME / 2.0)
	bob.tween_property(troop, "position:y", y, STEP_TIME / 2.0)


func _stomp() -> void:
	await get_tree().create_timer(STEP_TIME, true, false, true).timeout
	while _marching > 0 and visible and not _skipped and is_inside_tree():
		Sfx.play(self, "march")
		await get_tree().create_timer(STEP_TIME, true, false, true).timeout


func _look_at(y: float) -> void:
	world.position = (SCREEN_MIDDLE - Vector2(200, y)).round()


func _beat(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not _skipped and is_inside_tree():
		await get_tree().process_frame
		left -= get_process_delta_time()


func _fade(rect: ColorRect, to_alpha: float, seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(rect, "color:a", to_alpha, seconds)
	await tween.finished
