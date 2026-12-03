class_name SlimeCanvas
extends Node2D
# The slime pixels painted on one room's tiles (Slime makes one per room, the first time
# something gets slimed there, and puts it just above the room's Foreground tiles, so the
# slime is drawn over the tiles but under doors, guards and Dad).
#
# Works in world pixels. The room is split into CHUNK x CHUNK squares, each its own small
# texture, made the first time a pixel in it gets slimed. Only the squares that changed
# get re-uploaded, once a frame.

const CHUNK := 32

var _images := {}    # Vector2i chunk -> Image
var _sprites := {}   # Vector2i chunk -> Sprite2D showing it
var _dirty := {}     # chunks changed since the last upload


# Slimes world pixel `px`. Already slimed pixels keep their color unless `overwrite`.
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


# Wipes the slime off every pixel in `area` (world pixels), e.g. a tile that got smashed.
func erase(area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var px := Vector2i(x, y)
			var key := _chunk_of(px)
			var image: Image = _images.get(key)
			if image and image.get_pixelv(px - key * CHUNK).a > 0.0:
				image.set_pixelv(px - key * CHUNK, Color.TRANSPARENT)
				_mark(key)


# Wipes everything.
func clear() -> void:
	for sprite: Sprite2D in _sprites.values():
		sprite.queue_free()
	_images.clear()
	_sprites.clear()
	_dirty.clear()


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


# The first change in a frame queues one upload at the end of it.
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
