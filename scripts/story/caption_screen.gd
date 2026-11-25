class_name CaptionScreen
extends CanvasLayer
# A black screen with one line of text in the middle (scenes/story/caption_screen.tscn).
# Cutscenes use it to fade in and out and to type a caption like "the end.".

@onready var black: ColorRect = $Screen/Black
@onready var caption: Label = $Screen/Caption


# Each function returns its tween, so you can `await fade_out(1.0).finished`.
# The black fades away and the scene shows.
func fade_in(seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(black, "color:a", 0.0, seconds)
	return tween


# The screen fades to black.
func fade_out(seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(black, "color:a", 1.0, seconds)
	return tween


# Types out a line in the middle of the screen.
func type_caption(line: String, seconds: float) -> Tween:
	caption.text = line
	caption.visible_ratio = 0.0
	var tween := create_tween()
	tween.tween_property(caption, "visible_ratio", 1.0, seconds)
	return tween
