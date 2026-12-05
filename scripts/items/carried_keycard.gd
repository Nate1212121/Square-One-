extends Node

var player: Node
var source: Node
var _lost := false


func _process(_delta: float) -> void:
	var card := get_parent() as Node2D
	if not _lost:
		if DeathEffect.is_dying(player):
			_lost = true
			card.name = "LostKeycard"
			card.hide()
		return
	if DeathEffect.is_dying(player):
		return
	if is_instance_valid(source) and source.has_method("take_card_back"):
		source.take_card_back()
	card.queue_free()
