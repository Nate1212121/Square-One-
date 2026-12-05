class_name GameSettings
extends RefCounted
# The player's settings (volume, music, sounds, fullscreen), saved in user://settings.cfg
# so they're remembered next time. The title screen's settings and the pause menu
# (pause_menu.gd) both change these. Everything here is static.

const PATH := "user://settings.cfg"

static var volume := 1.0           # 0 = silent, 1 = full (the Master bus: everything)
static var music := 1.0            # the "Music" bus (the chase music)
static var sounds := 1.0           # the "SFX" bus (the sound effects)
static var fullscreen := true      # the project starts fullscreen
# Off (the default): when the countdown runs out, it's back to the very start of the game.
# On: back to the first room of the floor Dad was caught on (2026-12-04, the user: "start of the
# game by default but there will be a setting" for checkpoints).
static var checkpoints := true   # (on by default since 2026-12-04, the user: a checkpoint at the start of each timed floor)
# The fastest finished run (seconds, 0 = none yet): shown with the run's own time after "the end."
static var best_time := 0.0
static var _loaded := false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	volume = cfg.get_value("audio", "volume", volume)
	music = cfg.get_value("audio", "music", music)
	sounds = cfg.get_value("audio", "sounds", sounds)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	checkpoints = cfg.get_value("game", "checkpoints", checkpoints)
	best_time = cfg.get_value("game", "best_time", best_time)
	if not fullscreen and not OS.has_feature("web"):
		apply_fullscreen()   # (the project starts fullscreen: put back a saved "windowed")


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sounds", sounds)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("game", "checkpoints", checkpoints)
	cfg.set_value("game", "best_time", best_time)
	cfg.save(PATH)


# Sets all three buses (they're in res://default_bus_layout.tres). A missing bus is skipped.
static func apply_volume() -> void:
	_set_bus_volume("Master", volume)
	_set_bus_volume("Music", music)
	_set_bus_volume("SFX", sounds)


static func _set_bus_volume(bus_name: String, amount: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(amount, 0.0001)))


static func apply_fullscreen() -> void:
	var on := is_fullscreen()
	if fullscreen and not on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not fullscreen and on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


# Is the window fullscreen right now?
static func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
