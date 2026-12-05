@tool
class_name CityBackdrop
extends Node2D

const SKY := preload("res://assets/sprites/city/sky.png")
const BUILDINGS := preload("res://assets/sprites/city/buildings.png")

@export var ground_floor_y := 0.0:
	set(value):
		ground_floor_y = value
		queue_redraw()
@export var home_x := 200.0:
	set(value):
		home_x = value
		queue_redraw()
@export_range(0.0, 20.0, 0.5, "suffix:px") var drop := 5.0:
	set(value):
		drop = value
		queue_redraw()
@export var show_in_editor := true:
	set(value):
		show_in_editor = value
		queue_redraw()

var _screens: Array[Rect2] = []
var _screen: Node2D


func _init() -> void:
	z_index = -100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	_screen = Node2D.new()
	_screen.draw.connect(_paint_screen)
	layer.add_child(_screen)


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		_screen.queue_redraw()
		return
	var screens := _room_screens()
	if screens != _screens:
		_screens = screens
		queue_redraw()


func _draw() -> void:
	if Engine.is_editor_hint() and show_in_editor:
		for screen in _screens:
			_paint(self, screen.position, screen.size, screen.get_center())


func _paint_screen() -> void:
	if is_visible_in_tree():
		_paint(_screen, Vector2.ZERO, get_viewport_rect().size, _on_screen().get_center())


func _on_screen() -> Rect2:
	var to_world := get_canvas_transform().affine_inverse()
	var top_left := to_local(to_world * Vector2.ZERO)
	var bottom_right := to_local(to_world * get_viewport_rect().size)
	return Rect2(top_left, bottom_right - top_left)


func _paint(canvas: CanvasItem, corner: Vector2, size: Vector2, center: Vector2) -> void:
	_blit(canvas, SKY, corner, Vector2.ZERO, size)
	var parallax := drop / Room.SCREEN.y
	var climb := maxf(ground_floor_y + Room.SCREEN.y / 2.0 - center.y, 0.0)
	var width := float(BUILDINGS.get_width())
	var at := Vector2(-fposmod(roundf((center.x - home_x) * parallax), width), roundf(climb * parallax))
	while at.x < size.x:
		_blit(canvas, BUILDINGS, corner, at, size)
		at.x += width


func _blit(canvas: CanvasItem, texture: Texture2D, corner: Vector2, at: Vector2, size: Vector2) -> void:
	var shown := Rect2(at, texture.get_size()).intersection(Rect2(Vector2.ZERO, size))
	if shown.has_area():
		canvas.draw_texture_rect_region(texture, Rect2(corner + shown.position, shown.size),
				Rect2(shown.position - at, shown.size))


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
