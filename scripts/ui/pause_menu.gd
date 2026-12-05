class_name PauseMenu
extends CanvasLayer
# The pause menu: P or Escape (or Start on a gamepad) during the climb stops the game and
# shows resume, restart room, the volume sliders, fullscreen, skip to a room, and quit.
# Restart room (2026-12-04: the user got shut in a room by a forgotten switch) puts the room
# back as it was and Dad at its start, like dying does (the countdown runs on: 2026-12-04).
# Skip to room (the user: "for now add a button in the settings that lets me skip to any
# room") is for testing. R (or Back on a gamepad) restarts the room without opening the menu.
# StoryDirector adds it. The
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
const LABEL_WIDTH := 64.0
const SLIDER_WIDTH := 84.0
const SAMPLE_SOUND := "button_down"   # played by the sounds slider so you can hear the level

enum Leave { NONE, RESUME, TITLE, RESTART, SKIP }

var _screen: Control
var _resume_button: Button
var _volume_slider: HSlider
var _music_slider: HSlider
var _sounds_slider: HSlider
var _fullscreen_box: CheckBox
var _checkpoints_box: CheckBox
var _leave := Leave.NONE   # closed, and waiting a moment to leave (see _physics_process)
var _leave_at := 0         # the physics tick it may leave on
var _skip_list: OptionButton
var _skip_rooms: Array = []   # the Tower's rooms, in the list's order
var _skip_to: Node2D
var _main_panel: Control
var _controls_panel: Control
var _had_focus := false   # the window had the keyboard at some point (so losing it means something)
var _sound_note: Label    # "sound off" / "sound on", for a moment, after M


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS   # works while the game is paused
	GameSettings.load_settings()   # (the game can be started without the title screen)
	GameSettings.apply_volume()
	_build()
	_screen.hide()
	_had_focus = get_window().has_focus()   # (made after the window got focus: no focus-in comes for that)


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
	_show_controls(false)
	_cancel_aim()
	get_tree().paused = true
	_volume_slider.set_value_no_signal(GameSettings.volume)
	_music_slider.set_value_no_signal(GameSettings.music)
	_sounds_slider.set_value_no_signal(GameSettings.sounds)
	_fullscreen_box.set_pressed_no_signal(GameSettings.is_fullscreen())
	_checkpoints_box.set_pressed_no_signal(GameSettings.checkpoints)
	_fill_skip_list()
	_screen.show()
	_resume_button.grab_focus()


func resume() -> void:
	_close(Leave.RESUME)


# Clicking away from the game (another tab, the itch page around it, another app) pauses it,
# so the countdown doesn't run on while you're not looking.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_had_focus = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _had_focus and _screen and not is_open() and can_pause():
			open()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		get_viewport().set_input_as_handled()
		_toggle_mute()
		return
	if _is_restart_key(event) and not is_open() and can_pause():
		get_viewport().set_input_as_handled()
		_cancel_aim()
		var player := _player() as CharacterBody2D
		if player:
			DeathEffect.kill(player)   # the room resets and Dad goes back to its start
		return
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


# R, or Back (Select) on a gamepad: restart the room.
# M: all sound off, or back on.
func _toggle_mute() -> void:
	var master := AudioServer.get_bus_index("Master")
	var muted := not AudioServer.is_bus_mute(master)
	AudioServer.set_bus_mute(master, muted)
	if _sound_note == null:
		_sound_note = Label.new()
		_sound_note.theme = THEME
		_sound_note.add_theme_font_size_override("font_size", 10)
		_sound_note.position = Vector2(4, 212)
		add_child(_sound_note)
	_sound_note.text = "sound off (M)" if muted else "sound on"
	_sound_note.modulate.a = 1.0
	var fade := _sound_note.create_tween()
	fade.tween_interval(1.2)
	fade.tween_property(_sound_note, "modulate:a", 0.0, 0.4)


func _is_restart_key(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and event.physical_keycode == KEY_R
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_BACK
	return false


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
	elif how == Leave.RESTART:
		var player := _player() as CharacterBody2D
		if player:
			DeathEffect.kill(player)   # the room resets and Dad goes back to its start
	elif how == Leave.SKIP and is_instance_valid(_skip_to):
		var director := get_tree().get_first_node_in_group("story_director")
		if director and director.has_method("skip_to"):
			StoryDirector.run_skipped = true   # (a testing skip: no best time this run)
			director.skip_to(_skip_to)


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


# Every room in the Tower, in play order, for the skip list (2026-12-04, the user: "make the
# teleport ... work for all the puzzle rooms too"): a room with a title (floor_title, the trophy
# room, the roof) by its title, and the rooms after it by that title and their scene's name.
func _fill_skip_list() -> void:
	_skip_list.clear()
	_skip_rooms.clear()
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower == null or not tower.has_method("get_rooms"):
		return
	var current = tower.get("current")
	var group := ""
	for room in tower.get_rooms():
		var title := String(room.get_meta("floor_title", ""))
		if title == "" and String(room.name) == "TrophyRoom":
			title = "the trophy room"
		elif title == "" and String(room.name) == "Roof":
			title = "the roof"
		var label := title
		if title != "":
			group = title
		else:
			var scene_name := String(room.name)
			if room.scene_file_path != "":
				scene_name = room.scene_file_path.get_file().get_basename()
			label = ("  " + group + ": " + scene_name) if group != "" else scene_name
		_skip_rooms.append(room)
		_skip_list.add_item(label)
		if room == current:
			_skip_list.select(_skip_list.item_count - 1)   # (the room Dad is in)


func _on_skip() -> void:
	var i := _skip_list.selected
	if i < 0 or i >= _skip_rooms.size():
		return
	_skip_to = _skip_rooms[i]
	_close(Leave.SKIP)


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
	rows.add_theme_constant_override("separation", 2)
	panel.add_child(rows)

	var heading := Label.new()
	heading.text = "paused"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(heading)

	# Two columns (2026-12-04: one column of ten rows ran off the 225 px screen): what to do on
	# the left, the settings on the right.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	rows.add_child(columns)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 2)
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)
	columns.add_child(right)

	_resume_button = _button("resume", resume)
	left.add_child(_resume_button)
	left.add_child(_button("restart room (R)", func() -> void: _close(Leave.RESTART)))
	left.add_child(_button("controls", _show_controls.bind(true)))
	left.add_child(_button("quit to title", _on_quit_to_title))
	var quit_game := _button("quit game", _on_quit_game)
	left.add_child(quit_game)
	if OS.has_feature("web"):
		quit_game.hide()   # nothing to quit to in a browser

	_volume_slider = _slider_row(right, "volume", _on_volume_changed)
	_music_slider = _slider_row(right, "music", _on_music_changed)
	_sounds_slider = _slider_row(right, "sounds", _on_sounds_changed)
	_sounds_slider.drag_ended.connect(_play_sample)

	_fullscreen_box = CheckBox.new()
	_fullscreen_box.text = "fullscreen"
	_fullscreen_box.toggled.connect(_on_fullscreen_toggled)
	right.add_child(_fullscreen_box)

	_checkpoints_box = CheckBox.new()
	_checkpoints_box.text = "checkpoints"
	_checkpoints_box.tooltip_text = "caught: retry this floor,\nnot the whole game"
	_checkpoints_box.toggled.connect(func(on: bool) -> void: GameSettings.checkpoints = on)
	right.add_child(_checkpoints_box)

	# floor select across the bottom (2026-12-04: was "skip to" any room, for testing; now the
	# floors, so a judge short on time can see the later ones. A run that uses it sets no best time)
	var skip_row := HBoxContainer.new()
	skip_row.add_theme_constant_override("separation", 4)
	rows.add_child(skip_row)
	var skip_label := Label.new()
	skip_label.text = "floor"
	skip_row.add_child(skip_label)
	_skip_list = OptionButton.new()
	_skip_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skip_row.add_child(_skip_list)
	skip_row.add_child(_button("go", _on_skip))
	skip_row.visible = false   # (the user, 2026-12-04: no floor select in the jam build)

	_main_panel = panel
	_build_controls(center)
	for b in _screen.find_children("*", "BaseButton", true, false):
		_slim(b)
	UiSounds.wire(_screen)


# Less padding above and below each button's text, so the menu fits the screen.
func _slim(b: Control) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var box := b.get_theme_stylebox(state)
		if box == null:
			continue
		box = box.duplicate()
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
		b.add_theme_stylebox_override(state, box)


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


# How to play (2026-12-04: jam players kept asking for the controls; they're here any time).
const CONTROLS := [
	["A D  or  arrows", "move"],
	["W  space  or  up", "jump (hold: higher)"],
	["W at a wall", "wall jump"],
	["S in the air", "ground pound"],
	["pound, then W", "super jump"],
	["hold LMB, pull back, let go", "throw a kid"],
	["RMB", "kids bounce back"],
	["E", "lever / printer"],
	["R", "restart the room"],
	["P  or  Esc", "pause"],
	["M", "sound on / off"],
]


func _build_controls(center: Control) -> void:
	var panel := PanelContainer.new()
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	panel.add_child(rows)
	var heading := Label.new()
	heading.text = "controls"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(heading)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 3)
	rows.add_child(grid)
	for pair in CONTROLS:
		for i in 2:
			var label := Label.new()
			label.text = pair[i]
			label.add_theme_font_size_override("font_size", 10)
			label.add_theme_constant_override("line_spacing", 0)
			if i == 0:
				label.add_theme_color_override("font_color", Color(0.91, 0.76, 0.44))   # the keys, in gold
			grid.add_child(label)
	var back := _button("back", _show_controls.bind(false))
	rows.add_child(back)
	_controls_panel = panel
	panel.hide()


func _show_controls(on: bool) -> void:
	if _controls_panel == null:
		return
	_controls_panel.visible = on
	_main_panel.visible = not on
	if on:
		(_controls_panel.find_children("*", "Button", true, false)[0] as Button).grab_focus()
	elif is_open() and _resume_button:
		_resume_button.grab_focus()
