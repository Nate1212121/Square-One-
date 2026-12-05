@tool
class_name CityBackdrop
extends Node2D
## The night city outside the tower, drawn behind every room: the title screen's
## city (title_city.png), cut into a sky and its buildings by
## art/generators/city.py. You see it through the window glass in the office
## background tiles (and anywhere a room's Background layer is left empty).
## Lives in tower.tscn, under the Tower.
##
## Perspective: the sky, the moon, the clouds and the stars are so far away
## that they never move on screen. The buildings move a little with the camera.
## Every floor you climb (one screen, 224 px) lowers them by Drop px, so the
## higher the floor, the lower the city sits in the windows, and the low
## rooftops sink out of view first. Going sideways shifts them by the same
## fraction (they wrap sideways). On the ground floor, with the camera in the
## middle of the first room (Home X), it's the title screen's picture exactly.
## Below the ground floor they stay as drawn.
##
## In game it's painted on a layer of its own behind the world, in screen
## pixels: when the camera zooms in or out (the rooms' intro pans, the
## binoculars, the ending's close-up) it still just fills the screen, pixel for
## pixel, so no edge of it ever shows. In the editor every screen of the tower
## shows what its windows will show in game (as if the camera were in the
## middle of that screen), so you can see the view while painting windows.

const SKY := preload("res://assets/sprites/city/sky.png")
const BUILDINGS := preload("res://assets/sprites/city/buildings.png")

## The top of the ground floor's row of screens, in the Tower's coordinates.
## Floors above it see the city lower.
@export var ground_floor_y := 0.0:
	set(value):
		ground_floor_y = value
		queue_redraw()
## Where the camera's middle sees the buildings just where the title has them
## (the middle of the first room).
@export var home_x := 200.0:
	set(value):
		home_x = value
		queue_redraw()
## How many px lower the buildings sit for every floor you climb (and how many
## px they shift for every screen you go sideways).
@export_range(0.0, 20.0, 0.5, "suffix:px") var drop := 5.0:
	set(value):
		drop = value
		queue_redraw()
## Draw the city behind the rooms in the editor too.
@export var show_in_editor := true:
	set(value):
		show_in_editor = value
		queue_redraw()

var _screens: Array[Rect2] = []   # editor: every screen of every room, last we drew
var _screen: Node2D               # game: what the city is painted on, behind the world


func _init() -> void:
	z_index = -100   # (editor: behind every room's tiles)
	process_mode = Node.PROCESS_MODE_ALWAYS   # follows the camera even while the game is paused


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var layer := CanvasLayer.new()
	layer.layer = -100   # behind the world (the rooms are on layer 0)
	add_child(layer)
	_screen = Node2D.new()
	_screen.draw.connect(_paint_screen)
	layer.add_child(_screen)


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		_screen.queue_redraw()   # follows the camera
		return
	var screens := _room_screens()
	if screens != _screens:
		_screens = screens
		queue_redraw()


func _draw() -> void:
	if Engine.is_editor_hint() and show_in_editor:
		for screen in _screens:
			_paint(self, screen.position, screen.size, screen.get_center())


# Game: the city as the camera sees it, painted in screen pixels.
func _paint_screen() -> void:
	if is_visible_in_tree():
		_paint(_screen, Vector2.ZERO, get_viewport_rect().size, _on_screen().get_center())


# The part of the world the camera shows, in this node's coordinates.
func _on_screen() -> Rect2:
	var to_world := get_canvas_transform().affine_inverse()
	var top_left := to_local(to_world * Vector2.ZERO)
	var bottom_right := to_local(to_world * get_viewport_rect().size)
	return Rect2(top_left, bottom_right - top_left)


# The city as seen by a camera with the middle of its screen at `center` (in
# this node's coordinates), painted onto `canvas` with the screen's top left at
# `corner`, `size` big.
func _paint(canvas: CanvasItem, corner: Vector2, size: Vector2, center: Vector2) -> void:
	_blit(canvas, SKY, corner, Vector2.ZERO, size)
	var parallax := drop / Room.SCREEN.y
	# How far the camera is above the middle of the ground floor (never below it)
	var climb := maxf(ground_floor_y + Room.SCREEN.y / 2.0 - center.y, 0.0)
	var width := float(BUILDINGS.get_width())
	# Down as the camera climbs, left as it goes right, side by side forever
	var at := Vector2(-fposmod(roundf((center.x - home_x) * parallax), width), roundf(climb * parallax))
	while at.x < size.x:
		_blit(canvas, BUILDINGS, corner, at, size)
		at.x += width


# Paints the part of `texture` (its top left `at` on the screen) that's on the
# screen, so neighboring screens in the editor don't paint over each other.
func _blit(canvas: CanvasItem, texture: Texture2D, corner: Vector2, at: Vector2, size: Vector2) -> void:
	var shown := Rect2(at, texture.get_size()).intersection(Rect2(Vector2.ZERO, size))
	if shown.has_area():
		canvas.draw_texture_rect_region(texture, Rect2(corner + shown.position, shown.size),
				Rect2(shown.position - at, shown.size))


# Editor: every screen of every room in the tower, in this node's coordinates.
func _room_screens() -> Array[Rect2]:
	var screens: Array[Rect2] = []
	var tower := get_parent()
	if tower == null or not tower.has_method("get_rooms"):
		return screens
	for room: Room in tower.get_rooms():
		var corner := to_local(room.global_position)
		for sy in room.size_in_screens.y:
			for sx in room.size_in_screens.x:
				screens.append(Rect2(corner + Room.SCREEN * Vector2(sx, sy), Room.SCREEN))
	return screens
