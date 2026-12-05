@tool
class_name AudienceRow
extends Node2D
## One row of the audience, between the camera and the stage (the award room:
## scenes/rooms/award_hall/award_room.tscn). Seen from behind: slimes in their
## seats, watching the stage. The rows are foreground parallax: the nearer the
## camera a row is (the bigger its Depth), the faster it slides by as the camera
## pans, so the room has depth.
##
## Put the node where the camera's centre is when the row should sit just as
## you see it in the editor (the middle of the room). Seats repeat sideways
## forever, cut off at the edges of the room the row is in.
##
## For a cutscene, keyframe Rise (0 = sunk low, 1 = risen up into view) and
## Excitement (0 = sitting still, 1 = bobbing along, 2 = cheering).
## The art comes from art/generators/award_hall.py.

## How fast the row slides by compared with the room behind it: 1 = with the
## room, 2 = twice as fast. Nearer rows get bigger numbers.
@export_range(1.0, 4.0, 0.05) var depth := 1.5:
	set(value):
		depth = value
		queue_redraw()
## The slimes, one frame per look, side by side, each frame one seat wide.
@export var slimes: Texture2D:
	set(value):
		slimes = value
		queue_redraw()
## How many looks (frames) Slimes has: plain, tall, squat, glancing, bow, kids.
@export var looks := 6:
	set(value):
		looks = maxi(1, value)
		queue_redraw()
## How often each look turns up (one weight per look; empty = all the same).
@export var look_weights := PackedFloat32Array([40, 14, 14, 12, 8, 12]):
	set(value):
		look_weights = value
		queue_redraw()
## The back of one seat. Its width is the distance from seat to seat.
@export var seat: Texture2D:
	set(value):
		seat = value
		queue_redraw()
## Where the tops of the seat backs are once risen (Rise 1), in screen pixels
## from the top of the screen (the screen is 224 tall).
@export var seat_top := 180:
	set(value):
		seat_top = value
		queue_redraw()
## How much lower the row sits at Rise 0.
@export var sunk := 24:
	set(value):
		sunk = value
		queue_redraw()
## How far down behind the seat back each slime sits.
@export var sink := 5:
	set(value):
		sink = value
		queue_redraw()
## Fills everything under the seat backs (the shadow between this row and the next).
@export var under_color := Color(0.035, 0.04, 0.08):
	set(value):
		under_color = value
		queue_redraw()
## 0 = sunk, 1 = risen into view.
@export_range(0.0, 1.0, 0.01) var rise := 0.0:
	set(value):
		rise = value
		queue_redraw()
## How spread out in time the slimes are as the row rises (0 = all together).
@export_range(0.0, 0.9, 0.01) var rise_spread := 0.35:
	set(value):
		rise_spread = value
		queue_redraw()
## 0 = sitting still, 1 = bobbing along, 2 = cheering.
@export_range(0.0, 2.0, 0.01) var excitement := 0.0
## How high a slime hops when cheering, in pixels.
@export var hop := 4.0
## Changes which slime sits where.
@export var seed := 0:
	set(value):
		seed = value
		queue_redraw()

var _t := 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if slimes == null or seat == null:
		return
	var view := _view()
	var clip := _room_rect().intersection(view)
	if not clip.has_area():
		return
	var pitch := seat.get_width()
	var frame := Vector2(slimes.get_width() / float(looks), slimes.get_height())
	var seat_size := seat.get_size()
	# The row slides Depth times as far as the camera, the other way (on screen).
	var center := view.get_center()
	var shift := (-center * depth).round()
	# Seat 0 sits in the middle of the screen when the camera is at its home spot.
	var first_x := floorf(view.size.x / 2.0 - pitch / 2.0) + shift.x
	var from := floori(-first_x / pitch) - 1
	var to := ceili((view.size.x - first_x) / pitch) + 1
	for i in range(from, to + 1):
		var h := _hash(i)
		var x := view.position.x + first_x + i * pitch
		if x + pitch <= clip.position.x or x >= clip.end.x:
			continue
		# Rising: each seat a little after or before the others
		var lag := float(h % 1000) / 1000.0 * rise_spread
		var r := clampf((rise - lag) / (1.0 - rise_spread), 0.0, 1.0)
		r = r * r * (3.0 - 2.0 * r)
		var top := view.position.y + seat_top + shift.y + roundf(sunk * (1.0 - r))
		var look := _pick_look(h)
		var slime_y := top - frame.y + sink - _bounce(h)
		_blit(slimes, Rect2(Vector2(look * frame.x, 0), frame), Vector2(x + (pitch - frame.x) / 2.0, slime_y), clip)
		_fill(Rect2(x, top + seat_size.y - 1, pitch, view.end.y - top - seat_size.y + 1), clip)
		_blit(seat, Rect2(Vector2.ZERO, seat_size), Vector2(x, top), clip)


# How far up a slime is, right now: sitting still (now and then settling a
# pixel), bobbing along, or hopping up and down cheering.
func _bounce(h: int) -> float:
	var phase := float((h >> 10) % 1000) / 1000.0 * TAU
	if excitement <= 0.01:
		return -1.0 if sin(_t * 0.9 + phase * 5.0) > 0.94 else 0.0
	var speed := 4.0 + 3.0 * excitement
	var height := hop * clampf(excitement, 0.0, 2.0) / 2.0
	return roundf(absf(sin(_t * speed + phase)) * height)


func _pick_look(h: int) -> int:
	if look_weights.size() < looks:
		return (h >> 20) % looks
	var total := 0.0
	for i in looks:
		total += look_weights[i]
	var roll := float((h >> 20) % 10007) / 10007.0 * total
	for i in looks:
		roll -= look_weights[i]
		if roll < 0.0:
			return i
	return 0


func _hash(i: int) -> int:
	var h := i * 73856093 ^ (seed + 1) * 19349663
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return absi(h)


# Draws the part of `src` (put at `at`) that's inside `clip`.
func _blit(texture: Texture2D, src: Rect2, at: Vector2, clip: Rect2) -> void:
	var dst := Rect2(at.round(), src.size)
	var shown := dst.intersection(clip)
	if shown.has_area():
		draw_texture_rect_region(texture, shown, Rect2(src.position + shown.position - dst.position, shown.size))


func _fill(rect: Rect2, clip: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var shown := rect.intersection(clip)
	if shown.has_area():
		draw_rect(shown, under_color)


# The part of the world the camera shows, in this node's coordinates. In the
# editor: one screen with its centre on this node (the row's home spot).
func _view() -> Rect2:
	if Engine.is_editor_hint() or not is_inside_tree():
		return Rect2(-Room.SCREEN / 2.0, Room.SCREEN)
	var to_world := get_canvas_transform().affine_inverse()
	var top_left := to_local(to_world * Vector2.ZERO)
	var bottom_right := to_local(to_world * get_viewport_rect().size)
	return Rect2(top_left, bottom_right - top_left)


# The room the row is in, in this node's coordinates (it never draws outside it).
func _room_rect() -> Rect2:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	if node == null:
		return Rect2(-Vector2.ONE * 1e6, Vector2.ONE * 2e6)
	var room := node as Room
	return Rect2(to_local(room.global_position), Room.SCREEN * Vector2(room.size_in_screens))
