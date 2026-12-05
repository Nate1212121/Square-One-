class_name Sfx
extends RefCounted

const DIR := "res://assets/sound effects/"
const BUS := &"SFX"
const DEFAULT_PITCH := 0.05
const DEFAULT_GAP := 0.05

static var log_plays := false
static var _streams := {}
static var _last_tick := {}
static var _last_file := {}
static var _cleanup_hooked := false


static func play(from: Node, sound: String, pitch := 1.0, volume_db := 0.0) -> AudioStreamPlayer:
	if Engine.is_editor_hint() or from == null or not from.is_inside_tree():
		return null
	var entry: Dictionary = SoundBank.SOUNDS.get(sound, {})
	var files: Array = entry.get("files", [])
	if files.is_empty():
		push_warning("Sfx: no sound called \"%s\" in sound_bank.gd" % sound)
		return null
	var now := Engine.get_physics_frames()
	if now - int(_last_tick.get(sound, -1000000)) < float(entry.get("gap", DEFAULT_GAP)) * Engine.physics_ticks_per_second:
		return null
	var stream := _load(DIR + str(files[_pick(sound, files.size())]))
	if stream == null:
		return null
	_last_tick[sound] = now

	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BUS if AudioServer.get_bus_index(BUS) >= 0 else &"Master"
	var wobble: float = entry.get("pitch", DEFAULT_PITCH)
	player.pitch_scale = maxf(0.05, pitch * float(entry.get("tune", 1.0)) * randf_range(1.0 - wobble, 1.0 + wobble))
	player.volume_db = float(entry.get("volume", 0.0)) + volume_db
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.autoplay = true
	player.finished.connect(player.queue_free)
	var root := from.get_tree().root
	if not _cleanup_hooked:
		_cleanup_hooked = true
		root.tree_exiting.connect(func(): _streams.clear())
	root.add_child.call_deferred(player)
	if log_plays:
		print("sfx ", sound)
	return player


static func _pick(sound: String, count: int) -> int:
	if count <= 1:
		return 0
	var last: int = _last_file.get(sound, -1)
	var i := randi() % (count - 1) if last >= 0 else randi() % count
	if last >= 0 and i >= last:
		i += 1
	_last_file[sound] = i
	return i


static func _load(path: String) -> AudioStream:
	if not _streams.has(path):
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
		if stream == null:
			push_warning("Sfx: can't load %s" % path)
		_streams[path] = stream
	return _streams[path]
