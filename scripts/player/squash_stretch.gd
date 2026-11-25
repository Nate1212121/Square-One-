class_name PlayerSquash
extends Node
# Squash and stretch for Dad's body: taller and thinner in the air, short and wide on landing.
# PlayerMovement calls update() every frame.

@export var stretch_amount := 0.35        # in the air: up to 35% taller (and thinner)
@export var stretch_full_speed := 500.0   # vertical speed that gives the full stretch
@export var squash_amount := 0.4          # landing: up to 40% shorter (and wider)
@export var squash_recover_time := 0.22   # seconds to spring back to normal

var landing_squash := 0.0      # 1 = fully squashed, tweened back to 0 after landing
var squash_tween: Tween
var shape := Vector2.ONE       # smooth scale; body.scale is this snapped to whole pixels
var body_bottom := 0.0         # y of the body's bottom edge, so its feet stay planted
var body_half_width := 0.0

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")


func _ready() -> void:
	for point in body.polygon:
		body_bottom = maxf(body_bottom, point.y)
		body_half_width = maxf(body_half_width, absf(point.x))
	player.landed.connect(_on_player_landed)


func update(delta: float) -> void:
	if player.is_on_floor():
		var height := 1.0 - landing_squash * squash_amount
		shape = Vector2(1.0 / height, height)
	else:
		# The faster we move up or down, the taller and thinner
		var t := clampf(absf(player.velocity.y) / stretch_full_speed, 0.0, 1.0)
		var height := 1.0 + t * stretch_amount
		shape = shape.lerp(Vector2(1.0 / height, height), 1.0 - exp(-25.0 * delta))

	# Snap the width to whole pixels on both sides at once, so neither edge moves first
	body.scale = shape
	if body_half_width > 0.0:
		body.scale.x = maxf(round(body_half_width * shape.x), 1.0) / body_half_width
	# Scaling happens around the middle, so shift the body to keep its bottom edge in place
	body.position.y = body_bottom * (1.0 - body.scale.y)


func _on_player_landed(impact: float) -> void:
	if impact <= 0.0:
		return
	if squash_tween:
		squash_tween.kill()
	landing_squash = impact
	# TRANS_BACK overshoots a little, so the body briefly pops taller: bouncy!
	squash_tween = create_tween()
	squash_tween.tween_property(self, "landing_squash", 0.0, squash_recover_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
