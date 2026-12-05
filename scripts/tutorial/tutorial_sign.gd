@tool
class_name TutorialSign
extends Node2D
# A tutorial sign on the back wall (2026-12-03, the user: the old signs "shouldnt have hitboxes
# and also they should be better liek a real tutorial"). A dark wall panel with a short line of
# text, the keys drawn as key caps: write [W] [A] [S] [D] [E] [SPACE] [LMB] [RMB] in the text.
# Nothing solid. It's drawn over everything IN the room (2026-12-04, the user: "the text is
# covered"): the walls, props and ghost demos never hide it. But Dad and his kids are drawn
# over it (2026-12-04, the user: "the tutorial signs shouldnt be covering the player as they
# move"), and build_climb.py's place_signs hangs it off the ghost demos' paths. It fades in as
# Dad comes close and out as he leaves, so only the sign that matters now shows.
# Position = the middle of the panel's BOTTOM edge. Art: design-reference/src/build_tutorial_art.py.

const THEME := preload("res://assets/ui/pixel_theme.tres")
const PANEL := preload("res://assets/sprites/tutorial/sign_panel.png")
const KEYS_DIR := "res://assets/sprites/tutorial/key_%s.png"
const FONT_SIZE := 10             # the PIXY font is crisp at 10, 20, 30, 40
const PAD := Vector2(6, 4)        # space between the panel's edge and the text
const DIM := 0.0                  # hidden while Dad is far away: one sign at a time (the user: "too much info at once")
# The terrain, props and ghosts are 0 too, but come before the sign (it moves itself to the
# end of its room); Dad, his kids and their effects come after the Tower, so they're on top.
const Z := 0
const FADE_SPEED := 4.0

@export_multiline var text := "[A] [D] walk":
	set(value):
		text = value
		_build()
@export var max_width := 120.0:     # lines longer than this (pixels) wrap
	set(value):
		max_width = value
		_build()
@export var show_distance := 150.0  # it shows when Dad is this close (pixels)

var _panel: NinePatchRect
var _label: RichTextLabel
var _player: Node2D


func _ready() -> void:
	z_index = Z
	z_as_relative = false
	_build()
	if not Engine.is_editor_hint():
		modulate.a = DIM
		move_to_front.call_deferred()   # last in its room: over the ghosts and props


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
	var target := DIM
	if _player and _player.global_position.distance_to(global_position + Vector2(0, -12)) <= show_distance:
		target = 1.0
	modulate.a = move_toward(modulate.a, target, delta * FADE_SPEED)


func _build() -> void:
	if not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta("sign_part"):
			child.queue_free()
	_panel = NinePatchRect.new()
	_panel.texture = PANEL
	_panel.patch_margin_left = 4
	_panel.patch_margin_top = 4
	_panel.patch_margin_right = 4
	_panel.patch_margin_bottom = 4
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_meta("sign_part", true)
	add_child(_panel, false, Node.INTERNAL_MODE_FRONT)   # internal: not saved in the scene

	_label = RichTextLabel.new()
	_label.theme = THEME
	_label.bbcode_enabled = false
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	_label.add_theme_color_override("default_color", Color(0.95, 0.94, 0.9))
	_label.add_theme_constant_override("line_separation", 2)
	_label.set_meta("sign_part", true)
	_panel.add_child(_label)
	_fill(_label)
	_fit.call_deferred()


# The text, with each [KEY] as its key cap picture, centred on the line.
func _fill(label: RichTextLabel) -> void:
	label.clear()
	label.push_paragraph(HORIZONTAL_ALIGNMENT_CENTER)
	var rest := text
	var key := RegEx.create_from_string("\\[([A-Z]+)\\]")
	while true:
		var m := key.search(rest)
		if m == null:
			label.add_text(rest)
			break
		label.add_text(rest.substr(0, m.get_start()))
		var path := KEYS_DIR % m.get_string(1)
		if ResourceLoader.exists(path):
			label.add_image(load(path), 0, 0, Color.WHITE, INLINE_ALIGNMENT_CENTER)
		else:
			label.add_text(m.get_string())
		rest = rest.substr(m.get_end())
	label.pop()


# Size the panel to the wrapped text. The label wraps on the frame after it gets its width, so
# wait for that before measuring (2026-12-04: measured too soon, the last line hung out below
# the panel).
func _fit() -> void:
	if _label == null or not is_instance_valid(_label):
		return
	_label.position = PAD
	_label.custom_minimum_size = Vector2(max_width, 0)
	_label.size = Vector2(max_width, 0)
	for i in 2:
		if not is_inside_tree():
			return   # (taken out of the game while it waited: F6 on a room scene swaps it for the game)
		await get_tree().process_frame
		if not is_instance_valid(_label):
			return
	var width := minf(max_width, float(_label.get_content_width()))
	if width <= 0.0:
		width = max_width
	# narrower to the widest line, then measure again at that width
	_label.custom_minimum_size = Vector2(width, 0)
	_label.size = Vector2(width, 0)
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_instance_valid(_label):
		return
	var height := float(_label.get_content_height())
	_label.size = Vector2(width, height)
	var panel_size := (Vector2(width, height) + PAD * 2.0).round()
	_panel.size = panel_size
	_panel.position = Vector2(-roundf(panel_size.x / 2.0), -panel_size.y)
