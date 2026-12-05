class_name SlimeCanvas
extends Node2D

const CHUNK := 32

var _images := {}
var _sprites := {}
var _dirty := {}


func paint(px: Vector2i, color: Color, overwrite := false) -> void:
	var key := _chunk_of(px)
	var image: Image = _images.get(key)
	if image == null:
		image = _new_chunk(key)
	var at := px - key * CHUNK
	if not overwrite and image.get_pixelv(at).a > 0.0:
		return
	image.set_pixelv(at, color)
	_mark(key)


func is_painted(px: Vector2i) -> bool:
	var image: Image = _images.get(_chunk_of(px))
	return image != null and image.get_pixelv(px - _chunk_of(px) * CHUNK).a > 0.0


func erase(area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var px := Vector2i(x, y)
			var key := _chunk_of(px)
			var image: Image = _images.get(key)
			if image and image.get_pixelv(px - key * CHUNK).a > 0.0:
				image.set_pixelv(px - key * CHUNK, Color.TRANSPARENT)
				_mark(key)


func _chunk_of(px: Vector2i) -> Vector2i:
	return Vector2i(floori(px.x / float(CHUNK)), floori(px.y / float(CHUNK)))


func _new_chunk(key: Vector2i) -> Image:
	var image := Image.create_empty(CHUNK, CHUNK, false, Image.FORMAT_RGBA8)
	_images[key] = image
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = Vector2(key * CHUNK)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = ImageTexture.create_from_image(image)
	add_child(sprite)
	_sprites[key] = sprite
	return image


func _mark(key: Vector2i) -> void:
	if _dirty.is_empty():
		_upload.call_deferred()
	_dirty[key] = true


func _upload() -> void:
	for key: Vector2i in _dirty:
		var sprite: Sprite2D = _sprites.get(key)
		if sprite:
			(sprite.texture as ImageTexture).update(_images[key])
	_dirty.clear()
