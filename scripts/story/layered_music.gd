class_name LayeredMusic
extends Node
# The layered chase music. The music file holds 5 layers one after another (layer 1 =
# calmest, 5 = most intense); one layer loops at a time, picked from the seconds left.

const MUSIC := preload("res://assets/music/chase_theme.mp3")
const VOLUME_DB := -4.0

# Where each layer starts and ends in the music file (seconds). Index 0 = layer 1.
const LAYER_STARTS := [0.0, 8.5, 17.0, 25.0, 44.0]
const LAYER_ENDS := [8.5, 17.0, 25.0, 44.0, 62.0]

# Which layer plays: layer 1 above 60 seconds left, layer 2 at 60 or less, and so on.
const LAYER_2_BELOW := 60.0
const LAYER_3_BELOW := 45.0
const LAYER_4_BELOW := 30.0
const LAYER_5_BELOW := 15.0
const FADE_TIME := 1.0           # crossfade time when the layer changes

# Going sharp: from PITCH_FROM seconds left the pitch rises, SHARP_SEMITONES higher at 0.
const PITCH_FROM := 15.0
const SHARP_SEMITONES := 1.0
const KEEP_TEMPO := true         # true: only the pitch rises; false: it speeds up too (like a tape)

var _now: AudioStreamPlayer      # plays the current layer
var _old: AudioStreamPlayer      # the previous layer, fading out
var _layer := 0                  # current layer, 1-5 (0 = nothing playing yet)
var _old_layer := 0
var _fade := 1.0                 # 0 -> 1 while the current layer fades in
var _pitch_fx: AudioEffectPitchShift
var _over := false               # stop_for_good() was called: the music stays off


func _ready() -> void:
	# The music plays on while the game is paused (the pause menu), so its volume can be
	# set by ear. Its players are children, so they keep going too.
	process_mode = Node.PROCESS_MODE_ALWAYS


# While paused, update() isn't called (the countdown is frozen), so keep each playing
# layer looping here. Layer changes, the crossfade and the pitch wait for the game.
func _process(_delta: float) -> void:
	if _now == null or not get_tree().paused:
		return
	_keep_in_layer(_now, _layer)
	if _old.playing:
		_keep_in_layer(_old, _old_layer)


func is_started() -> bool:
	return _now != null


func start() -> void:
	if _now != null or _over:
		return
	var bus := _music_bus()
	_now = _make_player(bus)
	_old = _make_player(bus)
	_layer = 0


# Call every physics frame. counting_down is false before the countdown (then layer 1 plays).
func update(delta: float, counting_down: bool, seconds_left: float) -> void:
	if _now == null:
		return
	var want := 1
	if counting_down:
		want = _layer_for(seconds_left)
	if want != _layer:
		_switch_layer(want)
	_keep_in_layer(_now, _layer)

	# Equal-power crossfade: the overall loudness stays even while it shifts
	_fade = minf(_fade + delta / maxf(FADE_TIME, 0.001), 1.0)
	_now.volume_db = VOLUME_DB + linear_to_db(maxf(sin(_fade * PI / 2.0), 0.0001))
	if _old.playing:
		if _fade >= 1.0:
			_old.stop()
		else:
			_keep_in_layer(_old, _old_layer)
			_old.volume_db = VOLUME_DB + linear_to_db(maxf(cos(_fade * PI / 2.0), 0.0001))

	_update_pitch(counting_down, seconds_left)


# Time ran out: the music cuts out and never comes back.
func stop_for_good() -> void:
	for player in [_now, _old]:
		if player:
			player.queue_free()
	_now = null
	_old = null
	_layer = 0
	_over = true
	if _pitch_fx:
		_pitch_fx.pitch_scale = 1.0


# Normal pitch at PITCH_FROM seconds left, SHARP_SEMITONES higher at 0.
func _update_pitch(counting_down: bool, seconds_left: float) -> void:
	var sharpness := 0.0
	if counting_down and PITCH_FROM > 0.0:
		sharpness = clampf(inverse_lerp(PITCH_FROM, 0.0, seconds_left), 0.0, 1.0)
	var pitch := pow(2.0, SHARP_SEMITONES * sharpness / 12.0)
	if KEEP_TEMPO:
		_pitch_fx.pitch_scale = pitch
		_now.pitch_scale = 1.0
	else:
		_pitch_fx.pitch_scale = 1.0
		_now.pitch_scale = pitch
	_old.pitch_scale = _now.pitch_scale


# Changes to another layer. The new one starts as far into its loop as the old one
# was (so the beat lines up) and crossfades in. The very first layer just starts.
func _switch_layer(to: int) -> void:
	var at := _layer_start(to)
	if _layer != 0:
		var into := _now.get_playback_position() - _layer_start(_layer)
		at += fposmod(into, _layer_length(to))
		var swap := _old
		_old = _now
		_now = swap
		_old_layer = _layer
		_fade = 0.0
	else:
		_fade = 1.0
	_layer = to
	_now.play(at)


# Past the end of its layer? Jump back to the layer's start (keeping the overshoot).
func _keep_in_layer(player: AudioStreamPlayer, layer: int) -> void:
	var start := _layer_start(layer)
	var end := _layer_end(layer)
	var pos := player.get_playback_position()
	if end > start and pos >= end:
		player.seek(start + fposmod(pos - end, end - start))


func _layer_for(seconds_left: float) -> int:
	if seconds_left <= LAYER_5_BELOW:
		return 5
	if seconds_left <= LAYER_4_BELOW:
		return 4
	if seconds_left <= LAYER_3_BELOW:
		return 3
	if seconds_left <= LAYER_2_BELOW:
		return 2
	return 1


func _layer_start(layer: int) -> float:
	return LAYER_STARTS[clampi(layer, 1, 5) - 1]


func _layer_end(layer: int) -> float:
	var end: float = LAYER_ENDS[clampi(layer, 1, 5) - 1]
	var length := MUSIC.get_length()
	# Never let the file run out and wrap back to 0
	if length > 0.0:
		return minf(end, length - 0.02)
	return end


func _layer_length(layer: int) -> float:
	return maxf(_layer_end(layer) - _layer_start(layer), 0.01)


func _make_player(bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = MUSIC
	player.bus = bus
	player.volume_db = VOLUME_DB
	# Web builds default to "sample" playback, which ignores bus effects (the pitch
	# shift) and seeking (the layer loops), so the music came out silent there.
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


# The "Music" bus with its pitch-shift effect comes from res://default_bus_layout.tres.
# Keep it there: on the web, creating a bus or effect while the game runs silences the
# sound effects played after it. This code is only a fallback if it gets deleted.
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
