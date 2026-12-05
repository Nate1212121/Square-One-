class_name KeycardGuard
extends Guard

const CARD_POP := Vector2(45, -170)
const PICKUP := preload("res://scripts/items/keycard_pickup.gd")

var card_taken := false

@onready var card: Node2D = $Visual/Keycard


func reset() -> void:
	super.reset()
	card.visible = not card_taken


func take_card_back() -> void:
	card_taken = false
	if state == State.DEAD:
		reset()
	else:
		card.show()


func _defeat(knock: Vector2) -> void:
	var had_card := card.visible
	var drop_at := card.global_position
	card.hide()
	super._defeat(knock)
	if had_card:
		_drop_card(drop_at, knock)


func _drop_card(at: Vector2, knock: Vector2) -> void:
	var side := signf(knock.x)
	if side == 0.0:
		side = -facing
	var pickup := PICKUP.new()
	pickup.position = get_parent().to_local(at)
	pickup.linear_velocity = Vector2(CARD_POP.x * side, CARD_POP.y)
	pickup.source = self
	pickup.picked_up.connect(func() -> void: card_taken = true)
	get_parent().add_child(pickup)
	debris.append(pickup)
