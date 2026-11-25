class_name StoryTextBox
extends PanelContainer
# The story's text box (in scenes/story/story_hud.tscn): types out a line, then waits
# for a key (or a moment) before hiding.

const SECONDS_PER_LETTER := 0.035
const STAY_TIME := 1.8

@onready var label: Label = $Label

var _key_pressed := false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		_key_pressed = true


# Shows one line, typed out; it stays until a key is pressed or STAY_TIME passes.
func say(line: String) -> void:
	label.text = line
	label.visible_ratio = 0.0
	show()
	var tween := create_tween()
	tween.tween_property(label, "visible_ratio", 1.0, line.length() * SECONDS_PER_LETTER)
	await tween.finished
	# Only a key pressed after the line is fully typed skips the wait
	_key_pressed = false
	var left := STAY_TIME
	while left > 0.0 and not _key_pressed:
		left -= get_process_delta_time()
		await get_tree().process_frame
	hide()
