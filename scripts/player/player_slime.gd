extends Node
# Dad's slime (scripts/slime/slime_trails.gd paints it): a trail on every tile he touches,
# floors, walls and ceilings alike, and a splash when he lands (bigger the harder he lands),
# runs or jumps into a wall or ceiling, or kicks off a wall. Doors, guards, slime blocks
# and other objects stay clean. playerMovement.gd adds this node to Dad, like PlayerSounds.

const Slime := preload("res://scripts/slime/slime_trails.gd")

const TRAIL_DENSITY := 0.3      # chance per frame that a pixel under the middle of Dad's edge gets slimed
const POUND_SPLASH := 1.5       # a ground pound lands this hard (1 = the hardest normal landing)
const HIT_SPEED := 100.0        # running or jumping into a wall or ceiling this fast splashes it...
const HIT_FULL_SPEED := 400.0   # ...and this fast or faster splashes it the most
const HIT_SPLASH := 0.6         # the most: like a landing this hard
const WALL_KICK_SPLASH := 0.25  # kicking off a wall
const TILE := 8.0

# Dad's four sides. The surface touching a side faces the other way (its normal is -side).
const SIDES: Array[Vector2] = [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]

@onready var player: PlayerMovement = get_parent()

var _touching := {}                 # side -> touching tiles last frame
var _last_velocity := Vector2.ZERO  # last frame's velocity (move_and_slide zeroes it on a hit)


func _ready() -> void:
	player.landed.connect(_on_landed)
	player.wall_jumped.connect(_on_wall_jumped)
	player.block_smashed.connect(_on_block_smashed)


# Runs right after Dad's movement each physics frame (children run after their parent).
func _physics_process(_delta: float) -> void:
	if DeathEffect.is_dying(player) or not player.is_visible_in_tree():
		_touching.clear()
		_last_velocity = Vector2.ZERO
		return
	var box := _body_box()
	for side in SIDES:
		var edge := _edge(box, side)
		var touching := Slime.smear(player, edge[0], edge[1], -side, TRAIL_DENSITY) > 0
		# Landings splash from the landed signal; walls and ceilings splash here
		if touching and side != Vector2.DOWN and not _touching.get(side, false):
			_hit(box, side)
		_touching[side] = touching
	_last_velocity = player.velocity


# impact: 0 = a gentle landing (just a stamp of slime under him), 1 = a big fall.
func _on_landed(impact: float) -> void:
	if DeathEffect.is_dying(player):
		return
	var box := _body_box()
	var strength := POUND_SPLASH if player.is_ground_pounding else impact
	Slime.splash(player, Vector2(box.get_center().x, box.end.y), Vector2.UP, strength, box.size.x)


# A wall jump fires before Dad moves away, so the wall is still right beside him.
func _on_wall_jumped() -> void:
	var box := _body_box()
	var side := Vector2(-player.wall_normal_x, 0.0)   # toward the wall
	var edge := _edge(box, side)
	Slime.splash(player, (edge[0] + edge[1]) / 2.0, -side, WALL_KICK_SPLASH, box.size.y)


# A smashed tile takes its slime with it.
func _on_block_smashed(at: Vector2) -> void:
	Slime.erase(player, Rect2(at - Vector2(TILE, TILE) / 2.0, Vector2(TILE, TILE)))


# Dad just started touching tiles on `side`: if he ran or jumped into them (not just
# brushed past, or slid through a platform), splash them, harder the faster he hit.
func _hit(box: Rect2, side: Vector2) -> void:
	var blocked := player.is_on_ceiling() if side == Vector2.UP else player.is_on_wall()
	var speed := _last_velocity.dot(side)
	if not blocked or speed < HIT_SPEED:
		return
	var t := clampf(inverse_lerp(HIT_SPEED, HIT_FULL_SPEED, speed), 0.0, 1.0)
	var edge := _edge(box, side)
	Slime.splash(player, (edge[0] + edge[1]) / 2.0, -side, lerpf(0.1, HIT_SPLASH, t), edge[0].distance_to(edge[1]))


func _body_box() -> Rect2:
	var shape := player.body_shape
	var rect := shape.shape.get_rect()
	return Rect2(shape.global_position + rect.position, rect.size)


# The two ends of Dad's edge on `side`.
func _edge(box: Rect2, side: Vector2) -> Array[Vector2]:
	match side:
		Vector2.DOWN:
			return [Vector2(box.position.x, box.end.y), box.end]
		Vector2.UP:
			return [box.position, Vector2(box.end.x, box.position.y)]
		Vector2.LEFT:
			return [box.position, Vector2(box.position.x, box.end.y)]
	return [Vector2(box.end.x, box.position.y), box.end]
