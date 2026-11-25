class_name SlimeBlock
extends StaticBody2D
# Bouncy one-tile block: land on it and you bounce back up most of the way you fell.
# Ground-pound onto it for a big bounce. The node's position is the block's TOP-LEFT corner.

const BOUNCE_KEEP := 0.85          # a normal landing bounces back with this much of your falling speed
const MIN_BOUNCE_SPEED := 120.0    # slower than this and you just land (so you can stand on it)
const POUND_BOUNCE_SPEED := 480.0  # launch speed when you ground-pound onto it (about 7 tiles high)
const COOLDOWN := 0.15             # seconds before it can bounce you again
const BOUNCE_SOUND := preload("res://assets/sound effects/spring.wav")

var player: CharacterBody2D
var _cooldown := 0.0
var _last_fall_speed := 0.0   # last frame's falling speed (move_and_slide zeroes it on landing)
var _sound_player: AudioStreamPlayer

@onready var sprite := get_node_or_null("Sprite") as Node2D


func _ready() -> void:
	_sound_player = AudioStreamPlayer.new()
	_sound_player.stream = BOUNCE_SOUND
	add_child(_sound_player)


# This runs right after the player's movement script each physics frame.
func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return
	if not player.is_on_floor():
		_last_fall_speed = maxf(player.velocity.y, 0.0)
		return
	if _cooldown <= 0.0 and _player_landed_on_me():
		_bounce(_last_fall_speed)
	_last_fall_speed = 0.0


func _player_landed_on_me() -> bool:
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		if hit.get_collider() == self and hit.get_normal().y < -0.7:
			return true
	return false


func _bounce(fall_speed: float) -> void:
	var pounded := _just_ground_pounded()
	var speed := fall_speed * BOUNCE_KEEP
	if pounded:
		speed = POUND_BOUNCE_SPEED
	if speed < MIN_BOUNCE_SPEED:
		return   # too soft: just land
	player.velocity.y = -speed
	if pounded:
		player.set("pound_jump_timer", 0.0)   # the bounce IS the super jump
	_cooldown = COOLDOWN
	_sound_player.play()
	_squish()


# A ground pound that just landed leaves the player's super-jump window open
func _just_ground_pounded() -> bool:
	var timer = player.get("pound_jump_timer")
	return timer != null and timer > 0.0


func _squish() -> void:
	if sprite == null:
		return
	sprite.scale = Vector2(1.15, 0.8)
	var tween := create_tween()
	tween.tween_property(sprite, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
