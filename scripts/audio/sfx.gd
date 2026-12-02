class_name Sfx
extends RefCounted
# Plays the sound effects named in sound_bank.gd: Sfx.play(self, "lever").
# Each play picks one of the sound's files at random (never the same one twice in a row),
# wobbles its pitch a little, and plays it on the "SFX" bus. The player lives on the tree
# root, so a sound keeps going when the thing that made it is freed (a popped paper ball)
# or the scene changes.

const DIR := "res://assets/sound effects/"
const BUS := &"SFX"            # set up in res://default_bus_layout.tres (Master if it's missing)
const DEFAULT_PITCH := 0.05
const DEFAULT_GAP := 0.05

static var log_plays := false          # test scenes turn this on to print every sound played
static var _streams := {}              # path -> AudioStream (null if it failed to load)
static var _last_tick := {}            # sound name -> the physics tick it last played on
static var _last_file := {}            # sound name -> index of the file it played last
static var _cleanup_hooked := false


# Plays a sound from the bank. `pitch` and `volume_db` go on top of the bank's settings
# (e.g. a softer landing passes a lower volume). Returns its player, to fade or stop a long
# sound early (null if nothing played).
static func play(from: Node, sound: String, pitch := 1.0, volume_db := 0.0) -> AudioStreamPlayer:
	if Engine.is_editor_hint() or from == null or not from.is_inside_tree():
		return null
	var entry: Dictionary = SoundBank.SOUNDS.get(sound, {})
	var files: Array = entry.get("files", [])
	if files.is_empty():
		push_warning("Sfx: no sound called \"%s\" in sound_bank.gd" % sound)
		return null
	var now := Engine.get_physics_frames()   # game time (the gap is in seconds of play)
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
	player.process_mode = Node.PROCESS_MODE_ALWAYS   # finishes even if the game pauses
	player.autoplay = true                           # starts when it's added to the tree
	player.finished.connect(player.queue_free)
	var root := from.get_tree().root
	if not _cleanup_hooked:
		_cleanup_hooked = true
		root.tree_exiting.connect(func(): _streams.clear())   # let go of the sounds when the game quits
	# Deferred: the root can't take new children while a scene is still being set up
	root.add_child.call_deferred(player)
	if log_plays:
		print("sfx ", sound)
	return player


# A random file index for this sound, never the one it played last time.
static func _pick(sound: String, count: int) -> int:
	if count <= 1:
		return 0
	var last: int = _last_file.get(sound, -1)
	var i := randi() % (count - 1) if last >= 0 else randi() % count
	if last >= 0 and i >= last:
		i += 1
	_last_file[sound] = i
	return i


# Loads a file once and keeps it. A missing file warns once and then stays silent.
static func _load(path: String) -> AudioStream:
	if not _streams.has(path):
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
		if stream == null:
			push_warning("Sfx: can't load %s (check sound_bank.gd)" % path)
		_streams[path] = stream
	return _streams[path]
