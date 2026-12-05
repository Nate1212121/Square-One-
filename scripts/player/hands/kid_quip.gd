class_name KidQuip
extends Node2D
# A thrown kid's little line: small text over its head, one line from the word banks in
# kid_lines.gd. Whatever the kid hits calls KidQuip.maybe_say(kid, "ground") (or "wall",
# "guard"...), and a moment after the throw the kid itself calls KidQuip.maybe_say(kid,
# "thrown") if it's still in the air (hand.gd). Each kind has its chance of saying anything
# (KidLines.CHANCE), and nothing is said twice within KidLines.COOLDOWN.
# The text follows the kid for a moment, then fades.

const FONT := preload("res://assets/fonts/PIXY.ttf")
const FONT_SIZE := 10                # PIXY's smallest crisp size (5 px capitals)
const TEXT_COLOR := Color(0.92, 0.93, 0.91)
const SHADOW_COLOR := Color(0.06, 0.08, 0.12)
const RAISE := 8.0                   # the text's bottom sits this far above the kid's middle

static var _last_said_tick := -1000000   # the physics tick the last line was said on (for the cooldown)

var kid: Node2D
var text := ""
var lean := 0.0   # 0: the text is centred over the kid; -1: it ends at the kid (out to its left); 1: starts at it


# Maybe say a line for this kind of hit (see KidLines.LINES and KidLines.CHANCE).
static func maybe_say(the_kid: Node2D, kind: String) -> void:
	if the_kid == null or not the_kid.is_inside_tree():
		return
	if kind != "thrown" and the_kid.has_method("cancel_thrown_line"):
		the_kid.cancel_thrown_line()   # it hit something (a guard, a lever...): too late to yell about the throw
	var lines: Array = KidLines.LINES.get(kind, []).filter(func(line): return str(line).strip_edges() != "")
	if lines.is_empty():
		return
	var now := Engine.get_physics_frames()   # game time, so slow motion and pauses count right
	if now - _last_said_tick < KidLines.COOLDOWN * Engine.physics_ticks_per_second:
		return
	if "quip_left" in the_kid:
		# a thrown kid: its throw already rolled whether it speaks (HandThrower.throw_at), once at most
		if the_kid.quip_left <= 0:
			return
		the_kid.quip_left = 0
	elif randf() >= KidLines.CHANCE.get(kind, 0.0):
		return
	_last_said_tick = now
	var quip := KidQuip.new()
	quip.kid = the_kid
	quip.text = str(lines.pick_random())
	the_kid.get_parent().add_child(quip)


# Always says this line (for cutscenes: no chance, no cooldown). lean: see `lean`.
static func say(the_kid: Node2D, line: String, lean := 0.0) -> KidQuip:
	var quip := KidQuip.new()
	quip.kid = the_kid
	quip.text = line
	quip.lean = lean
	the_kid.get_parent().add_child(quip)
	return quip


func _ready() -> void:
	z_index = 50
	global_position = kid.global_position.round()
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.add_theme_color_override("font_shadow_color", SHADOW_COLOR)   # a 1 px shadow so it reads on anything
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("outline_size", 0)
	var size := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).ceil()
	label.size = size
	label.position = Vector2(-size.x / 2.0 + lean * size.x / 2.0, -RAISE - size.y).round()
	add_child(label)
	# Rise a little, hold, fade out
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.08)
	tween.tween_interval(KidLines.SHOW_TIME - 0.36)
	tween.tween_property(self, "modulate:a", 0.0, 0.28)
	tween.tween_callback(queue_free)


# Stays over the kid while it's around (not once it's flying home through the walls).
func _process(_delta: float) -> void:
	if is_instance_valid(kid) and not (kid.has_method("is_going_home") and kid.is_going_home()):
		global_position = kid.global_position.round()
