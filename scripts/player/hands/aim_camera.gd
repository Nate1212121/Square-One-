class_name AimCamera
extends Node

@export var zoom_amount := 1.25
@export var zoom_time := 2.0
@export var vignette_strength := 0.95
@export var vignette_fade := 0.15
@export var ease_back_time := 0.3
@export var screen_margin := 16.0
@export var slide_speed := 6.0
@export var air_shake := 0.2

var camera: Camera2D
var base_zoom := Vector2.ONE
var vignette: TextureRect
var ease_back: Tween
var slide := Vector2.ZERO
var applied_offset := Vector2.ZERO
var active := false
var in_air := false

@onready var player: Node2D = get_parent().get_parent()


func _ready() -> void:
	process_priority = 100
	vignette = make_vignette()


func start() -> void:
	active = true
	if ease_back and ease_back.is_running():
		ease_back.kill()
	else:
		camera = get_viewport().get_camera_2d()
		if camera:
			base_zoom = camera.zoom
	if camera:
		slide = camera.offset
		applied_offset = camera.offset


func follow(aim_time: float, target: Vector2, mid_air: bool, real_delta: float) -> void:
	in_air = mid_air
	vignette.modulate.a = clampf(aim_time / vignette_fade, 0.0, 1.0) * vignette_strength
	if camera == null:
		return
	var zoom_progress := smoothstep(0.0, 1.0, clampf(aim_time / zoom_time, 0.0, 1.0))
	camera.zoom = base_zoom * lerpf(1.0, zoom_amount, zoom_progress)
	slide = slide.lerp(wanted_slide(target), 1.0 - exp(-slide_speed * real_delta))


func stop() -> void:
	active = false
	slide = Vector2.ZERO
	ease_back = create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	ease_back.tween_property(vignette, "modulate:a", 0.0, ease_back_time)
	if camera:
		ease_back.tween_property(camera, "zoom", base_zoom, ease_back_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ease_back.tween_property(camera, "offset", Vector2.ZERO, ease_back_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _process(_delta: float) -> void:
	if not active or camera == null:
		return
	var shake := camera.offset - applied_offset
	if in_air:
		shake *= air_shake
	camera.offset = slide + shake
	applied_offset = camera.offset


func wanted_slide(target: Vector2) -> Vector2:
	var half_screen := get_viewport().get_visible_rect().size / camera.zoom / 2.0
	var center := camera.global_position
	var dad := player.global_position
	var want := center
	for axis in 2:
		var dad_low := dad[axis] - half_screen[axis] + screen_margin
		var dad_high := dad[axis] + half_screen[axis] - screen_margin
		var low := maxf(dad_low, target[axis] - half_screen[axis] + screen_margin)
		var high := minf(dad_high, target[axis] + half_screen[axis] - screen_margin)
		if low <= high:
			want[axis] = clampf(center[axis], low, high)
		else:
			want[axis] = clampf((dad[axis] + target[axis]) / 2.0, dad_low, dad_high)

	if camera is RoomCamera and camera.has_room:
		var room: Rect2 = camera.current_room
		for axis in 2:
			var low := room.position[axis] + half_screen[axis]
			var high := room.end[axis] - half_screen[axis]
			if low > high:
				want[axis] = room.get_center()[axis]
			else:
				want[axis] = clampf(want[axis], low, high)
	return want - center


func make_vignette() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 1)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)

	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate.a = 0.0

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	layer.add_child(rect)
	return rect


func _exit_tree() -> void:
	if active and is_instance_valid(camera):
		camera.zoom = base_zoom
