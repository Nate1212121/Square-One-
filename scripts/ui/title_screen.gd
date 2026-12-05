class_name TitleScreen
extends Control
# Home screen: the title over the night city (title_city.png), the square slime bouncing
# small on a roof, guards peeking up from the bottom,
# and Play / Settings / Quit. Settings (volume, music, sounds, fullscreen) are saved by
# GameSettings; the pause menu in the game (pause_menu.gd) changes the same ones.

const FIRST_SCENE := "res://scenes/story/intro.tscn"

@onready var buttons: Control = $Buttons
@onready var play_button: Button = $Buttons/Play
@onready var settings_button: Button = $Buttons/Settings
@onready var quit_button: Button = $Buttons/Quit
@onready var title_text: Label = $TitleText
@onready var slime: Sprite2D = $Slime
@onready var settings_panel: Control = $SettingsPanel
@onready var volume_slider: HSlider = $SettingsPanel/Rows/Volume/Slider
@onready var music_slider: HSlider = $SettingsPanel/Rows/Music/Slider
@onready var sounds_slider: HSlider = $SettingsPanel/Rows/Sounds/Slider
@onready var fullscreen_box: CheckBox = $SettingsPanel/Rows/Fullscreen
@onready var back_button: Button = $SettingsPanel/Rows/Back

var ambience: MenuAmbience   # the rain and the quiet tune (menu_ambience.gd)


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
	music_slider.value_changed.connect(_on_music_changed)
	sounds_slider.value_changed.connect(_on_sounds_changed)
	sounds_slider.drag_ended.connect(_play_sound_sample)
	fullscreen_box.toggled.connect(_on_fullscreen_toggled)
	if OS.has_feature("web"):
		quit_button.hide()   # nothing to quit to in a browser

	_add_checkpoints_box()
	_add_credits()
	_compact()
	UiSounds.wire(self)

	ambience = MenuAmbience.new()
	get_tree().root.add_child.call_deferred(ambience)   # on the root, so it can fade out after we're gone

	_bounce_slime()   # (no guards peeking up from the bottom any more: the user, 2026-12-04)


func _on_play_pressed() -> void:
	Sfx.play(self, "ui_click")   # (now: the scene change takes the button out of the tree before UiSounds' click)
	StoryDirector.checkpoint = ""   # (a new game starts at the start, checkpoints or not)
	get_tree().change_scene_to_file(FIRST_SCENE)   # (the rain fades out over the start of the intro)


# Leaving the title screen (Play, or quitting): the rain and tune fade out.
func _exit_tree() -> void:
	if is_instance_valid(ambience):
		ambience.leave()


func _on_quit_pressed() -> void:
	get_tree().quit()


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
		_play_sound_sample()   # moved with the keys or the wheel (a mouse drag plays it on letting go)


# A click on the sounds slider, so you can hear how loud the sound effects are.
func _play_sound_sample(_changed := true) -> void:
	Sfx.play(self, "button_down")


func _on_fullscreen_toggled(on: bool) -> void:
	GameSettings.fullscreen = on
	GameSettings.apply_fullscreen()


# Four buttons (play, settings, credits, quit) and the settings' seven rows fit the 225 px
# screen only with slimmer buttons and rows (2026-12-04: "quit" and the settings' "back" ran
# off the bottom). Each button's box gets less padding top and bottom.
func _compact() -> void:
	buttons.add_theme_constant_override("separation", 3)
	for b in buttons.find_children("*", "BaseButton", true, false):
		_slim(b)
	var rows := settings_panel.get_node("Rows") as VBoxContainer
	rows.add_theme_constant_override("separation", 1)
	for b in rows.find_children("*", "BaseButton", true, false):
		_slim(b)
	settings_panel.position.y = 4.0


func _slim(b: Control) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var box := b.get_theme_stylebox(state)
		if box == null:
			continue
		box = box.duplicate()
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
		b.add_theme_stylebox_override(state, box)


# The checkpoints setting (GameSettings.checkpoints), in the settings panel above "back".
func _add_checkpoints_box() -> void:
	var box := CheckBox.new()
	box.name = "Checkpoints"
	box.text = "checkpoints"
	box.tooltip_text = "caught: retry this floor,\nnot the whole game"
	box.set_pressed_no_signal(GameSettings.checkpoints)
	box.toggled.connect(func(on: bool) -> void: GameSettings.checkpoints = on)
	var rows := settings_panel.get_node("Rows")
	rows.add_child(box)
	rows.move_child(box, back_button.get_index())


# A "credits" button under the others, and the panel it opens: who made the music and the
# sounds (the CC-BY music must be credited where players can see it: assets/music/CREDITS.md).
const CREDITS_TEXT := """made by the Square One team for Hack Club Harvest

music
"Running Out of Time" by Eric Matyas,
  www.soundimage.org (CC BY 3.0)
"Great Boss" by Spring Spring, "Slay The Evil"
  by HydroGene, "Drum and bass" by bertsz
city rain by Diim_1 (all CC0)

sounds (CC0)
Kenney, mmvpm, Luckius, EZduzziteh and the
freesound.org creators in assets/sound effects

font: "PIXY" by 2DFUNS Studio (CC BY 3.0)"""

func _add_credits() -> void:
	var button := Button.new()
	button.text = "credits"
	buttons.add_child(button)
	buttons.move_child(button, quit_button.get_index())
	var panel := PanelContainer.new()
	panel.name = "CreditsPanel"
	panel.hide()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	var text := Label.new()
	text.text = CREDITS_TEXT
	text.add_theme_font_size_override("font_size", 10)
	text.add_theme_constant_override("line_spacing", 1)   # (the theme's -5 is for size 20: at 10 the lines touched)
	rows.add_child(text)
	var back := Button.new()
	back.text = "back"
	rows.add_child(back)
	button.pressed.connect(func() -> void:
		buttons.hide()
		title_text.hide()
		slime.hide()
		panel.show()
		panel.reset_size()
		panel.position = (get_viewport_rect().size - panel.size) / 2.0
		back.grab_focus())
	back.pressed.connect(func() -> void:
		panel.hide()
		buttons.show()
		title_text.show()
		slime.show()
		button.grab_focus())


func _open_settings() -> void:
	volume_slider.set_value_no_signal(GameSettings.volume)
	music_slider.set_value_no_signal(GameSettings.music)
	sounds_slider.set_value_no_signal(GameSettings.sounds)
	fullscreen_box.set_pressed_no_signal(GameSettings.is_fullscreen())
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


# The square slime hops on the spot forever: small (1x), on the roof of the big cream-windowed
# building (title_city.png, roof line y 147), his feet on the roof (the sprite's offset puts its
# bottom edge on position.y, so the squash keeps his feet there too).
func _bounce_slime() -> void:
	var y := slime.position.y
	var tween := slime.create_tween().set_loops()
	tween.tween_property(slime, "position:y", y - 6.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(slime, "position:y", y, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(slime, "scale", Vector2(1.25, 0.75), 0.06)
	tween.tween_property(slime, "scale", Vector2(1, 1), 0.14)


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
