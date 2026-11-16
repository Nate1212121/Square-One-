extends Node2D
## The ending, on the top of the tower (scenes/ending/tower_top.tscn, the last room the
## level generator makes).
##
##   1. You come up onto the roof. The countdown stops. To the right is a gap you can't
##      jump across.
##   2. Go over the gap and you fall: all the way down the tower to the ground, where
##      slime blocks bounce you all the way back up and onto the far side.
##   3. You stop there. The hatch you came up through bursts open, the guards pour out
##      onto the roof... and can't reach you across the gap. You celebrate.
##   4. "the end." Then back to the title screen.
##
## Positions are in the room's own coordinates (tiles of 16 px, room is 25 x 14 tiles).

const GUARD := preload("res://scenes/guard.tscn")
const SLIME_BLOCK := preload("res://assets/sprites/slime_block.png")
const SLAB := preload("res://assets/sprites/door_slab.png")
const TILES := preload("res://assets/tile sets/dungeon_tileset.tres")
const THEME := preload("res://assets/ui/pixel_theme.tres")

@export var gap_cols := Vector2i(13, 19)    # the gap, first and last column
@export var ledge_row := 9                  # the far side's surface row (higher than any jump from the roof)
@export var landing_col := 22               # where you land on the far side
@export var ground_y := 224.0               # world y of the ground at the foot of the tower (bottom of the first room)
@export var fall_speed := 500.0             # top falling speed (px/s)
@export var extra_drop := 3000.0            # the gap goes this much deeper than the foot of the tower (10 floors: ~11 s of falling)
@export var fall_speedup_time := 0.5        # seconds to reach that speed after going over the edge
@export var launch_time := 2.0              # seconds to bounce back up
@export var guard_count := 6
@export var title_scene := "res://scenes/ui/title.tscn"
@export_group("Sounds")
@export var bounce_sound: AudioStream = preload("res://assets/sound effects/spring.wav")
@export var crash_sound: AudioStream = preload("res://assets/sound effects/crash.wav")
@export var hop_sound: AudioStream = preload("res://assets/sound effects/jump.wav")

enum { WAITING, ON_TOP, FALLING, CUTSCENE }

var state := WAITING
var room: Node2D            # the tower top (our parent)
var player: CharacterBody2D
var cam: Camera2D
var ground_row := 0         # tile row of the ground, in our coordinates
var blocks: Array[Sprite2D] = []


func _ready() -> void:
	room = get_parent()


func _physics_process(_delta: float) -> void:
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		return
	var local := player.global_position - global_position
	match state:
		WAITING:
			if room.get_world_rect().has_point(player.global_position):
				_arrive()
		ON_TOP:
			# Out over the gap (below the far ledge, so no jump makes it): down you go
			var over_gap := local.x > gap_cols.x * 16.0 + 6.0 and local.x < (gap_cols.y + 1) * 16.0 - 6.0
			if over_gap and local.y > ledge_row * 16.0:
				_fall()


func _process(_delta: float) -> void:
	if state == FALLING and cam:
		cam.global_position = player.global_position.round()   # we drive the camera during the fall


# --- 1. On the roof ----------------------------------------------------------------

func _arrive() -> void:
	state = ON_TOP
	var director := get_tree().root.find_child("StoryDirector", true, false)
	if director and director.has_method("end_countdown"):
		director.end_countdown()
	# Nothing else is left of the tower below us: clear it so the drop is free
	var gen := room.get_parent()
	if gen and "rooms" in gen:
		for i in gen.rooms.keys():
			if gen.rooms[i] != room:
				gen.rooms[i].queue_free()
				gen.rooms.erase(i)
	_build_drop()


## The night sky, the outside of the tower going down to the ground, the far side's
## tower, and slime blocks at the bottom of the gap. Looks only: the fall is scripted.
func _build_drop() -> void:
	ground_row = int((ground_y + extra_drop - global_position.y) / 16.0) - 1
	var sky := ColorRect.new()
	sky.color = Color(0.06, 0.055, 0.11)
	sky.position = Vector2(-400, -300)
	sky.size = Vector2(1200, ground_row * 16.0 + 700.0)
	sky.z_index = -20
	add_child(sky)
	for i in 40:   # stars above the roof
		var star := ColorRect.new()
		star.color = Color(1, 1, 1, randf_range(0.3, 0.9))
		star.size = Vector2.ONE
		star.position = Vector2(randf_range(-200, 600), randf_range(-250, 110))
		star.z_index = -19
		add_child(star)
	var walls := TileMapLayer.new()
	walls.tile_set = TILES
	walls.collision_enabled = false
	walls.z_index = -1
	add_child(walls)
	for r in range(14, ground_row):
		walls.set_cell(Vector2i(gap_cols.x - 2, r), 0, Vector2i(2, 2))
		walls.set_cell(Vector2i(gap_cols.x - 1, r), 0, Vector2i(3, 2))       # our tower's outside wall
		walls.set_cell(Vector2i(gap_cols.y + 1, r), 0, Vector2i(1, 2))       # the far tower's wall
		for c in range(gap_cols.y + 2, gap_cols.y + 6):
			walls.set_cell(Vector2i(c, r), 0, Vector2i(2, 2))
	for c in range(gap_cols.x - 6, gap_cols.y + 8):
		walls.set_cell(Vector2i(c, ground_row), 0, Vector2i(2, 1))           # the ground
		walls.set_cell(Vector2i(c, ground_row + 1), 0, Vector2i(2, 2))
	for c in range(gap_cols.x, gap_cols.y + 1):
		var block := Sprite2D.new()
		block.texture = SLIME_BLOCK
		block.centered = false
		block.offset = Vector2(-8, -16)    # squash from the bottom
		block.position = Vector2(c * 16.0 + 8.0, ground_row * 16.0 + 16.0)
		add_child(block)
		blocks.append(block)


# --- 2. The fall and the bounce ----------------------------------------------------

func _fall() -> void:
	state = FALLING
	_freeze()
	cam = get_viewport().get_camera_2d()
	if cam:
		cam.set_physics_process(false)   # the room camera would stop at the room's edge
		cam.offset = Vector2.ZERO
	var x := clampf(player.global_position.x, global_position.x + gap_cols.x * 16.0 + 8.0,
		global_position.x + (gap_cols.y + 1) * 16.0 - 8.0)
	var ground := global_position.y + ground_row * 16.0 - 6.0
	# Speed up to fall_speed, then keep falling at that speed all the way to the ground
	var speedup_drop := 0.5 * fall_speed * fall_speedup_time
	var t := create_tween()
	t.tween_property(player, "scale", Vector2(0.8, 1.3), 0.3)
	t.parallel().tween_property(player, "global_position", Vector2(x, player.global_position.y + speedup_drop),
		fall_speedup_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(player, "global_position:y", ground,
		maxf(ground - player.global_position.y - speedup_drop, 0.0) / fall_speed)
	await t.finished
	# SPLAT on the slime blocks...
	_play(bounce_sound, 0.6)
	_play(crash_sound, 1.4)
	_shake(6.0)
	player.scale = Vector2(1.6, 0.45)
	for block in blocks:
		var squish := block.create_tween()
		block.scale = Vector2(1.2, 0.55)
		squish.tween_property(block, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.15).timeout
	# ...and all the way back up, over to the far side
	_play(bounce_sound, 1.0)
	var land := global_position + Vector2(landing_col * 16.0 + 8.0, ledge_row * 16.0 - 6.0)
	var up := create_tween().set_parallel()
	up.tween_property(player, "scale", Vector2(0.75, 1.4), 0.2)
	up.tween_property(player, "global_position:y", land.y - 40.0, launch_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	up.tween_property(player, "global_position:x", land.x, launch_time * 0.45) \
		.set_delay(launch_time * 0.55).set_trans(Tween.TRANS_SINE)
	await up.finished
	var down := create_tween()
	down.tween_property(player, "scale", Vector2.ONE, 0.2)
	down.parallel().tween_property(player, "global_position:y", land.y, 0.3) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await down.finished
	player.scale = Vector2(1.3, 0.75)
	create_tween().tween_property(player, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if cam:
		cam.set_physics_process(true)   # back to framing the room
	state = CUTSCENE
	_cutscene()


# --- 3. They can't reach you -------------------------------------------------------

func _cutscene() -> void:
	await get_tree().create_timer(0.8).timeout
	# The hatch you came up through bursts open
	var hatch := room.get_node_or_null("EntranceHatch") as Node2D
	var door := Vector2(5.5 * 16.0, 13.0 * 16.0)
	if hatch:
		door = hatch.position + Vector2(hatch.get("size_tiles") * 8.0 if hatch.get("size_tiles") != null else 24.0, 0)
		hatch.hide()
		hatch.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in hatch.find_children("*", "CollisionShape2D", true, false):
			shape.set_deferred("disabled", true)
	_debris(door)
	_play(crash_sound, 1.0)
	_shake(5.0)
	# The guards pour out onto the roof and rush to the edge
	var edge := gap_cols.x * 16.0 - 8.0
	for i in guard_count:
		var g := _guard_look()
		g.position = door + Vector2(0, 8)
		add_child(g)
		var spot := Vector2(randf_range(edge - 120.0, edge - 4.0), 13.0 * 16.0 - 6.0)
		if i == guard_count - 1:
			spot.x = edge - 2.0   # the last one charges straight off the edge
		var arc := g.create_tween()
		var from := g.position
		var peak := Vector2((from.x + spot.x) / 2.0, minf(from.y, spot.y) - randf_range(40, 70))
		arc.tween_method(func(k: float) -> void:
			g.position = from.lerp(peak, k).lerp(peak.lerp(spot, k), k), 0.0, 1.0, 0.55)
		if i == guard_count - 1:
			arc.tween_property(g, "position:x", spot.x + 30.0, 0.35)
			arc.tween_callback(_fall_off.bind(g))
		else:
			arc.tween_callback(_rage.bind(g))
		await get_tree().create_timer(0.15).timeout
	# You celebrate
	await get_tree().create_timer(0.5).timeout
	for i in 8:
		_play(hop_sound, 1.2 + (i % 2) * 0.15)
		var hop := create_tween()
		var y := player.position.y
		hop.tween_property(player, "position:y", y - 14.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.parallel().tween_property(player, "rotation", 0.3 if i % 2 == 0 else -0.3, 0.18)
		hop.tween_property(player, "position:y", y, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		hop.parallel().tween_property(player, "rotation", 0.0, 0.18)
		hop.tween_property(player, "scale", Vector2(1.3, 0.75), 0.05)
		hop.tween_property(player, "scale", Vector2.ONE, 0.1)
		await hop.finished
	await get_tree().create_timer(0.6).timeout
	_the_end()


## A guard at the edge: hops up and down, furious.
func _rage(g: Node2D) -> void:
	var y := g.position.y
	var t := g.create_tween().set_loops()
	t.tween_interval(randf_range(0.0, 0.2))
	t.tween_property(g, "position:y", y - randf_range(5, 9), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(g, "position:y", y, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## The guard that charged off the edge drops down the gap.
func _fall_off(g: Node2D) -> void:
	var t := g.create_tween().set_parallel()
	t.tween_property(g, "position:y", g.position.y + 260.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(g, "rotation", 6.0, 1.2)
	t.chain().tween_callback(g.queue_free)


# --- 4. The end --------------------------------------------------------------------

func _the_end() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var ui := Control.new()
	ui.theme = THEME
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(ui)
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(black)
	var text := Label.new()
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.text = "the end."
	text.visible_ratio = 0.0
	ui.add_child(text)
	var t := create_tween()
	t.tween_property(black, "color:a", 1.0, 1.0)
	t.tween_property(text, "visible_ratio", 1.0, 0.5)
	t.tween_interval(3.0)
	await t.finished
	get_tree().change_scene_to_file(title_scene)


# --- helpers ------------------------------------------------------------------------

## Player stops moving (and can't be killed) for the rest of the ending.
func _freeze() -> void:
	player.velocity = Vector2.ZERO
	player.set_meta("dying", true)
	player.process_mode = Node.PROCESS_MODE_DISABLED


func _guard_look() -> Node2D:
	var guard := GUARD.instantiate()
	var look: Node2D = guard.get_node("Visual").duplicate()
	guard.free()
	return look


func _debris(at: Vector2) -> void:
	for i in 14:
		var piece := Sprite2D.new()
		piece.texture = SLAB
		piece.region_enabled = true
		piece.region_rect = Rect2(randi_range(0, 10), randi_range(0, 10), randi_range(3, 6), randi_range(3, 5))
		piece.z_index = 5
		add_child(piece)
		var p0 := at + Vector2(randf_range(-20, 20), randf_range(-2, 4))
		var v := Vector2(randf_range(-110, 110), randf_range(-260, -120))
		var spin := randf_range(-12, 12)
		var t := piece.create_tween()
		t.tween_method(func(k: float) -> void:
			piece.position = p0 + v * k + Vector2(0, 450) * k * k
			piece.rotation = spin * k, 0.0, 1.4, 1.4)
		t.tween_callback(piece.queue_free)


func _shake(amount: float) -> void:
	var c := get_viewport().get_camera_2d()
	if c == null:
		return
	var t := c.create_tween()
	for i in 4:
		var a := amount * (1.0 - i / 4.0)
		t.tween_property(c, "offset", Vector2(randf_range(-a, a), randf_range(-a, a)), 0.03)
	t.tween_property(c, "offset", Vector2.ZERO, 0.04)


func _play(stream: AudioStream, pitch: float) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
