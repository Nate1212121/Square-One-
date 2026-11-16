extends Node2D
## Story intro (after Play on the title screen):
##   all the slimes are red (the guards), hopping along... except one green one.
##   They turn on it, shove it into a hole, and slam the hatch: it's in the dungeon.
## Then the game starts. Any key skips.

const THEME := preload("res://assets/ui/pixel_theme.tres")
const TILES := preload("res://assets/tile sets/dungeon_tileset.tres")
const BODY := preload("res://assets/sprites/slime_body.png")
const GUARD := preload("res://scenes/guard.tscn")
const SLAB := preload("res://assets/sprites/door_slab.png")
const GREEN := Color(0.45, 0.86, 0.33)

@export var game_scene := "res://scenes/game.tscn"
@export var lines := PackedStringArray([
	"all the slimes were red.",
	"except one.",
	"so they threw it in the dungeon.",
	"now it has to climb back up."])
@export_group("Sounds")
@export var hop_sound: AudioStream = preload("res://assets/sound effects/jump.wav")
@export var bump_sound: AudioStream = preload("res://assets/sound effects/bang.wav")
@export var hatch_sound: AudioStream = preload("res://assets/sound effects/trapdoor.wav")

var square: Sprite2D
var reds: Array[Node2D] = []
var slab: Sprite2D
var black: ColorRect
var text: Label
var _done := false


func _ready() -> void:
	Engine.time_scale = 1.0
	_build()
	_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_start_game()


func _run() -> void:
	create_tween().tween_property(black, "color:a", 0.0, 0.6)
	# 1. Everyone hops along together
	_say(lines[0])
	for i in 4:
		for s in reds + [square]:
			_hop(s, 6.0, 0.22)
		_play(hop_sound, 1.3, -14.0)
		await _wait(0.6)
	# 2. ...except one: they stop and glare at it, and edge closer
	_say(lines[1])
	await _wait(0.5)
	for s in reds:
		var t := s.create_tween()
		t.tween_property(s, "scale", Vector2(1.15, 0.85), 0.12)
		t.tween_property(s, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(0.6)
	var t2 := create_tween().set_parallel()
	for s in reds:
		t2.tween_property(s, "position:x", s.position.x + 6.0, 0.5)
	await _wait(1.2)
	# 3. They shove it into the hole
	_say(lines[2])
	var shove := create_tween().set_parallel()
	for s in reds:
		shove.tween_property(s, "position:x", s.position.x + 10.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await shove.finished
	_play(bump_sound, 1.4, -4.0)
	var slide := create_tween()
	slide.tween_property(square, "position:x", 64.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slide.parallel().tween_property(square, "rotation", 0.5, 0.55)
	await slide.finished
	square.z_index = -1   # behind the floor while it falls
	var drop := create_tween()
	drop.tween_property(square, "position:y", 60.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.parallel().tween_property(square, "rotation", 2.5, 0.45)
	await _wait(0.6)
	# 4. The hatch slams shut and they hop on it
	_play(hatch_sound, 1.0, 0.0)
	var shut := create_tween()
	shut.tween_property(slab, "position:x", 64.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await shut.finished
	_say(lines[3])
	for i in 3:
		for s in reds:
			_hop(s, 5.0, 0.18)
		await _wait(0.5)
	await _wait(1.2)
	_start_game()


func _start_game() -> void:
	if _done:
		return
	_done = true
	var t := create_tween()
	t.tween_property(black, "color:a", 1.0, 0.5)
	await t.finished
	get_tree().change_scene_to_file(game_scene)


func _hop(s: Node2D, height: float, time: float) -> void:
	var y := s.position.y
	var t := s.create_tween()
	t.tween_property(s, "position:y", y - height, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(s, "position:y", y, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(s, "scale", Vector2(1.2, 0.8), 0.05)
	t.tween_property(s, "scale", Vector2.ONE, 0.12)


func _say(line: String) -> void:
	text.text = line
	text.visible_ratio = 0.0
	create_tween().tween_property(text, "visible_ratio", 1.0, line.length() * 0.04)


func _build() -> void:
	var cam := Camera2D.new()
	cam.zoom = Vector2(2, 2)
	cam.position = Vector2(0, -30)
	add_child(cam)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.086, 0.15)
	bg.position = Vector2(-200, -150)
	bg.size = Vector2(400, 300)
	bg.z_index = -10
	add_child(bg)
	# The ground, with a hole (columns 3 and 4) that drops into the dungeon
	var ground := TileMapLayer.new()
	ground.tile_set = TILES
	add_child(ground)
	for x in range(-8, 8):
		if x == 3 or x == 4:
			continue
		ground.set_cell(Vector2i(x, 0), 0, Vector2i(2, 1))
		ground.set_cell(Vector2i(x, 1), 0, Vector2i(2, 2))
	# The hatch slab, waiting off to the side under the ground
	slab = Sprite2D.new()
	slab.texture = SLAB
	slab.region_enabled = true
	slab.region_rect = Rect2(0, 0, 32, 16)
	slab.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	slab.position = Vector2(110, 8)
	slab.z_index = -1
	add_child(slab)
	# The red guards and the green one
	for x in [-84.0, -66.0, -48.0, -30.0]:
		var guard := GUARD.instantiate()
		var look: Node2D = guard.get_node("Visual").duplicate()
		guard.free()
		look.position = Vector2(x, -6)
		add_child(look)
		reds.append(look)
	square = _sprite(BODY, Vector2(0, -6))
	square.modulate = GREEN
	# Black screen + caption on top
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := Control.new()
	ui.theme = THEME
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(ui)
	text = Label.new()
	text.position = Vector2(10, 14)
	text.size = Vector2(380, 44)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(text)
	black = ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(black)


func _sprite(tex: Texture2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = at
	add_child(s)
	return s


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _play(stream: AudioStream, pitch: float, volume_db: float) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = volume_db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
