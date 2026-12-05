@tool
extends RefCounted

const Z := -3
const OUTLINE := Color("17151f")
const STEEL := Color("555a72")
const STEEL_L := Color("7f859c")
const CLAMP_SPACING := 24
const BOX := 6


static func run(canvas: CanvasItem, from: Vector2, to: Vector2, core: Color, lit: bool, dashed: bool,
		along: int, time: float, pulse_spacing := 10, pulse_speed := 30.0, stop: Rect2 = Rect2()) -> bool:
	var length := int(from.distance_to(to))
	var step := Vector2.ZERO if length == 0 else (to - from) / length
	var across := Vector2(1, 0) if absf(step.y) > 0.5 else Vector2(0, 1)
	var shade := core.darkened(0.35)
	var bright := core.lightened(0.55)
	var moving := int(time * pulse_speed)
	for i in length + 1:
		var at := from + step * i
		if stop.has_area() and stop.has_point(at + Vector2(0.5, 0.5)):
			return false
		var d := along + i
		var c := core
		var s := shade
		if dashed and d % 6 >= 3:
			c = core.darkened(0.6)
			s = c
		elif lit and posmod(d - moving, pulse_spacing) < 2:
			c = bright
		canvas.draw_rect(Rect2(at - across, Vector2.ONE), OUTLINE)
		canvas.draw_rect(Rect2(at, Vector2.ONE), c)
		canvas.draw_rect(Rect2(at + across, Vector2.ONE), s)
		canvas.draw_rect(Rect2(at + across * 2, Vector2.ONE), OUTLINE)
		if d % CLAMP_SPACING == CLAMP_SPACING / 2 and i > 2 and i < length - 2:
			var a := at - across * 2
			canvas.draw_rect(Rect2(a, Vector2.ONE + across * 5), STEEL)
			canvas.draw_rect(Rect2(a + step, Vector2.ONE + across * 5), STEEL_L)
	return true


static func box(canvas: CanvasItem, at: Vector2) -> void:
	var r := Rect2(at - Vector2(BOX / 2 - 1, BOX / 2 - 1), Vector2(BOX, BOX))
	canvas.draw_rect(r, OUTLINE)
	canvas.draw_rect(r.grow(-1), STEEL)
	canvas.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(BOX - 2, 1)), STEEL_L)


static func wire(canvas: CanvasItem, points: PackedVector2Array, core: Color, lit: bool, dashed: bool,
		time: float, stop: Rect2 = Rect2()) -> void:
	var along := 0
	var corners := 0
	for k in points.size() - 1:
		if not run(canvas, points[k], points[k + 1], core, lit, dashed, along, time, 10, 30.0, stop):
			break
		along += int(points[k].distance_to(points[k + 1]))
		corners = k + 1
	for k in range(1, mini(corners + 1, points.size() - 1)):
		box(canvas, points[k])
