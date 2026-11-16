@tool
extends StaticBody2D
## Sign block: a solid wooden block with text floating above it, in the game's
## pixel font (PIXY, through assets/ui/pixel_theme.tres, same as the menus and story text).
## One tile; the node's position is the block's TOP-LEFT corner (like the slime block).
##
## Type the sign's words in the Inspector ("Text"). Press Enter in the box for a new line;
## long lines also wrap at "Max Width". The text shows in the editor too, so you can line it up.
## In the game it only fades in while the player is within "Show Distance" (0 = always shown).

const THEME := preload("res://assets/ui/pixel_theme.tres")

# Colors taken from the wooden signpost in the dungeon tile set
const OUTLINE := Color("3f2832")
const DARK := Color("743f39")
const MID := Color("96583d")
const WOOD := Color("b86f50")
const SHINE := Color("e4a672")

@export_multiline var text := "Hello!":
	set(v):
		text = v
		_refresh()
@export var font_size := 10:               # PIXY is crisp at 10, 20, 30, 40
	set(v):
		font_size = v
		_refresh()
@export var text_color := Color(1, 1, 1):
	set(v):
		text_color = v
		_refresh()
@export var max_width := 160.0:            # lines longer than this (pixels) wrap
	set(v):
		max_width = v
		_refresh()
@export var gap := 3.0:                    # pixels between the top of the block and the bottom of the text
	set(v):
		gap = v
		_refresh()
@export var solid := false:                # off = just decoration, the player passes through it; on = a block you can stand on
	set(v):
		solid = v
		_refresh()
@export var show_distance := 40.0          # text fades in when the player is this close (pixels, about 2.5 tiles); 0 = always shown
@export var bob_height := 1.0              # how far the text floats up and down (pixels, 0 = still)
@export var bob_speed := 2.0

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
	label.z_index = 5                       # above tiles and other props
	add_child(label, false, Node.INTERNAL_MODE_FRONT)   # internal: not saved in the scene, not shown in the tree
	_refresh()
	if show_distance > 0.0 and not Engine.is_editor_hint():
		label.modulate.a = 0.0


func _refresh() -> void:
	if not is_node_ready() or label == null:
		return
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", text_color)
	# The theme's spacing and shadow are set for size 20; scale them to this size
	var scale_k := font_size / 20.0
	label.add_theme_constant_override("line_spacing", roundi(-5 * scale_k))
	label.add_theme_constant_override("shadow_offset_x", maxi(1, roundi(2 * scale_k)))
	label.add_theme_constant_override("shadow_offset_y", maxi(1, roundi(2 * scale_k)))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	# Size the label to the wrapped text and sit it centered above the block
	label.size = Vector2(max_width, 0)
	var h := label.get_minimum_size().y
	label.size = Vector2(max_width, h)
	_text_y = -gap - h
	label.position = Vector2(roundf(8 - max_width / 2.0), roundf(_text_y))
	var shape := get_node_or_null("Shape") as CollisionShape2D
	if shape:
		shape.disabled = not solid
	queue_redraw()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or label == null:
		return
	_time += delta
	if bob_height > 0.0:
		# Rounded to whole pixels so the font stays crisp
		label.position.y = roundf(_text_y + sin(_time * bob_speed) * bob_height)
	if show_distance > 0.0:
		if player == null or not is_instance_valid(player):
			player = get_tree().root.find_child("Player", true, false) as Node2D
		var near := player != null and player.global_position.distance_to(global_position + Vector2(8, 8)) <= show_distance
		label.modulate.a = move_toward(label.modulate.a, 1.0 if near else 0.0, delta * 5.0)


func _draw() -> void:
	# A little wooden notice board, 16x16, top-left at (0, 0)
	draw_rect(Rect2(0, 0, 16, 16), OUTLINE)
	draw_rect(Rect2(1, 1, 14, 14), WOOD)
	draw_rect(Rect2(1, 1, 14, 1), SHINE)        # lit top edge
	draw_rect(Rect2(14, 2, 1, 13), MID)         # shaded right side
	draw_rect(Rect2(1, 14, 14, 1), DARK)        # shaded bottom
	# Scribbled "writing" on the board
	draw_rect(Rect2(4, 4, 8, 1), DARK)
	draw_rect(Rect2(4, 7, 6, 1), DARK)
	draw_rect(Rect2(4, 10, 7, 1), DARK)
	# Nails
	for p in [Vector2(2, 3), Vector2(12, 3), Vector2(2, 12), Vector2(12, 12)]:
		draw_rect(Rect2(p, Vector2.ONE), OUTLINE)
