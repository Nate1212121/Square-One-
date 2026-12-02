extends Node
# Rides along on the keycard the player is carrying (Keycards.give adds it).
# Keycards don't survive death: when the player dies the card vanishes with them,
# and once they've respawned the guard it came from gets it back (see
# KeycardGuard.take_card_back), so it can be won again.

var player: Node
var source: Node   # the KeycardGuard the card came from (may be null)
var _lost := false


func _process(_delta: float) -> void:
	var card := get_parent() as Node2D
	if not _lost:
		if DeathEffect.is_dying(player):
			_lost = true
			card.name = "LostKeycard"   # so has_card() is false right away
			card.hide()
		return
	# Wait until the respawn is done (the room has reset by then), then hand it back
	if DeathEffect.is_dying(player):
		return
	if is_instance_valid(source) and source.has_method("take_card_back"):
		source.take_card_back()
	card.queue_free()
