class_name MenuAmbience
extends Node

const RAIN := preload("res://assets/music/menu_rain.mp3")
const TUNE := preload("res://assets/music/great_boss.ogg")
const RAIN_DB := 0.0
const TUNE_DB := -10.0
const FADE_IN_TIME := 2.5
const RAIN_OVERLAP := 3.0
const TUNE_FIRST_WAIT := 0.3
const TUNE_REST := 25.0
const LEAVE_FADE_TIME := 1.5
const SILENT_DB := -60.0

var _rain: Array[AudioStreamPlayer] = []
var _rain_now := 0
var _tune: AudioStreamPlayer
var _master := 0.0
var _leaving := false
var _fade: Tween


func _ready() -> void:
	for i in 2:
		_rain.append(_make_player(RAIN))
	if "loop" in TUNE:
		TUNE.set("loop", true)
	_tune = _make_player(TUNE)
	_tune.finished.connect(_on_tune_finished)
	if _leaving:
		queue_free()
		return
	_rain[0].play()
	_fade = create_tween()
	_fade.tween_property(self, "_master", 1.0, FADE_IN_TIME)
	_start_tune_after(TUNE_FIRST_WAIT)


func leave() -> void:
	if _leaving:
		return
	_leaving = true
	if not is_inside_tree():
		return
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "_master", 0.0, LEAVE_FADE_TIME * _master)
	_fade.tween_callback(queue_free)


func _process(_delta: float) -> void:
	var now := _rain[_rain_now]
	var next := _rain[1 - _rain_now]
	var left := RAIN.get_length() - now.get_playback_position()
	if now.playing and left <= RAIN_OVERLAP and not next.playing:
		next.play()
	var mix := 0.0
	if next.playing:
		mix = clampf(1.0 - left / RAIN_OVERLAP, 0.0, 1.0)
		if not now.playing:
			mix = 1.0
	if next.playing and mix >= 1.0:
		now.stop()
		_rain_now = 1 - _rain_now
		mix = 0.0
	var master := linear_to_db(maxf(_master * GameSettings.music, 0.001))
	_rain[_rain_now].volume_db = RAIN_DB + master + linear_to_db(maxf(cos(mix * PI / 2.0), 0.001))
	_rain[1 - _rain_now].volume_db = RAIN_DB + master + linear_to_db(maxf(sin(mix * PI / 2.0), 0.001))
	_tune.volume_db = TUNE_DB + master


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = SILENT_DB
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


func _start_tune_after(wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	if is_instance_valid(_tune) and not _leaving:
		_tune.play()


func _on_tune_finished() -> void:
	_start_tune_after(TUNE_REST)
