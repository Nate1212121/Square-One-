class_name LayeredMusic
extends Node

const CALM := preload("res://assets/music/the_italian_heist.ogg")
const CHASE := preload("res://assets/music/drum_and_bass.ogg")
const CALM_DB := -6.0
const CHASE_DB := -11.0
const FADE_TIME := 1.2

const RUSH_FROM := 20.0
const RUSH_SPEEDUP := 0.2

var _now: AudioStreamPlayer
var _old: AudioStreamPlayer
var _track: AudioStream
var _fade := 1.0
var _over := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_started() -> bool:
	return _now != null


func start() -> void:
	if _now != null or _over:
		return
	for track in [CALM, CHASE]:
		if "loop" in track:
			track.loop = true
	_now = _make_player()
	_old = _make_player()
	_play(CALM, true)


func update(delta: float, counting_down: bool, seconds_left: float) -> void:
	if _now == null:
		return
	var want: AudioStream = CHASE if counting_down else CALM
	if want != _track:
		_play(want, false)
	_fade = minf(_fade + delta / maxf(FADE_TIME, 0.001), 1.0)
	_now.volume_db = _db_of(_track) + linear_to_db(maxf(sin(_fade * PI / 2.0), 0.0001))
	if _old.playing:
		if _fade >= 1.0:
			_old.stop()
		else:
			_old.volume_db = _db_of(_old.stream) + linear_to_db(maxf(cos(_fade * PI / 2.0), 0.0001))
	_update_speed(counting_down, seconds_left)


func stop_for_good() -> void:
	for player in [_now, _old]:
		if player:
			player.queue_free()
	_now = null
	_old = null
	_over = true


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
	return CHASE_DB if track == CHASE else CALM_DB


func _update_speed(counting_down: bool, seconds_left: float) -> void:
	var rush := 0.0
	if counting_down:
		rush = clampf(inverse_lerp(RUSH_FROM, 0.0, seconds_left), 0.0, 1.0)
	_now.pitch_scale = 1.0 + RUSH_SPEEDUP * rush
	_old.pitch_scale = _now.pitch_scale


func _make_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"Music"
	if OS.has_feature("web"):
		player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	else:
		player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player
