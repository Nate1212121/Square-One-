class_name DadFace
extends Node

const FRAME := 12.0
const BLINK_TIME := 0.12
const BLINK_EVERY := Vector2(2.2, 5.0)
const TURN_SPEED := 12.0

var looking := 1.0
var _blink_in := 3.0
var _blinking := 0.0

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var aim: HandAim = player.get_node_or_null("HandThrower/Aim")
@onready var _frame_zero: Vector2 = body.texture_offset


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
	if body.texture_offset != offset:
		body.texture_offset = offset


func _look() -> void:
	if aim and aim.aiming:
		var dx := player.get_global_mouse_position().x - player.global_position.x
		if absf(dx) > 2.0:
			looking = signf(dx)
	elif player.is_wall_sliding and player.wall_normal_x != 0.0:
		looking = signf(player.wall_normal_x)
	elif absf(player.velocity.x) > TURN_SPEED:
		looking = signf(player.velocity.x)
