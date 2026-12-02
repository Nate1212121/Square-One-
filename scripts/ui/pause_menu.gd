class_name PauseMenu
extends CanvasLayer
# The pause menu: P or Escape (or Start on a gamepad) during the climb stops the game and
# shows resume, the volume sliders, fullscreen, and quit. StoryDirector adds it. The
# settings are GameSettings' (the same ones as the title screen's settings), saved when
# the menu closes.
#
# It won't open during a cutscene, while Dad is dying, or in a hit-stop: those run on
# real-time timers that keep going while the game is paused, so pausing in the middle of
# one would knock it out of step.

const TITLE_SCENE := "res://scenes/ui/title.tscn"
const THEME := preload("res://assets/ui/pixel_theme.tres")
const HitStop := preload("res://scripts/player/hit_stop.gd")
const LAYER := 60                  # above the story HUD (20) and the aim vignette (10)
const DIM := Color(0, 0, 0, 0.55)  # the game shows through behind the menu
const LABEL_WIDTH := 86.0
const SLIDER_WIDTH := 120.0
const SAMPLE_SOUND := "button_down"   # played by the sounds slider so you can hear the level

enum Leave { NONE, RESUME, TITLE }

var _screen: Control
var _resume_button: Button
var _volume_slider: HSlider
var _music_slider: HSlider
var _sounds_slider: HSlider
var _fullscreen_box: CheckBox
var _leave := Leave.NONE   # closed, and waiting a moment to leave (see _physics_process)
var _leave_at := 0         # the physics tick it may leave on


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS   # works while the game is paused
	GameSettings.load_settings()   # (the game can be started without the title screen)
	GameSettings.apply_volume()
	_build()
	_screen.hide()


func is_open() -> bool:
	return _screen.visible


# Can the game be paused right now? Not in a cutscene, a death, or a hit-stop.
func can_pause() -> bool:
	if get_tree().paused or _leave != Leave.NONE:
		return false
	if HitStop.is_active():
		return false   # a hit-stop (a guard hit, a ground-pound smash)
	var director := get_tree().get_first_node_in_group("story_director")
	if director and (director.busy or director.climb_over):
		return false   # a cutscene, or the ending on the roof
	var player := _player()
	if player and (DeathEffect.is_dying(player) or player.process_mode == Node.PROCESS_MODE_DISABLED):
		return false   # dying, or frozen for a cutscene
	return true


func open() -> void:
	_cancel_aim()
	get_tree().paused = true
	_volume_slider.set_value_no_signal(GameSettings.volume)
	_music_slider.set_value_no_signal(GameSettings.music)
	_sounds_slider.set_value_no_signal(GameSettings.sounds)
	_fullscreen_box.set_pressed_no_signal(GameSettings.is_fullscreen())
	_screen.show()
	_resume_button.grab_focus()


func resume() -> void:
	_close(Leave.RESUME)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_pause_key(event):
		return
	if is_open():
		get_viewport().set_input_as_handled()
		resume()
	elif can_pause():
		get_viewport().set_input_as_handled()
		open()


# P or Escape (the physical keys, like the game's WASD), or Start on a gamepad.
func _is_pause_key(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and (event.physical_keycode == KEY_P or event.physical_keycode == KEY_ESCAPE)
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_START
	return false


func _close(how: Leave) -> void:
	if not is_open():
		return
	GameSettings.save_settings()
	_screen.hide()
	_leave = how
	_leave_at = Engine.get_physics_frames() + 2


# The game comes back two physics ticks after the menu closes. A mouse click on the menu
# also counts as the game's "throw" button, and Godot counts a click as "just pressed" on
# the tick after it, so if the game came back that soon, Dad would throw a kid.
func _physics_process(_delta: float) -> void:
	if _leave == Leave.NONE or Engine.get_physics_frames() < _leave_at:
		return
	if Input.is_action_just_pressed("throw") or Input.is_action_just_pressed("recall"):
		return   # (a click on the game while it was waiting: let that tick go by too)
	var how := _leave
	_leave = Leave.NONE
	get_tree().paused = false
	if how == Leave.TITLE:
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file(TITLE_SCENE)


# If the scene goes while the menu is up, don't leave the next one paused.
func _exit_tree() -> void:
	if is_open() or _leave != Leave.NONE:
		get_tree().paused = false


# Pausing mid-aim drops the aim (no throw), so the slow motion ends and letting go of
# the mouse while paused doesn't throw a kid when the game comes back.
func _cancel_aim() -> void:
	var player := _player()
	if player == null:
		return
	for aim in player.find_children("*", "HandAim", true, false):
		if aim.aiming:
			aim.stop_aiming()
			aim.queue_redraw()   # (clears the aim dots)


func _player() -> Node:
	var director := get_tree().get_first_node_in_group("story_director")
	if director and director.get("player"):
		return director.player
	return get_tree().current_scene.find_child("Player", true, false) if get_tree().current_scene else null


# --- Buttons and sliders --------------------------------------------------------

func _on_volume_changed(value: float) -> void:
	GameSettings.volume = value
	GameSettings.apply_volume()


func _on_music_changed(value: float) -> void:
	GameSettings.music = value
	GameSettings.apply_volume()


func _on_sounds_changed(value: float) -> void:
	GameSettings.sounds = value
	GameSettings.apply_volume()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_play_sample()   # moved with the keys or the wheel (a mouse drag plays it on letting go)


func _play_sample(_changed := true) -> void:
	Sfx.play(self, SAMPLE_SOUND)


func _on_fullscreen_toggled(on: bool) -> void:
	GameSettings.fullscreen = on
	GameSettings.apply_fullscreen()


func _on_quit_to_title() -> void:
	_close(Leave.TITLE)


func _on_quit_game() -> void:
	GameSettings.save_settings()
	get_tree().quit()


# --- Building the menu ----------------------------------------------------------

# A dark see-through screen with a box in the middle:
#   paused / resume / volume / music / sounds / fullscreen / quit to title, quit game
func _build() -> void:
	_screen = Control.new()
	_screen.theme = THEME
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_screen)

	var dim := ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	panel.add_child(rows)

	var heading := Label.new()
	heading.text = "paused"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(heading)

	_resume_button = _button("resume", resume)
	_resume_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows.add_child(_resume_button)

	_volume_slider = _slider_row(rows, "volume", _on_volume_changed)
	_music_slider = _slider_row(rows, "music", _on_music_changed)
	_sounds_slider = _slider_row(rows, "sounds", _on_sounds_changed)
	_sounds_slider.drag_ended.connect(_play_sample)

	_fullscreen_box = CheckBox.new()
	_fullscreen_box.text = "fullscreen"
	_fullscreen_box.toggled.connect(_on_fullscreen_toggled)
	rows.add_child(_fullscreen_box)

	var quit_row := HBoxContainer.new()
	quit_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quit_row.add_theme_constant_override("separation", 6)
	rows.add_child(quit_row)
	quit_row.add_child(_button("quit to title", _on_quit_to_title))
	var quit_game := _button("quit game", _on_quit_game)
	quit_row.add_child(quit_game)
	if OS.has_feature("web"):
		quit_game.hide()   # nothing to quit to in a browser


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_pressed)
	return button


# One "name [-----o---]" row. Returns the slider.
func _slider_row(rows: Container, text: String, on_changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = LABEL_WIDTH
	row.add_child(label)
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size.x = SLIDER_WIDTH
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(on_changed)
	row.add_child(slider)
	return slider
