extends RefCounted
## The player's settings from the title screen's Settings menu, saved in
## user://settings.cfg so they're remembered next time.
##
## Use it with:  const GameSettings := preload("res://scripts/ui/game_settings.gd")

const PATH := "user://settings.cfg"

static var volume := 1.0           # 0 = silent, 1 = full (the Master bus)
static var fullscreen := true      # the project starts fullscreen
const MIN_FLOORS := 5
const MAX_FLOORS := 30

static var floors := 10            # rooms before the top of the tower (LevelGenerator.tower_height)
static var floors_chosen := false  # the player picked a number (otherwise the generator keeps its own)
static var _loaded := false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	volume = cfg.get_value("audio", "volume", volume)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	if cfg.has_section_key("game", "floors"):
		floors = clampi(cfg.get_value("game", "floors", floors), MIN_FLOORS, MAX_FLOORS)
		floors_chosen = true


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	if floors_chosen:
		cfg.set_value("game", "floors", floors)
	cfg.save(PATH)


static func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))


static func apply_fullscreen() -> void:
	var on := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if fullscreen and not on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not fullscreen and on:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
