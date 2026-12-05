class_name LayeredMusic
extends Node
# The game's music (2026-12-04, the user's picks): looping tracks on the "Music" bus.
#   CALM       "Running Out of Time" (Eric Matyas, CC-BY 3.0): the tutorial, the award hall and
#              the Council's lobby, before the steal
#   PENTHOUSE  "Slay The Evil" (HydroGene, CC0): the gold penthouse rooms, the trophy room too,
#              until the trophy is taken (StoryDirector sets in_penthouse from the room Dad is in)
#   CHASE      "Drum and bass" (bertsz, CC0): from the trophy steal on, while the countdown runs.
#              In the last PITCH_FROM seconds it goes sharp, more and more.
# They crossfade into each other when the room or the alarm changes which one plays (all from
# OpenGameArt: credits in assets/music/CREDITS.md). The title screen's tune is in menu_ambience.gd.
# (StoryDirector drives it: start(), update() every physics frame, stop_for_good() at time up.)

const CALM := preload("res://assets/music/running_out_of_time.ogg")
const PENTHOUSE := preload("res://assets/music/slay_the_evil.ogg")
const CHASE := preload("res://assets/music/drum_and_bass.ogg")
# Levels (the files' own loudness measured: -11.4, -11.8 and -9.7 LUFS): calm quietest, the chase loudest
const CALM_DB := -14.5
const PENTHOUSE_DB := -12.5
const CHASE_DB := -11.0
const FADE_TIME := 1.2           # crossfade from one track to the other (seconds)

# Going sharp: from PITCH_FROM seconds left the pitch rises, SHARP_SEMITONES higher at 0.
const PITCH_FROM := 15.0
const SHARP_SEMITONES := 2.0
const KEEP_TEMPO := true         # true: only the pitch rises; false: it speeds up too (like a tape)

var _now: AudioStreamPlayer      # the track playing (fading in)
var _old: AudioStreamPlayer      # the one fading out
var _track: AudioStream          # what _now plays
var _fade := 1.0                 # 0 -> 1 while _now fades in
var _pitch_fx: AudioEffectPitchShift
var in_penthouse := false       # Dad is in one of the gold penthouse rooms (StoryDirector sets it)
var _over := false               # stop_for_good() was called: the music stays off


func _ready() -> void:
	# The music plays on while the game is paused (the pause menu), so its volume can be set
	# by ear. Its players are children, so they keep going too.
	process_mode = Node.PROCESS_MODE_ALWAYS


# Leaving the game (quit to the title in a room's last seconds): the Music bus's pitch goes
# back to normal.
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


# Call every physics frame. counting_down: the chase is on (the countdown is running).
func update(delta: float, counting_down: bool, seconds_left: float) -> void:
	if _now == null:
		return
	var want: AudioStream = CHASE if counting_down else (PENTHOUSE if in_penthouse else CALM)
	if want != _track:
		_play(want, false)
	_fade = minf(_fade + delta / maxf(FADE_TIME, 0.001), 1.0)
	# Equal-power crossfade: the overall loudness stays even while it shifts
	_now.volume_db = _db_of(_track) + linear_to_db(maxf(sin(_fade * PI / 2.0), 0.0001))
	if _old.playing:
		if _fade >= 1.0:
			_old.stop()
		else:
			_old.volume_db = _db_of(_old.stream) + linear_to_db(maxf(cos(_fade * PI / 2.0), 0.0001))
	_update_pitch(counting_down, seconds_left)


# Time ran out: the music cuts out and never comes back.
func stop_for_good() -> void:
	for player in [_now, _old]:
		if player:
			player.queue_free()
	_now = null
	_old = null
	_over = true
	if _pitch_fx:
		_pitch_fx.pitch_scale = 1.0


# Switches to `track`: the old one fades out as it fades in (or it just starts, the first time).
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


# Normal pitch at PITCH_FROM seconds left, SHARP_SEMITONES higher at 0.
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
	else:   # (on the web the music plays as samples, which skip bus effects: speed it up like a tape)
		if _pitch_fx:
			_pitch_fx.pitch_scale = 1.0
		_now.pitch_scale = pitch
	_old.pitch_scale = _now.pitch_scale


func _make_player(bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	if OS.has_feature("web"):
		# On the web, stream playback is mixed on the page's main thread (this build has no
		# threads), so loading a room could make the music crackle. Samples play in Web Audio:
		# steady. (They skip bus effects, so the last-seconds rise is a speed-up there: _update_pitch.)
		player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		add_child(player)
		return player
	# Web builds default to "sample" playback, which ignores bus effects (the pitch shift),
	# so the music came out flat there.
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(player)
	return player


# The "Music" bus with its pitch-shift effect comes from res://default_bus_layout.tres.
# Keep it there: on the web, creating a bus or effect while the game runs silences the
# sound effects played after it. This code is only a fallback if it gets deleted.
func _music_bus() -> String:
	for track in [CALM, CHASE]:
		if "loop" in track:
			track.loop = true   # (both files are made to loop seamlessly)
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
