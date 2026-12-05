extends RefCounted

const TIME_SCALE := 0.001


static func start(tree: SceneTree, duration: float) -> void:
	Engine.time_scale = TIME_SCALE
	var timer := tree.create_timer(duration, true, false, true)
	timer.timeout.connect(Engine.set.bind("time_scale", 1.0))


static func is_active() -> bool:
	return Engine.time_scale == TIME_SCALE
