class_name LayeredMusic
extends Node

const CALM := preload("res://assets/music/running_out_of_time.ogg")
const PENTHOUSE := preload("res://assets/music/slay_the_evil.ogg")
const CHASE := preload("res://assets/music/drum_and_bass.ogg")
const CALM_DB := -14.5
const PENTHOUSE_DB := -12.5
const CHASE_DB := -11.0
const FADE_TIME := 1.2

const PITCH_FROM := 15.0
const SHARP_SEMITONES := 2.0
const KEEP_TEMPO := true

var _now: AudioStreamPlayer
var _old: AudioStreamPlayer
var _track: AudioStream
var _fade := 1.0
var _pitch_fx: AudioEffectPitchShift
var in_penthouse := false
var _over := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	if _pitch_fx:
		_pitch_fx.pitch_scale = 1.0


func is_started() -> bool:
	return _now != null


func start() -> void:
	if _now != null or _over:
		return
	var bus := _music_bus()
	_now = _make_player(bus)
	_old = _make_player(bus)
	_play(CALM, true)


func update(delta: float, counting_down: bool, seconds_left: float) -> void:
	if _now == null:
		return
	var want: AudioStream = CHASE if counting_down else (PENTHOUSE if in_penthouse else CALM)
	if want != _track:
		_play(want, false)
	_fade = minf(_fade + delta / maxf(FADE_TIME, 0.001), 1.0)
	_now.volume_db = _db_of(_track) + linear_to_db(maxf(sin(_fade * PI / 2.0), 0.0001))
	if _old.playing:
		if _fade >= 1.0:
			_old.stop()
		else:
			_old.volume_db = _db_of(_old.stream) + linear_to_db(maxf(cos(_fade * PI / 2.0), 0.0001))
	_update_pitch(counting_down, seconds_left)


func stop_for_good() -> void:
	for player in [_now, _old]:
		if player:
			player.queue_free()
	_now = null
	_old = null
	_over = true
	if _pitch_fx:
		_pitch_fx.pitch_scale = 1.0


func _play(track: AudioStream, at_once: bool) -> void:
	if not at_once:
		var swap := _old
		_old = _now
		_now = swap
		_fade = 0.0
	else:
		_fade = 1.0
	_track = track
	_now.stream = track
	_now.volume_db = _db_of(track) if at_once else -60.0
	_now.play()


func _db_of(track: AudioStream) -> float:
	if track == CHASE:
		return CHASE_DB
	if track == PENTHOUSE:
		return PENTHOUSE_DB
	return CALM_DB


func _update_pitch(counting_down: bool, seconds_left: float) -> void:
	var web := OS.has_feature("web")
	if _pitch_fx == null and not web:
		return
	var sharpness := 0.0
	if counting_down and PITCH_FROM > 0.0:
		sharpness = clampf(inverse_lerp(PITCH_FROM, 0.0, seconds_left), 0.0, 1.0)
	var pitch := pow(2.0, SHARP_SEMITONES * sharpness / 12.0)
	if KEEP_TEMPO and not web:
		_pitch_fx.pitch_scale = pitch
		_now.pitch_scale = 1.0
	else:
		if _pitch_fx:
			_pitch_fx.pitch_scale = 1.0
		_now.pitch_scale = pitch
	_old.pitch_scale = _now.pitch_scale


func _make_player(bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	if OS.has_feature("web"):
		player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		add_child(player)
		return player
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


func _music_bus() -> String:
	for track in [CALM, CHASE]:
		if "loop" in track:
			track.loop = true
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
