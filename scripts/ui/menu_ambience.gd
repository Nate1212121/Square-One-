class_name MenuAmbience
extends Node
# The title screen's sound: rain on the city at night under the menu music, "Great Boss"
# (Spring Spring, CC0; the user's pick, 2026-12-04), looping without a break.
# It lives on the tree root, not in the title screen, so when the title screen goes (Play) it
# can carry on into the next scene and fade away there: the title screen calls leave().
# The files and their credits are in res://assets/music/ (CREDITS.md).

const RAIN := preload("res://assets/music/menu_rain.mp3")
const TUNE := preload("res://assets/music/great_boss.ogg")
const RAIN_DB := 0.0             # (the rain file is already evened out: about -24 LUFS, a bit under the chase music)
const TUNE_DB := -10.0           # the music over the rain (the file is mastered loud: about -9 LUFS)
const FADE_IN_TIME := 2.5        # everything fades in when the title screen opens
const RAIN_OVERLAP := 3.0        # seconds the rain's end and its next start overlap, so the loop has no gap
const TUNE_FIRST_WAIT := 0.3     # the music starts almost at once (with the fade-in)
const TUNE_REST := 25.0          # only rain for this long between plays of the tune
const LEAVE_FADE_TIME := 1.5     # fade-out after Play is pressed (it plays on over the next scene)
const SILENT_DB := -60.0

var _rain: Array[AudioStreamPlayer] = []   # two players that take turns, crossfading
var _rain_now := 0                         # the one playing the main part of the loop
var _tune: AudioStreamPlayer
var _master := 0.0                         # 0 -> 1 fade in, 1 -> 0 fade out (leave())
var _leaving := false
var _fade: Tween


func _ready() -> void:
	for i in 2:
		_rain.append(_make_player(RAIN))
	if "loop" in TUNE:
		TUNE.set("loop", true)   # (the menu music loops without a break: it never sends finished)
	_tune = _make_player(TUNE)
	_tune.finished.connect(_on_tune_finished)
	if _leaving:
		queue_free()   # the title screen was already gone
		return
	_rain[0].play()
	_fade = create_tween()
	_fade.tween_property(self, "_master", 1.0, FADE_IN_TIME)
	_start_tune_after(TUNE_FIRST_WAIT)


# Fade out (over whatever scene comes next), then go.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	if not is_inside_tree():
		return   # not started yet: _ready frees it
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "_master", 0.0, LEAVE_FADE_TIME * _master)
	_fade.tween_callback(queue_free)


func _process(_delta: float) -> void:
	# Near the end of the rain, the other player starts it again from the top, and the two
	# crossfade over RAIN_OVERLAP seconds (equal power, so the rain doesn't dip in the middle).
	var now := _rain[_rain_now]
	var next := _rain[1 - _rain_now]
	var left := RAIN.get_length() - now.get_playback_position()
	if now.playing and left <= RAIN_OVERLAP and not next.playing:
		next.play()
	var mix := 0.0   # 0 = all `now`, 1 = all `next`
	if next.playing:
		mix = clampf(1.0 - left / RAIN_OVERLAP, 0.0, 1.0)
		if not now.playing:
			mix = 1.0
	if next.playing and mix >= 1.0:
		now.stop()
		_rain_now = 1 - _rain_now
		mix = 0.0
	var master := linear_to_db(maxf(_master * GameSettings.music, 0.001))   # (they play on Master: the "music" slider scales them here)
	_rain[_rain_now].volume_db = RAIN_DB + master + linear_to_db(maxf(cos(mix * PI / 2.0), 0.001))
	_rain[1 - _rain_now].volume_db = RAIN_DB + master + linear_to_db(maxf(sin(mix * PI / 2.0), 0.001))
	_tune.volume_db = TUNE_DB + master


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = SILENT_DB
	# Web builds default to "sample" playback, where the playback position (used for the
	# rain's crossfade) isn't reliable; stream playback is.
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


func _start_tune_after(wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	if is_instance_valid(_tune) and not _leaving:
		_tune.play()


func _on_tune_finished() -> void:
	_start_tune_after(TUNE_REST)
