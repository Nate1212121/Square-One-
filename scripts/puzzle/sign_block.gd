@tool
class_name SignBlock
extends StaticBody2D
# A wooden sign block with text floating above it (in the editor too, so you can line it up).
# In the game the text fades in when the player comes close. Position = block's TOP-LEFT corner.

const THEME := preload("res://assets/ui/pixel_theme.tres")
const FONT_SIZE := 10            # the PIXY font is crisp at 10, 20, 30, 40
const TEXT_COLOR := Color(1, 1, 1)
const GAP := 3.0                 # pixels between the top of the block and the bottom of the text
const BOB_HEIGHT := 1.0          # how far the text floats up and down (pixels)
const BOB_SPEED := 2.0
const FADE_SPEED := 5.0          # how fast the text fades in and out (alpha per second)

# Colors taken from the wooden signpost in the dungeon tile set
const OUTLINE := Color("3f2832")
const DARK := Color("743f39")
const MID := Color("96583d")
const WOOD := Color("b86f50")
const SHINE := Color("e4a672")

@export_multiline var text := "Hello!":   # press Enter in the box for a new line
	set(value):
		text = value
		_refresh()
@export var max_width := 160.0:           # lines longer than this (pixels) wrap
	set(value):
		max_width = value
		_refresh()
@export var solid := false:               # off = decoration you walk through; on = a block you can stand on
	set(value):
		solid = value
		_refresh()
@export var show_distance := 40.0         # text shows when the player is this close (pixels); 0 = always

var label: Label
var player: Node2D
var _time := 0.0
var _text_y := 0.0


func _ready() -> void:
	label = Label.new()
	label.theme = THEME
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 5   # above tiles and other props
	add_child(label, false, Node.INTERNAL_MODE_FRONT)   # internal: not saved in the scene
	_refresh()
	if show_distance > 0.0 and not Engine.is_editor_hint():
		label.modulate.a = 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or label == null:
		return
	_time += delta
	# Rounded to whole pixels so the font stays crisp
	label.position.y = roundf(_text_y + sin(_time * BOB_SPEED) * BOB_HEIGHT)
	if show_distance > 0.0:
		_fade_text(delta)


func _fade_text(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as Node2D
	var target_alpha := 0.0
	if _player_is_near():
		target_alpha = 1.0
	label.modulate.a = move_toward(label.modulate.a, target_alpha, delta * FADE_SPEED)


func _player_is_near() -> bool:
	if player == null:
		return false
	var block_center := global_position + Vector2(8, 8)
	return player.global_position.distance_to(block_center) <= show_distance


# Called whenever a setting changes (also in the editor).
func _refresh() -> void:
	if not is_node_ready() or label == null:
		return
	_style_label()
	_place_label()
	var shape := get_node_or_null("Shape") as CollisionShape2D
	if shape:
		shape.disabled = not solid
	queue_redraw()


func _style_label() -> void:
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	# The theme's spacing and shadow are set for size 20; scale them to this size
	var scale_k := FONT_SIZE / 20.0
	label.add_theme_constant_override("line_spacing", roundi(-5 * scale_k))
	label.add_theme_constant_override("shadow_offset_x", maxi(1, roundi(2 * scale_k)))
	label.add_theme_constant_override("shadow_offset_y", maxi(1, roundi(2 * scale_k)))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))


# Size the label to the wrapped text and center it above the block
func _place_label() -> void:
	label.size = Vector2(max_width, 0)
	var height := label.get_minimum_size().y
	label.size = Vector2(max_width, height)
	_text_y = -GAP - height
	label.position = Vector2(roundf(8 - max_width / 2.0), roundf(_text_y))


func _draw() -> void:
	# A little wooden notice board, 16x16, top-left at (0, 0)
	draw_rect(Rect2(0, 0, 16, 16), OUTLINE)
	draw_rect(Rect2(1, 1, 14, 14), WOOD)
	draw_rect(Rect2(1, 1, 14, 1), SHINE)    # lit top edge
	draw_rect(Rect2(14, 2, 1, 13), MID)     # shaded right side
	draw_rect(Rect2(1, 14, 14, 1), DARK)    # shaded bottom
	# Scribbled "writing" on the board
	draw_rect(Rect2(4, 4, 8, 1), DARK)
	draw_rect(Rect2(4, 7, 6, 1), DARK)
	draw_rect(Rect2(4, 10, 7, 1), DARK)
	# Nails
	for nail in [Vector2(2, 3), Vector2(12, 3), Vector2(2, 12), Vector2(12, 12)]:
		draw_rect(Rect2(nail, Vector2.ONE), OUTLINE)
