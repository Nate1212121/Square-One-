class_name Intro
extends Node2D
# Story intro (after Play on the title screen), the user's story (2026-12-01):
#  1. The contest: Dad wins World's Best Dad on a stage, the crowd cheering, cameras flashing.
#  2. One night in the backyard Dad throws his two kids at the house wall (and calls them back);
#     the second time the Council's spotlight snaps on mid-throw: the moment freezes into a photo
#     (their evidence), then the kids smack into the wall. "ow!"
#  3. The Council's guards march in and carry his trophy off out of his window.
#  4. Their tower at night, the trophy in its lobby. Dad's car screeches up and rolls down into
#     the garage under the lobby.
# Shot like a film: black bars top and bottom, the captions in the bottom bar, the camera
# punching in on the big moments. Shots 1-3 are close-ups drawn at half size and shown at 2x
# (the Shots layer); shot 4 is the camera on the tower. Any key skips (it says so in the top
# bar). Art: design-reference/src/build_story.py.

const GAME_SCENE := "res://scenes/game.tscn"
const LINES := [
	"dad won world's best dad.",
	"then one night...",
	"the council saw everything.",
	"so they took his trophy.",
	"and locked it in their tower.",
	"tonight he's taking it back."]

# --- the close-ups (in their own half-size pixels; build_story.py has the same numbers)
const STAGE := preload("res://assets/sprites/story/contest_stage.png")
const STAGE_LIGHT := preload("res://assets/sprites/story/stage_light.png")
const CROWD_HEAD := preload("res://assets/sprites/story/crowd_head.png")
const MINI_TROPHY := preload("res://assets/sprites/story/mini_trophy.png")
const SHOT_SCALE := 2.0          # a close-up's normal zoom...
const PUNCH_SCALE := 3.0         # ...and punched in on a big moment
const SHOT_SIZE := Vector2(200, 114)   # a close-up's backdrop, in its half-size pixels
const SCREEN := Vector2(400, 225)
const BAR_H := 16.0              # the black bars at the top and bottom (the captions go in the bottom one)
const STAGE_FOCUS := Vector2(100, 62)  # the middle of the stage shot (framed so the crowd shows over the bar)
const YARD_FOCUS := Vector2(100, 60)
const PODIUM_TOP := 72.0         # Dad stands on the winner's block here
const WALL_X := 115.0            # the backyard: the house's wall (BackyardShot's art), where Dad throws his kids

# --- the tower (shot 4)
const CAM_BOTTOM_Y := 421.0      # the camera's y at the end of the pan: the lobby, the street and the garage
const PAN_TIME := 2.4
const GARAGE_LOOK := Vector2(196, 466)  # the camera closes in here as the car rolls into the garage...
const GARAGE_ZOOM := 2.0                # ...this close (a whole number, so the pixels stay even)
const STREET_Y := 470.0
const RAMP_TOP := Vector2(56, 470)     # the ramp down to the garage, from the barrier...
const RAMP_FOOT := Vector2(130, 512)   # ...to the garage floor
const WHEEL_GAP := 15.0          # each wheel is this far from the car's middle
const STOP_X := 26.0             # the car waits here for the barrier
const PARK_X := 196.0            # and parks here, under the lobby
const GUARD_WALK := Vector2(150, 206)  # the lobby guard walks between these x's

const BARRIER_SOUND := preload("res://assets/sound effects/trapdoor.wav")

@onready var cam: Camera2D = $Camera2D
@onready var car: Sprite2D = $Car
@onready var arm: Node2D = $BarrierArm
@onready var glint: Sprite2D = $Lobby/Glint
@onready var caption: Label = $Overlay/Screen/Caption
@onready var black: ColorRect = $Overlay/Screen/Black

var guard: Node2D
var _done := false
var shots: CanvasLayer           # the close-ups, over the tower
var stage: Node2D
var yard: BackyardShot
var crowd: Array[Node2D] = []
var flash: ColorRect             # camera flashes (white), over the shots, under the bars


func _ready() -> void:
	Engine.time_scale = 1.0
	guard = CutsceneTools.guard_puppet()
	guard.position = Vector2(GUARD_WALK.x, STREET_Y - 7.0)
	$Lobby.add_child(guard)
	_guard_paces()
	_build_shots()
	_build_letterbox()
	_play_story()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_start_game()


func _play_story() -> void:
	await _contest()
	await _one_night()
	await _they_took_it()
	await _cut_to(null)
	await _down_the_tower()
	await _the_trophy()
	await _dad_pulls_up()
	await _into_the_garage()
	_start_game()


# --- building the close-ups ---------------------------------------------------------

func _build_shots() -> void:
	shots = CanvasLayer.new()
	shots.layer = 1              # under the captions (the Overlay layer)
	add_child(shots)
	stage = _shot(STAGE)
	var light := _sprite(STAGE_LIGHT, stage, Vector2(100 - STAGE_LIGHT.get_width() / 2.0, 0))
	light.name = "Light"
	var dad := CutsceneTools.dad_puppet()
	dad.name = "Dad"
	dad.position = Vector2(100, PODIUM_TOP - 6)
	stage.add_child(dad)
	var trophy := _sprite(MINI_TROPHY, stage, Vector2(95, -16))
	trophy.name = "Trophy"
	for i in 11:                 # the crowd along the front of the stage
		var head := Sprite2D.new()
		head.texture = CROWD_HEAD
		head.hframes = 2
		head.frame = (i * 7) % 2
		head.centered = false
		head.position = Vector2(-6 + i * 19 + (i % 3) * 2, 97 + (i % 3))
		stage.add_child(head)
		crowd.append(head)
	_bob_crowd(1.0)
	_frame(stage, STAGE_FOCUS, SHOT_SCALE)

	yard = BackyardShot.new()
	shots.add_child(yard)
	_frame(yard, YARD_FOCUS, SHOT_SCALE)
	yard.hide()


# Black bars top and bottom, the caption in the bottom one, "any key: skip" in the top one,
# and the white for camera flashes under them.
func _build_letterbox() -> void:
	$Overlay.layer = 3               # over the photo (layer 2) and the shots (layer 1)
	var screen := $Overlay/Screen as Control
	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.size = SCREEN
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(flash)
	screen.move_child(flash, 0)
	for y in [0.0, SCREEN.y - BAR_H]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.position = Vector2(0, y)
		bar.size = Vector2(SCREEN.x, BAR_H)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(bar)
		screen.move_child(bar, flash.get_index() + 1)
	# (PIXY's 20 px line is 21 px tall, so the label grows down past the 16 px bar: its letters have
	# no descenders, so lift it to sit them in the bar instead of off the bottom of the screen)
	caption.position = Vector2(8, SCREEN.y - BAR_H - 5)
	caption.size = Vector2(SCREEN.x - 16, BAR_H)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	screen.move_child(caption, -1)
	screen.move_child(black, -1)     # (fades cover everything)
	var skip := Label.new()
	skip.text = "any key: skip"
	skip.add_theme_font_size_override("font_size", 10)
	skip.modulate = Color(1, 1, 1, 0.45)
	skip.autowrap_mode = TextServer.AUTOWRAP_OFF
	skip.position = Vector2(SCREEN.x - 156, 0)
	skip.size = Vector2(150, BAR_H)
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	screen.add_child(skip)
	screen.move_child(skip, black.get_index())


# Where a close-up sits so `focus` (in its half-size pixels) is in the middle of the screen at
# this zoom, kept so the backdrop always fills the screen.
func _framed(focus: Vector2, zoom: float) -> Vector2:
	var at := SCREEN / 2.0 - focus * zoom
	at.x = clampf(at.x, SCREEN.x - SHOT_SIZE.x * zoom, 0.0)
	at.y = clampf(at.y, SCREEN.y - SHOT_SIZE.y * zoom, 0.0)
	return at.round()


func _frame(shot: Node2D, focus: Vector2, zoom: float) -> void:
	shot.scale = Vector2(zoom, zoom)
	shot.position = _framed(focus, zoom)


# The camera moves in (or back out) on a close-up.
func _zoom(shot: Node2D, focus: Vector2, zoom: float, seconds: float, trans := Tween.TRANS_SINE) -> Tween:
	var tween := create_tween().set_parallel()
	tween.tween_property(shot, "scale", Vector2(zoom, zoom), seconds).set_trans(trans).set_ease(Tween.EASE_OUT)
	tween.tween_property(shot, "position", _framed(focus, zoom), seconds).set_trans(trans).set_ease(Tween.EASE_OUT)
	return tween


# Press photographers: a few quick white flashes.
func _camera_flashes(count: int) -> void:
	for i in count:
		flash.color.a = 0.35
		create_tween().tween_property(flash, "color:a", 0.0, 0.08)
		await _wait(0.18 + 0.11 * (i % 2))


# A close-up: its backdrop at the top-left, everything at 2x.
func _shot(backdrop: Texture2D) -> Node2D:
	var shot := Node2D.new()
	shot.scale = Vector2(SHOT_SCALE, SHOT_SCALE)
	shots.add_child(shot)
	_sprite(backdrop, shot, Vector2.ZERO)
	return shot


func _sprite(texture: Texture2D, parent: Node, at: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	parent.add_child(sprite)
	return sprite


# The crowd bobs up and down, each head out of step with the others: clapping along at
# level 1, cheering at level 2.
func _bob_crowd(level: float) -> void:
	for i in crowd.size():
		var head := crowd[i]
		if head.has_meta("bob"):
			(head.get_meta("bob") as Tween).kill()
		var y: float = head.get_meta("rest_y", head.position.y)
		head.set_meta("rest_y", y)
		head.position.y = y
		var bob := head.create_tween().set_loops()
		bob.tween_interval(fmod(i * 0.13, 0.4) / level)
		bob.tween_property(head, "position:y", y - 2.0 * level, 0.16 / level).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		bob.tween_property(head, "position:y", y, 0.16 / level).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		bob.tween_interval(0.2 / level)
		head.set_meta("bob", bob)


# --- 1. the contest -------------------------------------------------------------------

func _contest() -> void:
	var dad := stage.get_node("Dad") as Node2D
	var trophy := stage.get_node("Trophy") as Sprite2D
	create_tween().tween_property(black, "color:a", 0.0, 0.6)
	await _wait(0.5)
	_say(LINES[0])
	await _wait(0.6)
	# the trophy comes down into the light, into Dad's hands, up over his head
	var down := create_tween()
	down.tween_property(trophy, "position:y", PODIUM_TOP - 12.0 - 13.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await down.finished
	# he's got it: the crowd goes wild, the cameras flash, and we punch in on him
	Sfx.play(self, "trophy_chime")
	Sfx.play(self, "crowd_cheer")
	_bob_crowd(2.0)
	_squash(dad)
	_zoom(stage, Vector2(100, PODIUM_TOP - 20.0), PUNCH_SCALE, 0.3, Tween.TRANS_BACK)   # (the banner stays in)
	_camera_flashes(4)
	for kid_name in ["LeftKid", "RightKid"]:
		_hop(dad.get_node(kid_name), 6.0, 3, 0.0 if kid_name == "LeftKid" else 0.12)
	await _wait(0.3)
	KidQuip.say(dad.get_node("LeftKid"), "go dad!", -1.0)   # (out to the left, clear of Dad and his trophy)
	await _wait(1.9)


# --- 2. one night ------------------------------------------------------------------------

func _one_night() -> void:
	await _cut_to(yard)
	var dad := yard.dad
	_say(LINES[1])
	await _wait(0.6)
	await _throw_both(dad, true)       # both kids at the wall, and back (a good game)...
	await _wait(0.3)
	await _throw_both(dad, false)      # ...and then the light
	await _wait(0.7)


# Dad throws both his kids forward at the house wall, the way he throws them in the game: left
# one, then right one, in quick arcs. Caught: they bounce off the wall and he calls them home.
# Not caught: the spotlight snaps on mid-throw, the moment freezes into the Council's photo,
# and the kids smack into the wall and drop onto the lawn. "ow!"
# (2026-12-04, the user: "it needs to be the dad throwing two slimes forward at the wall".)
func _throw_both(dad: Node2D, caught: bool) -> void:
	var kids: Array[Node2D] = [dad.get_node("LeftKid") as Node2D, dad.get_node("RightKid") as Node2D]
	var homes: Array[Vector2] = [kids[0].position, kids[1].position]
	var wall_x := WALL_X - dad.position.x - 3.0        # the house's wall, in Dad's coordinates
	_squash(dad)
	for i in 2:
		Sfx.play(self, "throw", 1.0 + 0.1 * i)
		_fly(kids[i], Vector2(wall_x, homes[i].y - 8.0 - 6.0 * i), 0.32)
		await _wait(0.12)
	if not caught:
		# the light snaps on as they fly, we smash in on Dad, and it freezes into the photo
		_spotlight_on()
		_frame(yard, Vector2(BackyardShot.DAD_X + 22.0, BackyardShot.LAWN_Y - 28.0), PUNCH_SCALE)
		await _wait(0.3)
		await _snap_photo()
		await _zoom(yard, YARD_FOCUS, SHOT_SCALE, 0.3).finished
	else:
		await _wait(0.22)
	# they hit the wall: a splat against it
	for kid in kids:
		kid.rotation = 0.0
		kid.scale = Vector2(0.55, 1.35)
		create_tween().tween_property(kid, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play(self, "kid_bonk", 1.0 if caught else 0.8)
	if caught:
		# bounce off the wall and fly home into his hands
		await _wait(0.15)
		for i in 2:
			_fly(kids[i], homes[i], 0.35)
		await _wait(0.4)
		for i in 2:
			kids[i].position = homes[i]
			kids[i].rotation = 0.0
		Sfx.play(self, "catch")
		return
	# no: down the wall onto the lawn, flat
	for i in 2:
		var drop := create_tween()
		drop.tween_property(kids[i], "position", Vector2(wall_x - 4.0 - 7.0 * i, 4.0), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _wait(0.4)
	for kid in kids:
		kid.scale = Vector2(1.4, 0.6)
		create_tween().tween_property(kid, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play(self, "kid_bonk")
	KidQuip.say(kids[1], "ow!")


# A kid flies to `to` (in its parent's coordinates) on an arc, spinning.
func _fly(kid: Node2D, to: Vector2, seconds: float) -> void:
	var from := kid.position
	var spin := signf(to.x - from.x)
	var step := func(k: float) -> void:
		kid.position = from.lerp(to, k) + Vector2(0, -18.0 * sin(PI * k))
		kid.rotation = 6.0 * k * spin
	create_tween().tween_method(step, 0.0, 1.0, seconds)


# The Council's light: a hard white cone on Dad, with a ka-chunk.
func _spotlight_on() -> void:
	yard.searchlight.show()
	Sfx.play(self, "spotlight_on")
	var dad := yard.dad
	dad.scale = Vector2(0.85, 1.2)      # startled
	create_tween().tween_property(dad, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Click: the frame on screen becomes a photo (white border), shrinks and tilts, sits there
# while "the council saw everything." types out, then is whisked away. (No photo when there's
# no picture of the screen to take, as in a headless test run: the caption still shows.)
func _snap_photo() -> void:
	for i in 2:
		await get_tree().process_frame   # (so the punch-in has been drawn)
	var image: Image = null
	if DisplayServer.get_name() != "headless":   # (a headless run draws nothing)
		image = get_viewport().get_texture().get_image()
	Sfx.play(self, "button_down", 1.5, 4.0)   # the shutter
	flash.color.a = 0.8
	create_tween().tween_property(flash, "color:a", 0.0, 0.25)
	_say(LINES[2])
	if image == null or image.is_empty():
		await _wait(1.6)
		return
	var pixels := Vector2(image.get_size()) / SCREEN   # (the screen's pixels per game pixel)
	var picture := image.get_region(Rect2i(Vector2i(0, int(BAR_H * pixels.y)),
		Vector2i(image.get_width(), int((SCREEN.y - BAR_H * 2.0) * pixels.y))))
	var layer := CanvasLayer.new()
	layer.layer = 2                  # over the shots, under the bars
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0)
	dim.size = SCREEN
	layer.add_child(dim)
	var photo := Node2D.new()
	photo.position = SCREEN / 2.0
	layer.add_child(photo)
	var size := Vector2(SCREEN.x, SCREEN.y - BAR_H * 2.0)
	var border := ColorRect.new()
	border.color = Color(0.95, 0.94, 0.9)
	border.size = size + Vector2(12, 12)
	border.position = -border.size / 2.0
	photo.add_child(border)
	var shot := Sprite2D.new()
	shot.texture = ImageTexture.create_from_image(picture)
	shot.scale = Vector2.ONE / pixels
	photo.add_child(shot)
	var snap := create_tween().set_parallel()
	snap.tween_property(photo, "scale", Vector2(0.52, 0.52), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	snap.tween_property(photo, "rotation", -0.09, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	snap.tween_property(dim, "color:a", 0.55, 0.3)
	await _wait(1.5)
	Sfx.play(self, "throw", 0.8)
	var away := create_tween().set_parallel()
	away.tween_property(photo, "position", Vector2(SCREEN.x + 140, -60), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	away.tween_property(photo, "rotation", 0.6, 0.4)
	away.tween_property(dim, "color:a", 0.0, 0.4)
	await away.finished
	layer.queue_free()


# --- 3. they take it ------------------------------------------------------------------

# Guards march in from the left, one goes in the back door and comes out with the trophy
# held up, and they all march off with it.
func _they_took_it() -> void:
	_say(LINES[3])
	var guards: Array[Node2D] = []
	for i in 3:
		var g := CutsceneTools.guard_puppet()
		g.position = Vector2(-14 - i * 16, BackyardShot.LAWN_Y - 7)
		yard.add_child(g)
		guards.append(g)
	Sfx.play(self, "guard_alert")
	# march to the house (the first one to the door)
	for i in guards.size():
		_march(guards[i], BackyardShot.DOOR_X if i == 0 else 112.0 - i * 16.0, 1.2 + i * 0.1)
	await _wait(1.0)
	_zoom(yard, Vector2(150, 64), PUNCH_SCALE, 0.5)   # in on the house
	await _wait(0.4)
	var thief := guards[0]
	thief.hide()                         # in through the door...
	Sfx.play(self, "door_open")
	await _wait(0.4)
	yard.trophy.hide()                   # ...the trophy leaves the window...
	await _wait(0.4)
	thief.show()                         # ...and out he comes holding it up
	Sfx.play(self, "door_close")
	var held := _sprite(MINI_TROPHY, thief, Vector2(-5, -24))
	held.z_index = 1
	await _wait(0.4)
	_zoom(yard, YARD_FOCUS, SHOT_SCALE, 0.5)
	for i in guards.size():
		guards[i].scale.x = -1
		_march(guards[i], -30.0 - i * 10.0, 1.4)
	await _wait(1.5)


# A guard marches to x, stomping (little hops), facing the way he goes.
func _march(g: Node2D, to_x: float, seconds: float) -> void:
	g.scale.x = 1 if to_x > g.position.x else -1
	var walk := create_tween()
	walk.tween_property(g, "position:x", to_x, seconds)
	var y := g.position.y
	var steps := int(seconds / 0.2)
	var bob := create_tween()
	for s in steps:
		bob.tween_property(g, "position:y", y - 2.0, 0.1)
		bob.tween_property(g, "position:y", y, 0.1)


# --- 4. the tower ----------------------------------------------------------------------

# Down past the Council's dark floors to the lobby.
func _down_the_tower() -> void:
	_say(LINES[4])
	var pan := create_tween()
	pan.tween_property(cam, "position:y", CAM_BOTTOM_Y, PAN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await pan.finished


# The lobby: the trophy in its case, catching the light.
func _the_trophy() -> void:
	_glint()
	await _wait(0.5)


func _glint() -> void:
	Sfx.play(self, "glint")
	glint.show()
	glint.frame = 0
	var tween := create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(func(): glint.frame = 1)
	tween.tween_interval(0.12)
	tween.tween_callback(func(): glint.frame = 0)
	tween.tween_interval(0.08)
	tween.tween_callback(glint.hide)


# Dad's car comes along the street and stops at the barrier.
func _dad_pulls_up() -> void:
	var drive := create_tween()
	drive.tween_method(_place_car, car.position.x, STOP_X, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bob_car(1.1)
	await drive.finished
	_say(LINES[5])
	await _wait(0.9)
	# the barrier lifts
	CutsceneTools.play_sound(self, BARRIER_SOUND, 1.6, -6.0)
	var lift := create_tween()
	lift.tween_property(arm, "rotation", -1.4, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.4)


# Down the ramp and into the garage under the lobby.
func _into_the_garage() -> void:
	var drive := create_tween()
	drive.tween_method(_place_car, STOP_X, PARK_X, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob_car(1.8)
	var close := create_tween().set_parallel()   # the camera follows him down, closing in
	close.tween_property(cam, "position", GARAGE_LOOK, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	close.tween_property(cam, "zoom", Vector2(GARAGE_ZOOM, GARAGE_ZOOM), 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await drive.finished
	await _wait(0.6)


# The car at x, its wheels on the street, the ramp or the garage floor.
func _place_car(x: float) -> void:
	var back := _ground_y(x - WHEEL_GAP)
	var front := _ground_y(x + WHEEL_GAP)
	car.position = Vector2(x, (back + front) / 2.0)
	car.rotation = atan2(front - back, WHEEL_GAP * 2.0)


func _ground_y(x: float) -> float:
	if x <= RAMP_TOP.x:
		return STREET_Y
	if x >= RAMP_FOOT.x:
		return RAMP_FOOT.y
	return lerpf(RAMP_TOP.y, RAMP_FOOT.y, (x - RAMP_TOP.x) / (RAMP_FOOT.x - RAMP_TOP.x))


# An old car: it bounces a little on its springs while it drives.
func _bob_car(seconds: float) -> void:
	var sprite_y := car.offset.y
	var tween := create_tween()
	var bumps := int(seconds / 0.24)
	for i in bumps:
		tween.tween_property(car, "offset:y", sprite_y - 1.0, 0.12)
		tween.tween_property(car, "offset:y", sprite_y, 0.12)


# The guard walks up and down the lobby, by the trophy.
func _guard_paces() -> void:
	var tween := guard.create_tween().set_loops()
	tween.tween_callback(func(): guard.scale.x = 1)
	tween.tween_property(guard, "position:x", GUARD_WALK.y, 2.4)
	tween.tween_interval(0.8)
	tween.tween_callback(func(): guard.scale.x = -1)
	tween.tween_property(guard, "position:x", GUARD_WALK.x, 2.4)
	tween.tween_interval(0.8)


# --- helpers ---------------------------------------------------------------------------

# A quick dip to black, then the next close-up (or the tower, for null).
func _cut_to(shot: Node2D) -> void:
	var dip := create_tween()
	dip.tween_property(black, "color:a", 1.0, 0.25)
	await dip.finished
	caption.text = ""
	for s in [stage, yard]:
		s.visible = s == shot
	shots.visible = shot != null
	var rise := create_tween()
	rise.tween_property(black, "color:a", 0.0, 0.35)
	await rise.finished


func _squash(node: Node2D) -> void:
	var squash := create_tween()
	squash.tween_property(node, "scale", Vector2(1.25, 0.8), 0.08)
	squash.tween_property(node, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# A kid hops on the spot `times` times.
func _hop(node: Node2D, height: float, times: int, delay: float) -> void:
	var y := node.position.y
	var hop := create_tween()
	hop.tween_interval(delay)
	for i in times:
		hop.tween_property(node, "position:y", y - height, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(node, "position:y", y, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _start_game() -> void:
	if _done:
		return
	_done = true
	var fade := create_tween()
	fade.tween_property(black, "color:a", 1.0, 0.6)
	await fade.finished
	get_tree().change_scene_to_file(GAME_SCENE)


# Types out a line in the bottom bar.
func _say(line: String) -> void:
	caption.text = line
	caption.visible_ratio = 0.0
	create_tween().tween_property(caption, "visible_ratio", 1.0, line.length() * 0.04)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
