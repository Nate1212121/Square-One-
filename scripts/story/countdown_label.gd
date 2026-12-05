class_name CountdownLabel
extends Label
# The countdown at the top of the screen (in scenes/story/story_hud.tscn).
# It turns red and pulses in the last 10 seconds.

const URGENT_SECONDS := 10.0
const NORMAL_COLOR := Color(1, 1, 1)
const URGENT_COLOR := Color(1.0, 0.3, 0.3)

var _was_urgent := false


func show_time(seconds_left: float) -> void:
	var secs := ceili(seconds_left)
	text = "%d:%02d" % [secs / 60, secs % 60]
	var urgent := seconds_left <= URGENT_SECONDS
	if urgent:
		add_theme_color_override("font_color", URGENT_COLOR)
		# A quick pulse at the start of every second
		var pulse := 1.0 + 0.15 * maxf(0.0, fmod(seconds_left, 1.0) * 2.0 - 1.0)
		scale = Vector2(pulse, pulse)
	else:
		add_theme_color_override("font_color", NORMAL_COLOR)
		if _was_urgent:
			scale = Vector2.ONE   # (a fresh countdown: drop the last pulse)
	_was_urgent = urgent


# Appears with a little pop when the countdown starts.
func pop_in() -> void:
	show()
	scale = Vector2(1.6, 1.6)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Blinks when time runs out.
func blink() -> void:
	var tween := create_tween().set_loops(6)
	tween.tween_property(self, "modulate:a", 0.2, 0.08)
	tween.tween_property(self, "modulate:a", 1.0, 0.08)
