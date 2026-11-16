extends StaticBody2D
## Bouncy slime block (instead of springs). Like a Minecraft slime block: land on it and
## you bounce back up most of the way you fell, smaller each time, until you settle.
## Ground-pound onto it for a big bounce. Thrown babies bounce off it too.
## One tile; the node's position is the block's TOP-LEFT corner.

@export var bounce_keep := 0.85          # a normal landing bounces back with this much of your falling speed
@export var min_bounce_speed := 120.0    # slower than this and you just land (so you can stand on it)
@export var pound_bounce_speed := 480.0  # launch speed when you ground-pound onto it (about 7 tiles high)
@export var sound: AudioStream           # bounce sound (left empty = assets/sound effects/spring.wav)

const DEFAULT_SOUND := "res://assets/sound effects/spring.wav"

var player: CharacterBody2D
var _cooldown := 0.0
var _last_vy := 0.0   # the player's falling speed last frame (move_and_slide zeroes it on landing)
var _sound_player: AudioStreamPlayer


func _ready() -> void:
	if sound == null and ResourceLoader.exists(DEFAULT_SOUND):
		sound = load(DEFAULT_SOUND)
	_sound_player = AudioStreamPlayer.new()
	_sound_player.stream = sound
	add_child(_sound_player)


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if player == null or not is_instance_valid(player):
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if player == null:
			return
	# We run right after the movement script, so this is how fast they were falling
	if not player.is_on_floor():
		_last_vy = maxf(player.velocity.y, 0.0)
		return
	if _cooldown <= 0.0:
		for i in player.get_slide_collision_count():
			var hit := player.get_slide_collision(i)
			if hit.get_collider() == self and hit.get_normal().y < -0.7:
				_bounce(_last_vy)
				break
	_last_vy = 0.0


func _bounce(fall_speed: float) -> void:
	# A ground pound that just landed leaves its super-jump window open
	var pounded: bool = player.get("pound_jump_timer") != null and player.pound_jump_timer > 0.0
	var speed := pound_bounce_speed if pounded else fall_speed * bounce_keep
	if speed < min_bounce_speed:
		return   # too soft: just land
	player.velocity.y = -speed
	if pounded:
		player.pound_jump_timer = 0.0   # the bounce IS the super jump
	_cooldown = 0.15
	if _sound_player.stream:
		_sound_player.play()
	# a little squish of the block
	var look := get_node_or_null("Sprite") as Node2D
	if look:
		var t := create_tween()
		look.scale = Vector2(1.15, 0.8)
		t.tween_property(look, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
