class_name BackyardShot
extends Node2D
# Dad's backyard as a close-up: at night in the intro (where the Council's spotlight catches
# him), at dawn in the ending (the trophy back home). The art is drawn at half size
# (200 x 114, backyard() in design-reference/src/build_story.py) and shown at 2x, so this
# node's children are placed in those half-size pixels. Dad stands on the lawn with a kid on
# each side; his trophy stands on the shelf in the window.

const NIGHT := preload("res://assets/sprites/story/backyard_night.png")
const DAWN := preload("res://assets/sprites/story/backyard_dawn.png")
const MINI_TROPHY := preload("res://assets/sprites/story/mini_trophy.png")
const SEARCHLIGHT := preload("res://assets/sprites/story/searchlight.png")
const LAWN_Y := 96.0                        # the lawn's top: Dad stands on it
const DAD_X := 64.0                         # where Dad plays catch
const WINDOW_TROPHY := Vector2(131, 54)     # the trophy on the window's shelf (its top-left)
const DOOR_X := 178.0                       # the middle of the back door

var dad: Node2D
var trophy: Sprite2D
var searchlight: Sprite2D


func _init(at_dawn := false) -> void:
	scale = Vector2(2, 2)
	add_sprite(DAWN if at_dawn else NIGHT, Vector2.ZERO)
	trophy = add_sprite(MINI_TROPHY, WINDOW_TROPHY)
	searchlight = add_sprite(SEARCHLIGHT, Vector2(DAD_X - SEARCHLIGHT.get_width() / 2.0, 0))
	searchlight.hide()
	dad = CutsceneTools.dad_puppet()
	dad.position = Vector2(DAD_X, LAWN_Y - 6)
	add_child(dad)


# A sprite with its top-left at `at` (in the shot's half-size pixels).
func add_sprite(texture: Texture2D, at: Vector2, parent: Node = self) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	parent.add_child(sprite)
	return sprite
