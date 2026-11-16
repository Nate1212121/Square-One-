extends Control
## Home screen: the title, the square slime bouncing, guards lurking at the
## bottom, and Play / Settings / Quit. Play goes to the story intro, which starts
## the game. Settings: volume, fullscreen, and how many floors the tower has
## (saved, see scripts/ui/game_settings.gd).
## Fonts and button looks come from assets/ui/pixel_theme.tres.

const BODY := preload("res://assets/sprites/slime_body.png")
const GUARD := preload("res://scenes/guard.tscn")
const GREEN := Color(0.45, 0.86, 0.33)
const GameSettings := preload("res://scripts/ui/game_settings.gd")

@export var first_scene := "res://scenes/story/intro.tscn"

@onready var play_button: Button = $Buttons/Play
@onready var quit_button: Button = $Buttons/Quit
@onready var settings_button: Button = $Buttons/Settings
@onready var slime: Sprite2D = $Slime
@onready var settings_panel: Control = $SettingsPanel
@onready var volume_slider: HSlider = $SettingsPanel/Rows/Volume/Slider
@onready var fullscreen_box: CheckBox = $SettingsPanel/Rows/Fullscreen
@onready var floors_box: SpinBox = $SettingsPanel/Rows/Floors/Count
@onready var back_button: Button = $SettingsPanel/Rows/Back


func _ready() -> void:
	Engine.time_scale = 1.0
	play_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(first_scene))
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	play_button.grab_focus()
	# Settings
	GameSettings.load_settings()
	GameSettings.apply_volume()
	settings_button.pressed.connect(_open_settings)
	back_button.pressed.connect(_close_settings)
	volume_slider.value_changed.connect(func(v: float) -> void:
		GameSettings.volume = v
		GameSettings.apply_volume())
	fullscreen_box.toggled.connect(func(on: bool) -> void:
		GameSettings.fullscreen = on
		GameSettings.apply_fullscreen())
	floors_box.value_changed.connect(func(v: float) -> void:
		GameSettings.floors = int(v)
		GameSettings.floors_chosen = true)
	if OS.has_feature("web"):
		quit_button.hide()   # nothing to quit to in a browser
	# The square slime bounces
	var y := slime.position.y
	var t := slime.create_tween().set_loops()
	t.tween_property(slime, "position:y", y - 10.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(slime, "position:y", y, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(slime, "scale", Vector2(2.4, 1.6), 0.06)
	t.tween_property(slime, "scale", Vector2(2, 2), 0.14)
	# Guards peek up from the bottom edge, bobbing out of step
	for i in 5:
		var guard := GUARD.instantiate()
		var red: Node2D = guard.get_node("Visual").duplicate()
		guard.free()
		red.scale = Vector2(2 if i < 3 else -2, 2)
		red.position = Vector2(40 + i * 80 + (i % 2) * 12, 232)
		red.z_index = -1
		add_child(red)
		var bob := red.create_tween().set_loops()
		bob.tween_interval(i * 0.27)
		bob.tween_property(red, "position:y", 222.0, 0.5).set_trans(Tween.TRANS_SINE)
		bob.tween_property(red, "position:y", 232.0, 0.5).set_trans(Tween.TRANS_SINE)


func _open_settings() -> void:
	volume_slider.set_value_no_signal(GameSettings.volume)
	fullscreen_box.set_pressed_no_signal(DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN])
	floors_box.set_value_no_signal(GameSettings.floors)
	$Buttons.hide()
	$TitleText.hide()
	slime.hide()
	settings_panel.show()
	back_button.grab_focus()


func _close_settings() -> void:
	GameSettings.save_settings()
	settings_panel.hide()
	$Buttons.show()
	$TitleText.show()
	slime.show()
	settings_button.grab_focus()
