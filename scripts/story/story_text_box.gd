class_name StoryTextBox
extends PanelContainer

const SECONDS_PER_LETTER := 0.035
const STAY_TIME := 1.8

@onready var label: Label = $Label

var _key_pressed := false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_key_pressed = true


func say(line: String) -> void:
	label.text = line
	label.visible_ratio = 0.0
	show()
	var tween := create_tween()
	tween.tween_property(label, "visible_ratio", 1.0, line.length() * SECONDS_PER_LETTER)
	await tween.finished
	_key_pressed = false
	var left := STAY_TIME
	while left > 0.0 and not _key_pressed:
		left -= get_process_delta_time()
		await get_tree().process_frame
	hide()
