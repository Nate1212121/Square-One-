class_name KeycardPickup
extends RigidBody2D
# The blue keycard lying loose in the level (knocked out of a KeycardGuard).
# It falls and bounces on the level; touch it to pick it up.

signal picked_up

const SIZE := Vector2(6, 4)          # the card's box (also its hitbox)
const PICKUP_DELAY := 0.3            # can't be grabbed until it has flown a moment
const PICKUP_REACH := 2.0            # the player can be this far off and still grab it
const PICKUP_SOUND := preload("res://assets/sound effects/button.wav")
const Keycards := preload("res://scripts/items/keycards.gd")

var source: Node   # the guard it fell out of (gets it back if the player dies carrying it)
var age := 0.0
var player: CharacterBody2D
var look: Node2D


func _ready() -> void:
	collision_layer = 0   # nothing bumps into it...
	collision_mask = 1    # ...but it lands on the level
	lock_rotation = true  # always lands flat
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	var material := PhysicsMaterial.new()
	material.bounce = 0.3
	material.friction = 1.0
	physics_material_override = material
	var box := RectangleShape2D.new()
	box.size = SIZE
	var collider := CollisionShape2D.new()
	collider.shape = box
	add_child(collider)
	look = Keycards.make_look()
	add_child(look)


func _physics_process(delta: float) -> void:
	age += delta
	if age < PICKUP_DELAY:
		return
	if player == null:
		player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
	if player == null or DeathEffect.is_dying(player) or Keycards.has_card(player):
		return
	if _player_box().intersects(Rect2(global_position - SIZE / 2.0, SIZE).grow(PICKUP_REACH)):
		Keycards.give(player, look.global_position, source)
		CutsceneTools.play_sound(player, PICKUP_SOUND, 1.6)
		picked_up.emit()
		queue_free()


# A little hop every second so it catches the eye while it lies there.
func _process(_delta: float) -> void:
	look.position.y = -1.0 if fmod(age, 1.0) < 0.12 else 0.0


func _player_box() -> Rect2:
	var center := player.global_position
	var size := Vector2(12, 12)
	var shape := player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape:
		center = shape.global_position
		if shape.shape is RectangleShape2D:
			size = shape.shape.size
	return Rect2(center - size / 2.0, size)
