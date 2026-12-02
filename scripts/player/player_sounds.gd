class_name PlayerSounds
extends Node
# Dad's sounds: jumps, landings, wall kicks, ground pounds and smashes. It only listens to
# the movement script's signals (playerMovement.gd adds this node to Dad). The sounds
# themselves are set in scripts/audio/sound_bank.gd.

const HARD_LANDING := 0.6       # landing impact (0 to 1) from which it's the big thud
const SOFTEST_LANDING := 0.25   # the gentlest landing plays at this share of full volume

@onready var player: PlayerMovement = get_parent()


func _ready() -> void:
	player.jumped.connect(_on_jumped)
	player.wall_jumped.connect(_on_wall_jumped)
	player.landed.connect(_on_landed)
	player.ground_pound_started.connect(_on_ground_pound_started)
	player.ground_pound_landed.connect(_on_ground_pound_landed)
	player.block_smashed.connect(_on_block_smashed)
	player.super_jumped.connect(_on_super_jumped)


func _on_jumped() -> void:
	Sfx.play(player, "jump")


func _on_wall_jumped() -> void:
	Sfx.play(player, "wall_kick")
	Sfx.play(player, "jump", 1.12, -3.0)


# impact: 0 = a gentle landing, 1 = a big fall.
func _on_landed(impact: float) -> void:
	if impact <= 0.0 or player.is_ground_pounding:
		return   # barely moving (or a respawn): silent. Ground pounds have their own slam.
	var volume := linear_to_db(lerpf(SOFTEST_LANDING, 1.0, impact))
	if impact >= HARD_LANDING:
		Sfx.play(player, "land_hard", 1.0, volume)
	else:
		Sfx.play(player, "land", 1.0, volume)


func _on_ground_pound_started() -> void:
	Sfx.play(player, "pound_dive")


func _on_ground_pound_landed() -> void:
	Sfx.play(player, "pound_slam")


func _on_block_smashed(_at: Vector2) -> void:
	Sfx.play(player, "smash")


# A jump right after a ground pound: a super jump (strength 0 = minor, 1 = major boost).
func _on_super_jumped(strength: float) -> void:
	Sfx.play(player, "boost", lerpf(0.9, 1.1, strength))
