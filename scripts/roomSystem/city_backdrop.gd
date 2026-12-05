@tool
class_name CityBackdrop
extends Node2D

const SKY := preload("res://assets/sprites/city/sky.png")
const FAR := preload("res://assets/sprites/city/city_far.png")
const MID := preload("res://assets/sprites/city/city_mid.png")
const NEAR := preload("res://assets/sprites/city/city_near.png")
const ART_TOP := -40.0

@export var ground_floor_y := 0.0:
	set(value):
		ground_floor_y = value
		queue_redraw()
@export_range(0.0, 40.0, 0.5, "suffix:px") var far_drop := 2.0:
	set(value):
		far_drop = value
		queue_redraw()
@export_range(0.0, 40.0, 0.5, "suffix:px") var mid_drop := 5.0:
	set(value):
		mid_drop = value
		queue_redraw()
@export_range(0.0, 40.0, 0.5, "suffix:px") var near_drop := 10.0:
	set(value):
		near_drop = value
		queue_redraw()
@export var show_in_editor := true:
	set(value):
		show_in_editor = value
		queue_redraw()

var _fills := {}
var _screens: Array[Rect2] = []


func _init() -> void:
	z_index = -100


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		queue_redraw()
		return
	var screens := _room_screens()
	if screens != _screens:
		_screens = screens
		queue_redraw()


func _draw() -> void:
	if Engine.is_editor_hint():
		if show_in_editor:
			for screen in _screens:
				_draw_view(screen)
		return
	_draw_view(_on_screen())


func _on_screen() -> Rect2:
	var to_world := get_canvas_transform().affine_inverse()
	var top_left := to_local(to_world * Vector2.ZERO)
	var bottom_right := to_local(to_world * get_viewport_rect().size)
	return Rect2(top_left, bottom_right - top_left)


func _draw_view(view: Rect2) -> void:
	if view.size.x <= SKY.get_width() and view.size.y <= SKY.get_height():
		_draw_clipped(SKY, Rect2(view.position, SKY.get_size()), view)
	else:
		draw_texture_rect(SKY, view, false)
	var climb := ground_floor_y + Room.SCREEN.y / 2.0 - view.get_center().y
	_draw_layer(FAR, far_drop, view, climb)
	_draw_layer(MID, mid_drop, view, climb)
	_draw_layer(NEAR, near_drop, view, climb)


func _draw_layer(texture: Texture2D, drop: float, view: Rect2, climb: float) -> void:
	var parallax := drop / Room.SCREEN.y
	var size := texture.get_size()
	var left := -fposmod(roundf(view.get_center().x * parallax), size.x)
	var top := roundf(ART_TOP + climb * parallax)
	var x := left
	while x < view.size.x:
		_draw_clipped(texture, Rect2(view.position + Vector2(x, top), size), view)
		x += size.x
	var bottom := top + size.y
	if bottom < view.size.y:
		draw_rect(Rect2(view.position.x, view.position.y + bottom, view.size.x, view.size.y - bottom), _fill(texture))


func _draw_clipped(texture: Texture2D, rect: Rect2, view: Rect2) -> void:
	var shown := rect.intersection(view)
	if not shown.has_area():
		return
	draw_texture_rect_region(texture, shown, Rect2(shown.position - rect.position, shown.size))


func _fill(texture: Texture2D) -> Color:
	if not _fills.has(texture):
		var image := texture.get_image()
		_fills[texture] = image.get_pixel(0, image.get_height() - 1) if image else Color.BLACK
	return _fills[texture]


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
