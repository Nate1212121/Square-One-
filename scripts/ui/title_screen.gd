class_name TitleScreen
extends Control
# Home screen: the title, the square slime bouncing, guards peeking up from the bottom,
# and Play / Settings / Quit. Settings (volume, fullscreen, floors) are saved by GameSettings.

const FIRST_SCENE := "res://scenes/story/intro.tscn"

@onready var buttons: Control = $Buttons
@onready var play_button: Button = $Buttons/Play
@onready var settings_button: Button = $Buttons/Settings
@onready var quit_button: Button = $Buttons/Quit
@onready var title_text: Label = $TitleText
@onready var slime: Sprite2D = $Slime
@onready var settings_panel: Control = $SettingsPanel
@onready var volume_slider: HSlider = $SettingsPanel/Rows/Volume/Slider
@onready var fullscreen_box: CheckBox = $SettingsPanel/Rows/Fullscreen
@onready var floors_box: SpinBox = $SettingsPanel/Rows/Floors/Count
@onready var back_button: Button = $SettingsPanel/Rows/Back


func _ready() -> void:
	Engine.time_scale = 1.0
	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	play_button.grab_focus()

	GameSettings.load_settings()
	GameSettings.apply_volume()
	settings_button.pressed.connect(_open_settings)
	back_button.pressed.connect(_close_settings)
	volume_slider.value_changed.connect(_on_volume_changed)
	fullscreen_box.toggled.connect(_on_fullscreen_toggled)
	floors_box.value_changed.connect(_on_floors_changed)
	if OS.has_feature("web"):
		quit_button.hide()   # nothing to quit to in a browser

	_bounce_slime()
	for i in 5:
		_add_peeking_guard(i)


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(FIRST_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_volume_changed(value: float) -> void:
	GameSettings.volume = value
	GameSettings.apply_volume()


func _on_fullscreen_toggled(on: bool) -> void:
	GameSettings.fullscreen = on
	GameSettings.apply_fullscreen()


func _on_floors_changed(value: float) -> void:
	GameSettings.floors = int(value)
	GameSettings.floors_chosen = true


func _open_settings() -> void:
	volume_slider.set_value_no_signal(GameSettings.volume)
	fullscreen_box.set_pressed_no_signal(GameSettings.is_fullscreen())
	floors_box.set_value_no_signal(GameSettings.floors)
	buttons.hide()
	title_text.hide()
	slime.hide()
	settings_panel.show()
	back_button.grab_focus()


func _close_settings() -> void:
	GameSettings.save_settings()
	settings_panel.hide()
	buttons.show()
	title_text.show()
	slime.show()
	settings_button.grab_focus()


# The square slime hops on the spot forever.
func _bounce_slime() -> void:
	var y := slime.position.y
	var tween := slime.create_tween().set_loops()
	tween.tween_property(slime, "position:y", y - 10.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(slime, "position:y", y, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(slime, "scale", Vector2(2.4, 1.6), 0.06)
	tween.tween_property(slime, "scale", Vector2(2, 2), 0.14)


# Guard number i peeks up from the bottom edge, bobbing out of step with the others.
func _add_peeking_guard(i: int) -> void:
	var guard := CutsceneTools.guard_puppet()
	if i < 3:
		guard.scale = Vector2(2, 2)
	else:
		guard.scale = Vector2(-2, 2)   # the last two are flipped
	guard.position = Vector2(40 + i * 80 + (i % 2) * 12, 232)
	guard.z_index = -1
	add_child(guard)
	var bob := guard.create_tween().set_loops()
	bob.tween_interval(i * 0.27)
	bob.tween_property(guard, "position:y", 222.0, 0.5).set_trans(Tween.TRANS_SINE)
	bob.tween_property(guard, "position:y", 232.0, 0.5).set_trans(Tween.TRANS_SINE)
