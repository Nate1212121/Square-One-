@tool
class_name TutorialSign
extends Node2D

const THEME := preload("res://assets/ui/pixel_theme.tres")
const PANEL := preload("res://assets/sprites/tutorial/sign_panel.png")
const KEYS_DIR := "res://assets/sprites/tutorial/key_%s.png"
const FONT_SIZE := 10
const PAD := Vector2(6, 4)
const DIM := 0.0
const Z := 0
const FADE_SPEED := 4.0

@export_multiline var text := "[A] [D] walk":
	set(value):
		text = value
		_build()
@export var max_width := 120.0:
	set(value):
		max_width = value
		_build()
@export var show_distance := 150.0

var _panel: NinePatchRect
var _label: RichTextLabel
var _player: Node2D


func _ready() -> void:
	z_index = Z
	z_as_relative = false
	_build()
	if not Engine.is_editor_hint():
		modulate.a = DIM
		move_to_front.call_deferred()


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
	add_child(_panel, false, Node.INTERNAL_MODE_FRONT)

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


func _fit() -> void:
	if _label == null or not is_instance_valid(_label):
		return
	_label.position = PAD
	_label.custom_minimum_size = Vector2(max_width, 0)
	_label.size = Vector2(max_width, 0)
	for i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if not is_instance_valid(_label):
			return
	var width := minf(max_width, float(_label.get_content_width()))
	if width <= 0.0:
		width = max_width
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
