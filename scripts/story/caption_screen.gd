class_name CaptionScreen
extends CanvasLayer

@onready var black: ColorRect = $Screen/Black
@onready var caption: Label = $Screen/Caption


func fade_in(seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(black, "color:a", 0.0, seconds)
	return tween


func fade_out(seconds: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(black, "color:a", 1.0, seconds)
	return tween


func type_caption(line: String, seconds: float) -> Tween:
	caption.text = line
	caption.visible_ratio = 0.0
	var tween := create_tween()
	tween.tween_property(caption, "visible_ratio", 1.0, seconds)
	return tween
