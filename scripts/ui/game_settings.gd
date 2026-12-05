class_name GameSettings
extends RefCounted

const PATH := "user://settings.cfg"
const VERSION := 2

static var volume := 1.0
static var music := 1.0
static var sounds := 1.0
static var fullscreen := true
static var checkpoints := true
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
	if cfg.get_value("game", "version", 1) >= VERSION:
		checkpoints = cfg.get_value("game", "checkpoints", checkpoints)
	best_time = cfg.get_value("game", "best_time", best_time)
	if not fullscreen and not OS.has_feature("web"):
		apply_fullscreen()


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sounds", sounds)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("game", "version", VERSION)
	cfg.set_value("game", "checkpoints", checkpoints)
	cfg.set_value("game", "best_time", best_time)
	cfg.save(PATH)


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


static func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
