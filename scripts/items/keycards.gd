extends RefCounted

const LOOK := preload("res://scenes/items/keycard.tscn")
const CARRIED := preload("res://scripts/items/carried_keycard.gd")
const ON_BODY := Vector2(2, 3)
const CARD_NAME := "Keycard"
const FLY_IN_TIME := 0.25


static func make_look() -> Node2D:
	return LOOK.instantiate() as Node2D


static func player_card(player: Node) -> Node2D:
	if player == null:
		return null
	var body := player.get_node_or_null("MainBody")
	if body == null:
		return null
	return body.get_node_or_null(CARD_NAME) as Node2D


static func has_card(player: Node) -> bool:
	return player_card(player) != null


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


static func take(player: Node2D) -> Node2D:
	var card := player_card(player)
	if card == null:
		return null
	card.name = "CardInHand"
	var carried := card.get_node_or_null("Carried")
	if carried:
		carried.free()
	card.reparent(player)
	card.rotation = 0.0
	card.scale = Vector2.ONE
	card.skew = 0.0
	card.z_index = 1
	return card
