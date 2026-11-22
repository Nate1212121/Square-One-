extends Node
## The story beats and the countdown for the climb (put it in game.tscn).
##
##   1. The first `calm_rooms` rooms are calm: no timer.
##   2. Climbing into the next room: once you land, a text box says the warning lines,
##      then the camera drops to the room below where guards bang on the hatch you
##      just came through. Then the timer starts.
##   3. From then on every room has a countdown. Climbing into a new room resets it,
##      and each room gives a bit less time than the last (start_seconds, then
##      seconds_lost_per_room less each room, never below min_seconds). Dying on spikes
##      doesn't reset it.
##   4. Time runs out: the hatch below bursts, the guards fly straight at you
##      (through walls) and it cuts to the execution cutscene, which then restarts
##      the game: back to square one.
##
## Setup: add a Node named StoryDirector to game.tscn and give it this script.
## Rooms are counted with the "rooms" group (room.gd), so it works with the level generator.

const DeathEffect := preload("res://scripts/death_effect.gd")
const GUARD := preload("res://scenes/guard.tscn")
const SLAB := preload("res://assets/sprites/door_slab.png")
const THEME := preload("res://assets/ui/pixel_theme.tres")

@export var calm_rooms := 2                 # rooms before the slimes show up
@export_group("Timer")
@export var start_seconds := 60.0           # the first timed room gets this long...
@export var seconds_lost_per_room := 4.0    # ...each room after it gets this much less...
@export var min_seconds := 25.0             # ...but never less than this (60, 56, 52 ... 28, 25, 25)
@export_group("")
@export var warning_lines := PackedStringArray([
	"oh, you thought this was gonna be a peaceful game?",
	"well you thought wrong."])
@export var banging_slimes := 5             # guards banging on the hatch in the cutscene
@export var bangs := 4                      # how many times each one jumps at it
@export var swarm_size := 26                # guards that fly at you when time runs out
@export var execution_scene := "res://scenes/story/execution.tscn"

@export_group("Sounds")
@export var bang_sound: AudioStream = preload("res://assets/sound effects/bang.wav")
@export var crash_sound: AudioStream = preload("res://assets/sound effects/crash.wav")
@export var tick_sound: AudioStream = preload("res://assets/sound effects/tick.wav")

@export_group("Music")
## Layered chase music: the music file holds 5 layers one after another (layer 1 =
## calmest, layer 5 = most intense). One layer plays at a time and loops between its
## start and end. Which layer plays depends on the seconds left on the countdown; when
## it changes, the new layer picks up at the same spot in the bar and crossfades in.
## No music in the tutorial rooms: layer 1 starts once you've climbed out of the last
## tutorial and the hatch has shut behind you. In the last pitch_from seconds of a
## countdown the music slowly goes sharp.
@export var music: AudioStream = preload("res://assets/music/chase_theme.mp3")
@export var music_volume_db := -4.0
@export var silent_rooms := 2            # never any music in the first this-many rooms (the tutorials)
@export_subgroup("Layer times (seconds into the music file)")
@export var layer_1_start := 0.0
@export var layer_1_end := 8.5
@export var layer_2_start := 8.5
@export var layer_2_end := 17.0
@export var layer_3_start := 17.0
@export var layer_3_end := 25.0
@export var layer_4_start := 25.0
@export var layer_4_end := 44.0
@export var layer_5_start := 44.0
@export var layer_5_end := 62.0
@export_subgroup("When each layer plays (seconds left)")
@export var layer_2_below := 60.0        # layer 1 above this, layer 2 at or below it...
@export var layer_3_below := 45.0        # ...layer 3...
@export var layer_4_below := 30.0        # ...layer 4...
@export var layer_5_below := 15.0        # ...layer 5
@export var layer_fade := 1.0         # crossfade time when the layer changes
@export_subgroup("Going sharp")
@export var pitch_from := 15.0           # the pitch starts rising at this many seconds left...
@export var sharp_semitones := 1.0       # ...and is this many semitones higher at 0 (1 = one semitone sharp)
@export var keep_tempo := true           # true: only the pitch rises; false: it speeds up too (like a tape)
@export_subgroup("")

static var warned := false   # the warning text only shows once (not again after "back to square one")

var player: CharacterBody2D
var room: Node2D             # the room the player is in
var rooms_seen := 0
var _visited := {}           # rooms already counted (dropping back into one doesn't count again)
var time_left := 0.0
var running := false         # the countdown is going
var timed_rooms := 0         # how many rooms have had a countdown so far
var busy := false            # a cutscene is playing
var _key := false            # a key was pressed (skips the wait after a text line)
var _music_now: AudioStreamPlayer    # plays the current layer (see the Music settings)
var _music_old: AudioStreamPlayer    # the previous layer, fading out
var _layer := 0                      # current layer, 1-5 (0 = no music yet)
var _old_layer := 0
var _fade := 1.0                     # 0 -> 1 while the current layer fades in
var _pitch_fx: AudioEffectPitchShift
var _music_over := false             # time ran out: the music stays off

var timer_label: Label
var text_box: PanelContainer
var text_label: Label


func _ready() -> void:
	player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	var gen := get_tree().root.find_child("LevelGenerator", true, false)
	if gen and "tutorial_rooms" in gen:
		calm_rooms = maxi(calm_rooms, gen.tutorial_rooms.size())   # no timer during the tutorials
		silent_rooms = maxi(silent_rooms, gen.tutorial_rooms.size())   # and no music (however many tutorials there are)
	_make_hud()   # the music starts after the tutorials (_update_music)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	# Which room are we in? A new one = we just climbed up.
	var here := _room_at(player.global_position)
	if here and here != room and not _visited.has(here):   # only rooms we haven't been in yet
		_visited[here] = true
		room = here
		rooms_seen += 1
		if running:
			_start_countdown()
		elif rooms_seen == calm_rooms + 1 and not busy:
			_warning()
	if running:
		var before := ceili(time_left)
		time_left = maxf(time_left - delta, 0.0)
		_show_time()
		if ceili(time_left) != before and time_left <= 10.0 and tick_sound:
			_play(tick_sound, 1.0)
		if time_left <= 0.0:
			_time_up()
	_update_music(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_key = true


# --- 2. The slimes show up ---------------------------------------------------------

func _warning() -> void:
	busy = true
	# Wait until they've landed in the new room (not mid-throw or mid-death)
	while not (player.is_on_floor() and Engine.time_scale == 1.0 and not DeathEffect.is_dying(player)):
		await get_tree().physics_frame
	_freeze(true)
	if not warned:
		warned = true
		await _wait(0.4)
		for line in warning_lines:
			await _say(line)
	await _bang_on_hatch()
	_freeze(false)
	_start_countdown()
	running = true   # the chase is on: the music starts
	timer_label.show()
	timer_label.scale = Vector2(1.6, 1.6)
	create_tween().tween_property(timer_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	busy = false


## The camera drops to the room below: guards jump at the hatch you came through.
func _bang_on_hatch() -> void:
	var rect: Rect2 = room.get_world_rect()
	var x := _hatch_x(room)
	var ceiling := rect.end.y + 16.0                          # underside of the hatch, seen from below
	var floor_y := _floor_under(Vector2(x, rect.end.y + 20.0), rect.end.y + 200.0)
	var cam := get_viewport().get_camera_2d()
	var look := Node2D.new()
	_world().add_child(look)
	look.global_position = Vector2(x, rect.end.y + 112.0)
	var old_target: Node2D = cam.get("target") if cam else null
	if cam and "target" in cam:
		cam.target = look
	await _wait(0.6)
	var slimes: Array[Node2D] = []
	var up := 0.32
	for i in banging_slimes:
		var s := _guard(Vector2(x + (i - (banging_slimes - 1) / 2.0) * 12.0, floor_y - 6.0))
		slimes.append(s)
		var t := s.create_tween()
		t.tween_interval(i * 0.13)
		for b in bangs:
			t.tween_property(s, "global_position:y", ceiling + 10.0, up).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.tween_callback(_thud)
			t.tween_property(s, "global_position:y", floor_y - 6.0, up).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _wait(banging_slimes * 0.13 + bangs * up * 2.0 + 0.3)
	if cam and "target" in cam:
		cam.target = old_target if old_target else player
	await _wait(0.5)
	for s in slimes:
		s.queue_free()
	look.queue_free()


func _thud() -> void:
	_play(bang_sound, randf_range(0.85, 1.1))
	_shake(3.0)
	for hatch in _hatches_at_boundary():
		if not hatch.has_meta("rest_y"):
			hatch.set_meta("rest_y", hatch.position.y)
		var rest: float = hatch.get_meta("rest_y")
		var t := hatch.create_tween()
		t.tween_property(hatch, "position:y", rest - 1.0, 0.04)
		t.tween_property(hatch, "position:y", rest, 0.08)


# --- 4. Time's up ------------------------------------------------------------------

func _time_up() -> void:
	running = false
	busy = true
	_stop_music()   # the music cuts out as the hatch bursts
	while DeathEffect.is_dying(player):
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	_freeze(true)
	var flash := timer_label.create_tween().set_loops(6)
	flash.tween_property(timer_label, "modulate:a", 0.2, 0.08)
	flash.tween_property(timer_label, "modulate:a", 1.0, 0.08)
	# The hatch below bursts
	var rect: Rect2 = room.get_world_rect()
	var at := Vector2(_hatch_x(room), rect.end.y - 8.0)
	_burst_hatch(at)
	_play(crash_sound, 1.0)
	_shake(7.0)
	await _wait(0.35)
	# ...and the guards fly straight at you, through anything
	var target := player.global_position
	var first := true
	for i in swarm_size:
		var from := at + Vector2(randf_range(-28, 28), randf_range(6, 60))
		var s := _guard(from)
		s.z_index = 60
		var bend := Vector2(randf_range(-90, 90), randf_range(-40, 20))
		var pile := target + Vector2(randf_range(-9, 9), randf_range(-9, 7))
		var time := randf_range(0.55, 0.85) * clampf(from.distance_to(target) / 150.0, 0.6, 1.6)
		var t := s.create_tween()
		t.tween_method(func(k: float) -> void:
			# curve from the hatch to the player (quadratic bezier), speeding up
			var mid := (from + pile) / 2.0 + bend
			s.global_position = from.lerp(mid, k).lerp(mid.lerp(pile, k), k)
			s.rotation = k * TAU * 1.5, 0.0, 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(func() -> void:
			s.rotation = 0.0
			_play(bang_sound, randf_range(1.2, 1.5))
			_shake(2.0))
		if first:
			first = false
			t.tween_callback(_caught)
		await _wait(0.05)


## The first slime reached the player: flash, then the execution cutscene.
func _caught() -> void:
	await _wait(0.9)
	var white := ColorRect.new()
	white.color = Color(1, 1, 1, 0)
	white.set_anchors_preset(Control.PRESET_FULL_RECT)
	timer_label.get_parent().add_child(white)
	var t := white.create_tween()
	t.tween_property(white, "color:a", 1.0, 0.12)
	t.tween_property(white, "color", Color.BLACK, 0.25)
	await t.finished
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(execution_scene)


## Hide the hatch under the player and throw its pieces up into the room.
func _burst_hatch(at: Vector2) -> void:
	for hatch in _hatches_at_boundary():
		hatch.hide()
		hatch.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in hatch.find_children("*", "CollisionShape2D", true, false):
			shape.set_deferred("disabled", true)
	for i in 14:
		var piece := Sprite2D.new()
		piece.texture = SLAB
		piece.region_enabled = true
		piece.region_rect = Rect2(randi_range(0, 10), randi_range(0, 10), randi_range(3, 6), randi_range(3, 5))
		piece.z_index = 55
		_world().add_child(piece)
		var p0 := at + Vector2(randf_range(-22, 22), randf_range(-2, 4))
		var v := Vector2(randf_range(-110, 110), randf_range(-260, -120))
		var spin := randf_range(-12, 12)
		var t := piece.create_tween()
		t.tween_method(func(k: float) -> void:
			piece.global_position = p0 + v * k + Vector2(0, 450) * k * k
			piece.rotation = spin * k, 0.0, 1.4, 1.4)
		t.tween_callback(piece.queue_free)


# --- music --------------------------------------------------------------------------

## Every frame: starts the music once the tutorials are behind you, picks the layer
## from the seconds left (layer 1 before the countdown), keeps each layer looping
## inside its own part of the file, crossfades between layers, and makes the music go
## sharp in the last pitch_from seconds.
func _update_music(delta: float) -> void:
	if music == null or _music_over:
		return
	if _music_now == null:
		if not _music_may_start():
			return
		_start_music()
	var want := _layer_for(time_left) if running else 1
	if want != _layer:
		_switch_layer(want)
	_keep_in_layer(_music_now, _layer)
	_fade = minf(_fade + delta / maxf(layer_fade, 0.001), 1.0)
	# equal-power crossfade: the overall loudness stays even while it shifts
	_music_now.volume_db = music_volume_db + linear_to_db(maxf(sin(_fade * PI / 2.0), 0.0001))
	if _music_old.playing:
		if _fade >= 1.0:
			_music_old.stop()
		else:
			_keep_in_layer(_music_old, _old_layer)
			_music_old.volume_db = music_volume_db + linear_to_db(maxf(cos(_fade * PI / 2.0), 0.0001))
	# Going sharp: normal at pitch_from seconds left, sharp_semitones higher at 0
	var k := clampf(inverse_lerp(pitch_from, 0.0, time_left), 0.0, 1.0) if running and pitch_from > 0.0 else 0.0
	var pitch := pow(2.0, sharp_semitones * k / 12.0)
	_pitch_fx.pitch_scale = pitch if keep_tempo else 1.0
	_music_now.pitch_scale = 1.0 if keep_tempo else pitch
	_music_old.pitch_scale = _music_now.pitch_scale


## True once you're in the first room after the tutorials and its entrance hatch has
## slid shut behind you (right away if that room has no hatch).
func _music_may_start() -> bool:
	if running:
		return true
	if room == null or rooms_seen <= silent_rooms:
		return false
	var hatch := room.get_node_or_null("EntranceHatch")
	if hatch == null or hatch.get("_passed") == null:
		return true
	return hatch.get("_passed") and not hatch.get("is_open")


func _start_music() -> void:
	var bus := _music_bus()
	_music_now = _music_layer(bus)
	_music_old = _music_layer(bus)
	_layer = 0


## Change to another layer. The new one starts as far into its loop as the old one
## was (so the beat lines up) and crossfades in. The very first layer just starts.
func _switch_layer(to: int) -> void:
	var at := _layer_start(to)
	if _layer != 0:
		var into := _music_now.get_playback_position() - _layer_start(_layer)
		at += fposmod(into, _layer_length(to))
		var swap := _music_old
		_music_old = _music_now
		_music_now = swap
		_old_layer = _layer
		_fade = 0.0
	else:
		_fade = 1.0
	_layer = to
	_music_now.play(at)


## Past the end of its layer? Jump back to the layer's start (keeping the overshoot).
func _keep_in_layer(p: AudioStreamPlayer, layer: int) -> void:
	var start := _layer_start(layer)
	var end := _layer_end(layer)
	var pos := p.get_playback_position()
	if end > start and pos >= end:
		p.seek(start + fposmod(pos - end, end - start))


## Layer 1 above layer_2_below seconds left, then 2, 3, 4, and 5 at layer_5_below or less.
func _layer_for(seconds_left: float) -> int:
	if seconds_left <= layer_5_below:
		return 5
	if seconds_left <= layer_4_below:
		return 4
	if seconds_left <= layer_3_below:
		return 3
	if seconds_left <= layer_2_below:
		return 2
	return 1


func _layer_start(layer: int) -> float:
	return [layer_1_start, layer_2_start, layer_3_start, layer_4_start, layer_5_start][clampi(layer, 1, 5) - 1]


func _layer_end(layer: int) -> float:
	var end: float = [layer_1_end, layer_2_end, layer_3_end, layer_4_end, layer_5_end][clampi(layer, 1, 5) - 1]
	var length := music.get_length()
	return minf(end, length - 0.02) if length > 0.0 else end   # never let the file run out and wrap to 0


func _layer_length(layer: int) -> float:
	return maxf(_layer_end(layer) - _layer_start(layer), 0.01)


func _stop_music() -> void:
	for layer in [_music_now, _music_old]:
		if layer:
			layer.queue_free()
	_music_now = null
	_music_old = null
	_layer = 0
	_music_over = true
	if _pitch_fx:
		_pitch_fx.pitch_scale = 1.0


func _music_layer(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = music
	p.bus = bus
	p.volume_db = music_volume_db
	# Web builds default to "sample" playback, which ignores bus effects (the pitch
	# shift) and seeking (the layer loops), so the music came out silent. Stream
	# playback works the same as on desktop.
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(p)
	return p


## The "Music" audio bus, with a pitch-shift effect used for going sharp without
## speeding up. It's defined in res://default_bus_layout.tres (Audio tab at the bottom
## of the editor). Keep it there: in web builds, creating a bus or effect while the game
## runs silences every sound effect played after it (the guards banging on the hatch).
## The code below is only a fallback in case the bus or effect gets deleted.
func _music_bus() -> String:
	var i := AudioServer.get_bus_index("Music")
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Music")
		AudioServer.set_bus_send(i, "Master")
	for e in AudioServer.get_bus_effect_count(i):
		if AudioServer.get_bus_effect(i, e) is AudioEffectPitchShift:
			_pitch_fx = AudioServer.get_bus_effect(i, e)
	if _pitch_fx == null:
		_pitch_fx = AudioEffectPitchShift.new()
		AudioServer.add_bus_effect(i, _pitch_fx)
	return "Music"


# --- helpers ------------------------------------------------------------------------

## The climb is over (the top of the tower, scripts/story/ending.gd): no more countdown.
func end_countdown() -> void:
	running = false
	timer_label.hide()


## A fresh countdown for the room we just reached: less time the higher we've climbed.
func _start_countdown() -> void:
	time_left = maxf(start_seconds - seconds_lost_per_room * timed_rooms, min_seconds)
	timed_rooms += 1


func _freeze(on: bool) -> void:
	# While frozen for a cutscene nothing can kill the player: DeathEffect.kill skips a
	# player marked "dying", so a guard or bullet can't start a death mid-cutscene.
	if on:
		player.velocity = Vector2.ZERO
		player.set_meta("dying", true)
	elif player.has_meta("dying"):
		player.remove_meta("dying")
	player.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


## One line in the text box, typed out; stays until a key or 1.8 s.
func _say(line: String) -> void:
	text_label.text = line
	text_label.visible_ratio = 0.0
	text_box.show()
	var t := create_tween()
	t.tween_property(text_label, "visible_ratio", 1.0, line.length() * 0.035)
	await t.finished
	_key = false
	var left := 1.8
	while left > 0.0 and not _key:
		left -= get_process_delta_time()
		await get_tree().process_frame
	text_box.hide()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _show_time() -> void:
	var secs := ceili(time_left)
	timer_label.text = "%d:%02d" % [secs / 60, secs % 60]
	var urgent := time_left <= 10.0
	timer_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3) if urgent else Color(1, 1, 1))
	if urgent:
		var pulse := 1.0 + 0.15 * maxf(0.0, fmod(time_left, 1.0) * 2.0 - 1.0)
		timer_label.scale = Vector2(pulse, pulse)


func _room_at(point: Vector2) -> Node2D:
	for r in get_tree().get_nodes_in_group("rooms"):
		if r.get_world_rect().has_point(point):
			return r
	return null


## Middle of the room's floor opening (its EntranceHatch / Entrance marker).
func _hatch_x(r: Node2D) -> float:
	var hatch := r.get_node_or_null("EntranceHatch") as Node2D
	if hatch:
		var tiles = hatch.get("size_tiles")
		return hatch.global_position.x + (tiles if tiles != null else 3) * 8.0
	var marker := r.get_node_or_null("Entrance") as Node2D
	if marker:
		return marker.global_position.x
	return r.get_world_rect().get_center().x


## The hatch(es) between this room and the one below (this room's EntranceHatch and the
## room below's ExitHatch).
func _hatches_at_boundary() -> Array[Node2D]:
	var found: Array[Node2D] = []
	var hatch := room.get_node_or_null("EntranceHatch") as Node2D
	if hatch:
		found.append(hatch)
	var below := _room_at(Vector2(_hatch_x(room), room.get_world_rect().end.y + 8.0))
	if below:
		var exit := below.get_node_or_null("ExitHatch") as Node2D
		if exit:
			found.append(exit)
	return found


## First floor straight down from `from` (world layer); `fallback` if there's none.
func _floor_under(from: Vector2, fallback: float) -> float:
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 220), 1)
	var hit := player.get_world_2d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else fallback


func _guard(at: Vector2) -> Node2D:
	var s := _guard_look()
	s.z_index = 40
	_world().add_child(s)
	s.global_position = at
	return s


## The guard's look (scenes/guard.tscn's Visual), without its brain: a puppet for cutscenes.
func _guard_look() -> Node2D:
	var guard := GUARD.instantiate()
	var look: Node2D = guard.get_node("Visual").duplicate()
	guard.free()
	return look


func _world() -> Node:
	return player.get_parent()


func _shake(amount: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var t := cam.create_tween()
	for i in 4:
		var a := amount * (1.0 - i / 4.0)
		t.tween_property(cam, "offset", Vector2(randf_range(-a, a), randf_range(-a, a)), 0.03)
	t.tween_property(cam, "offset", Vector2.ZERO, 0.04)


func _play(stream: AudioStream, pitch: float) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _make_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var ui := Control.new()
	ui.theme = THEME
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	# The countdown, top middle
	timer_label = Label.new()
	timer_label.add_theme_font_size_override("font_size", 30)   # PIXY is crisp at 10, 20, 30, 40
	timer_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	timer_label.add_theme_constant_override("shadow_offset_x", 3)
	timer_label.add_theme_constant_override("shadow_offset_y", 3)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.size = Vector2(120, 32)
	timer_label.position = Vector2(200 - 60, 2)
	timer_label.pivot_offset = Vector2(60, 16)
	timer_label.hide()
	ui.add_child(timer_label)
	# The text box, top middle
	text_box = PanelContainer.new()
	text_box.position = Vector2(40, 12)
	text_box.custom_minimum_size = Vector2(320, 0)
	text_box.hide()
	ui.add_child(text_box)
	text_label = Label.new()
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_box.add_child(text_label)
