class_name KeycardGuard
extends Guard
# A special red guard with a dark red outline, carrying the blue keycard on his chest.
# Beat him and the card flies loose; touch it to pick it up. While the player
# carries it he stays without it, but if they die (anywhere) the card comes back
# to him, and he comes back too if he was beaten.

const CARD_POP := Vector2(45, -170)   # how the card flies out when he's beaten
const PICKUP := preload("res://scripts/items/keycard_pickup.gd")

var card_taken := false

@onready var card: Node2D = $Visual/Keycard


func reset() -> void:
	super.reset()
	card.visible = not card_taken


# The player died carrying our card: it's ours again. If we're lying in pieces,
# get back up with it (it may have been in another room, which won't reset).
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
	debris.append(pickup)   # a room reset clears it (he gets the card back) unless it was picked up
