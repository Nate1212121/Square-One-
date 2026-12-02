extends RefCounted
# Freeze-frames: the game stops for a split second so a hit lands hard. Use with:
#   const HitStop := preload("res://scripts/player/hit_stop.gd")
#   HitStop.start(get_tree(), 0.05)

# Not quite 0. Physics still steps every frame while the game is stopped, and a
# zero-length step breaks Godot's contact solver (it divides by the step): rigid
# bodies resting on something, like a guard's flying pieces or a thrown hand, end
# up at NaN and spam warnings every frame, which lags the game badly. At this
# speed nothing visibly moves.
const TIME_SCALE := 0.001


static func start(tree: SceneTree, duration: float) -> void:
	Engine.time_scale = TIME_SCALE
	# A real-time timer (ignore_time_scale) that sets the speed back itself, so the
	# game always starts again, even if whoever started the hit-stop is freed meanwhile.
	var timer := tree.create_timer(duration, true, false, true)
	timer.timeout.connect(Engine.set.bind("time_scale", 1.0))


static func is_active() -> bool:
	return Engine.time_scale == TIME_SCALE
