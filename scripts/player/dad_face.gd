class_name DadFace
extends Node
# Dad's face (assets/sprites/characters/dad.png, drawn in art/characters/dad.aseprite): four
# 12 x 12 frames side by side: looking right, blinking (right), looking left, blinking (left).
# His body (MainBody) is a Polygon2D, so the frame is picked by sliding its texture_offset
# along the strip.
#
# He looks the way he's going, away from a wall he's sliding down (where he'll jump), and at
# the mouse while he aims a kid. Every few seconds he blinks.

const FRAME := 12.0                       # one frame's width in the strip
const BLINK_TIME := 0.12                  # seconds his eyes stay shut
const BLINK_EVERY := Vector2(2.2, 5.0)    # seconds between blinks, at random in this range
const TURN_SPEED := 12.0                  # px/s: slower than this he keeps looking the same way

var looking := 1.0      # 1 = right, -1 = left
var _blink_in := 3.0
var _blinking := 0.0

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var aim: HandAim = player.get_node_or_null("HandThrower/Aim")
@onready var _frame_zero: Vector2 = body.texture_offset   # the first frame's offset (half the body)


func _ready() -> void:
	_blink_in = randf_range(BLINK_EVERY.x, BLINK_EVERY.y)


func _process(delta: float) -> void:
	_look()
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blinking = BLINK_TIME
		_blink_in = randf_range(BLINK_EVERY.x, BLINK_EVERY.y)
	_blinking = maxf(_blinking - delta, 0.0)
	var frame := (0 if looking > 0.0 else 2) + (1 if _blinking > 0.0 else 0)
	var offset := _frame_zero + Vector2(FRAME * frame, 0.0)
	if body.texture_offset != offset:   # (only on a change: setting it rebuilds the polygon, and on
		body.texture_offset = offset    # the web every rebuild logged WebGL buffer errors)


func _look() -> void:
	if aim and aim.aiming:
		var dx := player.get_global_mouse_position().x - player.global_position.x
		if absf(dx) > 2.0:
			looking = signf(dx)
	elif player.is_wall_sliding and player.wall_normal_x != 0.0:
		looking = signf(player.wall_normal_x)
	elif absf(player.velocity.x) > TURN_SPEED:
		looking = signf(player.velocity.x)
