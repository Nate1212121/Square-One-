extends RefCounted
# Who's carrying the blue keycard. The card the player carries isn't part of their
# art: it's the keycard look (scenes/items/keycard.tscn) laid on top of their body
# (a child of MainBody), so it squashes and stretches with them, and keycard doors
# can take it off them again for the hand-over animation.
# The card doesn't survive death (see carried_keycard.gd).

const LOOK := preload("res://scenes/items/keycard.tscn")
const CARRIED := preload("res://scripts/items/carried_keycard.gd")
const ON_BODY := Vector2(2, 3)   # where the card sits on a 12x12 body (same spot as on the guard)
const CARD_NAME := "Keycard"
const FLY_IN_TIME := 0.25        # picked-up card flying onto the body


static func make_look() -> Node2D:
	return LOOK.instantiate() as Node2D


# The card on the player's body, or null if they don't have one.
static func player_card(player: Node) -> Node2D:
	if player == null:
		return null
	var body := player.get_node_or_null("MainBody")
	if body == null:
		return null
	return body.get_node_or_null(CARD_NAME) as Node2D


static func has_card(player: Node) -> bool:
	return player_card(player) != null


# Puts a card on the player's body, flying in from `from` (global position).
# `source`: the guard it came from, which gets it back if the player dies.
static func give(player: Node2D, from: Vector2, source: Node = null) -> void:
	if has_card(player):
		return
	var body := player.get_node_or_null("MainBody") as Node2D
	if body == null:
		return
	var card := make_look()
	card.name = CARD_NAME
	body.add_child(card)
	card.global_position = from
	var carried := CARRIED.new()
	carried.name = "Carried"
	carried.player = player
	carried.source = source
	card.add_child(carried)
	var tween := card.create_tween()
	tween.tween_property(card, "position", ON_BODY, FLY_IN_TIME) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Takes the card off the player's body and hands it over as a direct child of the
# player (same spot on screen), drawn above the body and fists. The caller owns it
# now (and frees it). Null if they don't have one.
static func take(player: Node2D) -> Node2D:
	var card := player_card(player)
	if card == null:
		return null
	card.name = "CardInHand"   # so has_card() is false right away
	var carried := card.get_node_or_null("Carried")
	if carried:
		carried.free()   # it's going into a reader: nothing to give back if they die now
	card.reparent(player)
	card.rotation = 0.0
	card.scale = Vector2.ONE
	card.skew = 0.0
	card.z_index = 1
	return card
