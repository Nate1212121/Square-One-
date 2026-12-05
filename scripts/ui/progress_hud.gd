class_name ProgressHud
extends CanvasLayer
# How far Dad has got (the user, 2026-12-04: "add a progress bar so the player sees their own
# progress"): first the way to the trophy, then, once it's taken, the escape to the roof.
# - Always on: a thin see-through line along the very top of the screen (over the countdown's
#   top edge, not its digits), gold to the trophy, green for the escape.
# - On reaching a room further on than any before: after a moment, a small plate in the middle
#   of the screen ("to the trophy  45%") whose bar runs up from the old percentage to the new
#   one, holds, and fades. The game keeps going under it.
# Progress is the furthest room reached in the Tower's order (going back never lowers it): to
# the trophy = furthest / the trophy room's place (there = 100%); the escape = how far from the
# trophy room to the roof. StoryDirector adds it (game.tscn). Hidden in cutscenes, while Dad is
# dying and once the climb is over. Real time, like hold_to_skip.gd; it pauses with the game.

const FONT := preload("res://assets/fonts/PIXY.ttf")
const FONT_SIZE := 10            # (PIXY is crisp at 10, 20, 30, 40)
const SCREEN := Vector2i(400, 225)
const LAYER := 21                # over the story HUD (20), under hold-to-skip (30) and the pause menu (60)
const TROPHY_ROOM := "TrophyRoom"
const START_ROOM := "AwardRoom"  # the bar starts once the award ceremony here is over (the user, 2026-12-04)
const ROOF := "Roof"

const GOLD := Color("e8c270")    # to the trophy
const GREEN := Color("8dcf7f")   # the escape

# The thin line along the top: rows 1 and 2, above the countdown's digits and the "R" hint.
const STRIP := Rect2i(4, 1, 392, 2)
const STRIP_TRACK := Color(0, 0, 0, 0.3)
const STRIP_FILL_ALPHA := 0.7
const STRIP_FADE := 0.2

# The plate in the middle (hold_to_skip.gd's plate, text and track)
const BIG_BAR := Vector2i(160, 6)
const PAD := Vector2i(5, 4)
const ROW_GAP := 4               # between the words and the bar
const CAP_H := 5                 # PIXY's letters at 10 px are 5 px tall...
const CAP_SKIP := 4              # ...under 4 px of empty ascent (measured from a capture)
const TEXT := Color(0.85, 0.84, 0.92)   # the theme's off-white
const PLATE := Color(0, 0, 0, 0.55)
const TRACK := Color(1, 1, 1, 0.18)

const WAIT := 0.4                # after coming into the room (and until no cutscene is playing)
const GROW := 0.7                # the bar runs up to the new percentage (ease out)
const HOLD := 0.8
const FADE_IN := 0.15
const FADE_OUT := 0.4
const MAX_STEP := 0.1            # (a hitch, or coming back from the pause menu, can't jump it)

enum Phase { TROPHY, ESCAPE }
enum Pop { IDLE, WAIT, GROW, HOLD, FADE }

var director: Node
var tower: Node
var furthest := -1               # the furthest room reached, as a place in the Tower's order
var phase := Phase.TROPHY
var progress := 0.0              # 0..1 of the current phase

var _order := {}                 # room name -> its place in the Tower's order
var _trophy_at := -1
var _start_at := 0
var _started := false            # the award ceremony is over: from here on the bar shows
var _roof_at := -1
var _pop := Pop.IDLE
var _pop_t := 0.0
var _pop_phase := Phase.TROPHY
var _from := 0.0
var _to := 0.0
var _shown := 0.0                # what the plate's bar shows right now
var _strip: Control
var _plate: Control
var _last_usec := 0


func _ready() -> void:
	layer = LAYER
	_strip = Control.new()
	_strip.name = "Strip"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.size = Vector2(SCREEN)
	_strip.modulate.a = 0.0
	_strip.draw.connect(_draw_strip)
	add_child(_strip)
	_plate = Control.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.size = Vector2(BIG_BAR.x + PAD.x * 2, PAD.y + CAP_H + ROW_GAP + BIG_BAR.y + PAD.y)
	_plate.position = Vector2(floori((SCREEN.x - _plate.size.x) / 2.0), floori((SCREEN.y - _plate.size.y) / 2.0))
	_plate.modulate.a = 0.0
	_plate.hide()
	_plate.draw.connect(_draw_plate)
	add_child(_plate)
	_last_usec = Time.get_ticks_usec()


# The plate's state, for tests: "idle", "wait", "grow", "hold" or "fade".
func popup_state() -> String:
	return String(Pop.keys()[_pop]).to_lower()


func phase_name() -> String:
	return _label(phase)


func _label(which: Phase) -> String:
	return "to the trophy" if which == Phase.TROPHY else "escape"


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last_usec) / 1000000.0, MAX_STEP)   # real time, whatever Engine.time_scale is
	_last_usec = now
	if not _find_things():
		return
	var busy := bool(director.busy)
	var over := bool(director.climb_over)

	var here := _room_place()
	if over and _roof_at >= 0:
		here = _roof_at   # (the ending has the roof: the climb is done)
	if here > furthest:
		if furthest < 0 or not _started:
			furthest = here   # (the room the game starts in, or still before the ceremony: nothing to show)
		else:
			var before := furthest
			furthest = here
			_on_further(before)
	if not _started and _ceremony_over():
		# The award ceremony just ended: the bar comes in at 0%, as if Dad had just come
		# through a door (the user, 2026-12-04)
		_started = true
		var before_start := maxi(furthest, _start_at)
		furthest = before_start
		_pop = Pop.IDLE
		_on_further(before_start)
	phase = Phase.ESCAPE if _escaping() else Phase.TROPHY
	progress = _progress_at(furthest, phase)
	if _pop != Pop.IDLE and _pop_phase != phase:
		_stop_popup()   # (the trophy was just taken: the escape starts from nothing, no old plate)

	var player = director.get("player")
	var dying: bool = player != null and is_instance_valid(player) and DeathEffect.is_dying(player)
	_update_popup(dt, busy or over or dying)   # (dying: also a player frozen for a cutscene)

	var strip_on := _started and not busy and not over and not dying and furthest >= 0
	_strip.modulate.a = move_toward(_strip.modulate.a, 1.0 if strip_on else 0.0, dt / STRIP_FADE)
	_strip.visible = _strip.modulate.a > 0.0
	if _strip.visible:
		_strip.queue_redraw()


# A room further on than any before: the plate shows the bar going up to it.
func _on_further(before: int) -> void:
	var now_phase := Phase.ESCAPE if _escaping() else Phase.TROPHY
	if _pop == Pop.IDLE or _pop_phase != now_phase:
		_from = _progress_at(before, now_phase)
		_shown = _from
		_pop = Pop.WAIT
		_pop_t = 0.0
	elif _pop != Pop.WAIT:
		_from = _shown   # (on its way up already: it carries on from where it is to the new room)
		_pop = Pop.GROW
		_pop_t = 0.0
	_pop_phase = now_phase
	_to = _progress_at(furthest, now_phase)


# The award ceremony has played (or Dad is already past the award hall: the floor select, a checkpoint).
func _ceremony_over() -> bool:
	if furthest > _start_at:
		return true
	var hall: Node = tower.get_node_or_null(START_ROOM) if tower else null
	if hall == null:
		return true
	var cut: Node = hall.get_node_or_null("AwardCutscene")
	if cut == null:
		return true
	return bool(cut.get("_played")) and not bool(cut.get("playing")) and not bool(director.busy)


func _stop_popup() -> void:
	_pop = Pop.IDLE
	_plate.modulate.a = 0.0
	_plate.hide()


func _update_popup(dt: float, held: bool) -> void:
	if _pop == Pop.IDLE:
		return
	if not held:   # (a cutscene or a death stops it where it is, out of sight)
		_pop_t += dt
		match _pop:
			Pop.WAIT:
				if _pop_t >= WAIT:
					_pop = Pop.GROW
					_pop_t = 0.0
			Pop.GROW:
				var k := clampf(_pop_t / GROW, 0.0, 1.0)
				_shown = lerpf(_from, _to, 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k))   # ease out
				if k >= 1.0:
					_pop = Pop.HOLD
					_pop_t = 0.0
			Pop.HOLD:
				if _pop_t >= HOLD:
					_pop = Pop.FADE
					_pop_t = 0.0
	var showing := not held and (_pop == Pop.GROW or _pop == Pop.HOLD)
	if showing:
		_plate.modulate.a = move_toward(_plate.modulate.a, 1.0, dt / FADE_IN)
	else:
		_plate.modulate.a = move_toward(_plate.modulate.a, 0.0, dt / FADE_OUT)
	if _pop == Pop.FADE and _plate.modulate.a <= 0.0:
		_pop = Pop.IDLE
	_plate.visible = _plate.modulate.a > 0.0
	if _plate.visible:
		_plate.queue_redraw()


# --- Where Dad is -----------------------------------------------------------------

func _find_things() -> bool:
	if director == null or not is_instance_valid(director):
		director = get_tree().get_first_node_in_group("story_director")
		if director == null:
			return false
	if tower == null or not is_instance_valid(tower):
		tower = get_tree().root.find_child("Tower", true, false)
		if tower == null or not tower.has_method("get_rooms"):
			tower = null
			return false
		_order.clear()
		var rooms: Array = tower.get_rooms()
		for i in rooms.size():
			_order[String(rooms[i].name)] = i
		# (names, not the nodes: the ending clears the rooms below the roof away)
		_trophy_at = int(_order.get(TROPHY_ROOM, -1))
		_start_at = int(_order.get(START_ROOM, 0))
		_roof_at = int(_order.get(ROOF, rooms.size() - 1))
	return true


# The place in the Tower's order of the room Dad is in (-1: none).
func _room_place() -> int:
	var here = tower.get("current")
	if here == null or not is_instance_valid(here):
		here = director.get("_here")
	if here == null or not is_instance_valid(here):
		return -1
	return int(_order.get(String(here.name), -1))


# The trophy's been taken (or the building's awake): the escape is on.
func _escaping() -> bool:
	if bool(director.woken) or _trophy_at < 0:
		return true
	for trophy in get_tree().get_nodes_in_group("trophy"):
		if trophy.get("taken"):
			return true
	return false


func _progress_at(place: int, which: Phase) -> float:
	if place < 0:
		return 0.0
	if which == Phase.TROPHY:
		var span := _trophy_at - _start_at
		return 1.0 if span <= 0 else clampf(float(place - _start_at) / span, 0.0, 1.0)
	var start := maxi(_trophy_at, 0)
	if _roof_at <= start:
		return 1.0
	return clampf(float(place - start) / (_roof_at - start), 0.0, 1.0)


# --- Drawing (every edge on a whole pixel) ------------------------------------------

func _draw_strip() -> void:
	var value := _shown if _pop != Pop.IDLE else progress
	var fill := GOLD if (_pop_phase if _pop != Pop.IDLE else phase) == Phase.TROPHY else GREEN
	fill.a = STRIP_FILL_ALPHA
	_strip.draw_rect(STRIP, STRIP_TRACK)
	var filled := roundi(STRIP.size.x * value)
	if filled > 0:
		_strip.draw_rect(Rect2i(STRIP.position, Vector2i(filled, STRIP.size.y)), fill)


func _draw_plate() -> void:
	var plate_size := Vector2i(_plate.size)
	_plate.draw_rect(Rect2i(Vector2i.ZERO, plate_size), PLATE)
	var baseline := PAD.y + roundi(FONT.get_ascent(FONT_SIZE)) - CAP_SKIP   # (the letters' tops on PAD.y)
	_plate.draw_string(FONT, Vector2(PAD.x, baseline), _label(_pop_phase), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
	var percent := "%d%%" % roundi(_shown * 100.0)
	var percent_w := ceili(FONT.get_string_size(percent, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	_plate.draw_string(FONT, Vector2(plate_size.x - PAD.x - percent_w, baseline), percent, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
	var bar := Rect2i(PAD.x, PAD.y + CAP_H + ROW_GAP, BIG_BAR.x, BIG_BAR.y)
	_plate.draw_rect(bar, TRACK)
	var filled := roundi(bar.size.x * _shown)
	if filled > 0:
		_plate.draw_rect(Rect2i(bar.position, Vector2i(filled, bar.size.y)), GOLD if _pop_phase == Phase.TROPHY else GREEN)
