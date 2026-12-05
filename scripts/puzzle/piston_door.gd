@tool
class_name PistonDoor
extends Node2D
# Two steel halves that slide apart to open a gap in a floor, ceiling or wall (a hatch, or a
# shutter in a wall: see door_half.gd). Always 4 tiles long and 2 tiles thick (32x16).
# Opened by buttons/levers, or (entrance hatch) by the player coming up from below.
#
# The art is a sprite sheet: assets/sprites/pieces/piston_door.png (source: art/pieces/piston_door.aseprite).
# 16x16 cells. Rows: hatch left half, hatch right half, shutter top half, shutter bottom half, puffs.
# Each half has 5 frames: 0 locked, 1-2 bolts pulling back (1 = warning flash), 3 unlocked, 4 slam.
#
# Opening: the lamp lights up, the bolts pull back while the halves strain against each other
# (a shudder), steam hisses out of the seam, then the pistons shove the halves into the walls.
# Closing: the halves slam together, dust puffs out, they bounce a pixel and the bolts shoot back in.

# The node's position is the TOP-LEFT corner of the gap.
# Opening, the halves slide away from the middle and are cut off at the gap's edges
# (picture and hitbox), so nothing sticks out past the door. They stop LIP pixels short, so a
# strip of each half stays in the gap: only its picture (no hitbox, see door_half.gd).
@export var vertical := false:          # false = hatch in a floor/ceiling, true = door in a wall
	set(value):
		vertical = value
		queue_redraw()
@export var trigger_paths: Array[NodePath] = []         # buttons / levers that open it
@export var close_trigger_paths: Array[NodePath] = []   # buttons / levers that keep it SHUT while on
## Also opened by every button / lever with this Channel, in any room (for puzzles
## that span rooms). Wires are only drawn to the ones in this door's own room.
@export var channel := "":
	set(value):
		channel = value
		queue_redraw()
## Also kept SHUT while any button / lever with this channel is on, in any room.
@export var close_channel := "":
	set(value):
		close_channel = value
		queue_redraw()
## Open by default: it stays open and only close triggers / close channel can shut it
## (open triggers aren't needed). A keycard door starts already unlocked.
@export var start_open := false:
	set(value):
		start_open = value
		queue_redraw()
@export var require_all_triggers := true   # off: any one trigger is enough to open it
@export var entrance := false              # opens for the player coming up from below instead
@export var color := Color(0.94, 0.77, 0.25)   # lamp color (match the button)
@export var show_wires := true             # off: no wires drawn to its triggers (the lobby's trophy hatch)

const TILE := 8.0
const SIZE_TILES := 4           # how long the gap is in 8px tiles (wide, or tall if vertical)
const THICKNESS := 16.0         # how thick the door is (across the floor/wall)
const LIP := 4.0                # pixels of each half left in the gap when open
const SHEET := preload("res://assets/sprites/pieces/piston_door.png")
const PUFF_ROW := 4             # row of the sheet with the puff frames
const PUFF_FRAMES := 5
const FRAME_UNLOCKED := 3       # a half's frames: 0 locked .. 3 unlocked (the bolts pulling back)
const FRAME_SLAM := 4           # the seam flashing as the halves bang together
# The animation (seconds)
const UNLOCK_TIME := 0.1        # the bolts pull back and the door shudders
const OPEN_TIME := 0.16         # the pistons shove the halves into the walls
const SLAM_TIME := 0.12         # the halves slam shut (faster and faster)
const BOUNCE_TIME := 0.05       # the seam flashes and the halves bounce back a pixel (picture only)
const LOCK_TIME := 0.09         # the bolts shoot back in
const PUFF_TIME := 0.3          # a puff of steam (opening) or dust (slamming) at each end of the seam
const PUFF_DRIFT := 6.0         # how far a puff drifts out (pixels)
const STEAM_COLOR := Color(1, 1, 1, 0.85)
const DUST_COLOR := Color(0.72, 0.69, 0.62, 0.9)
const ENTRANCE_REACH := 96.0    # entrance: opens when the player is this close below it (pixels)
const ENTRANCE_OPEN_COLOR := Color(0.3, 0.95, 0.4)
const ENTRANCE_SHUT_COLOR := Color(0.95, 0.2, 0.2)
const LAMP := preload("res://assets/sprites/pieces/door_lamp.png")   # its middle is tinted to the lamp's colour
const DOORWAY_MARGIN := 1.0     # the doorway check is this much smaller all round, so standing on or beside a shut door doesn't count
const DOORWAY_BODIES := 2 | 8   # who a door never shuts on: the Player and Enemy (guard) physics layers
const SEAL_MARGIN := 8.0        # ExitDoor: Dad's middle this far past it (out of its room) shuts it behind him

var is_open := false
## A cutscene can hold the door as it is for a while (DoorReveal: so it shuts or opens while
## the camera is on it). It ignores its buttons and levers until let go.
var held := false
var _passed := false   # entrance: the player has come up through it, so it stays shut
var _sealed := false   # ExitDoor: Dad has gone through it into the next room, so it stays shut behind him
var _triggers: Array[Node] = []
var _close_triggers: Array[Node] = []
var _halves: Array[DoorHalf] = []
var _lamp: Sprite2D
var _tween: Tween
var _shut := true     # the halves meet at the seam (closed, or only just starting to open)
var _bolt := 0.0      # the seam bolts: 0 = in (locked), 1 = pulled all the way back
var _player: Node2D
var _wired_open: Array[Node] = []    # in game: the wires' triggers, found once
var _wired_close: Array[Node] = []
var _wired_found := false


func _ready() -> void:
	# The wires are added in the editor too (they're not saved into the scene). Every door
	# gets them, even one that shows none: they tell other doors' wires to go round it.
	if get_node_or_null("Wires") == null:
		var wires := DoorWire.new()
		wires.name = "Wires"
		add_child(wires)
	if Engine.is_editor_hint():
		return
	z_index = -1   # behind the room's tiles, so open halves hide inside the walls
	_triggers = _find_nodes(trigger_paths)
	_close_triggers = _find_nodes(close_trigger_paths)
	_add_halves()
	_add_lamp()
	if entrance:
		_set_open(false, true)
	else:
		_set_open(_wants_open(), true)
		# Buttons in rooms after ours aren't ready yet: look for channels once they are.
		_add_channel_triggers.call_deferred()


# Waking up after the Tower put our room to sleep: a button or lever in another
# room may have changed meanwhile. Nobody could see us, so jump straight there.
func _notification(what: int) -> void:
	if what != NOTIFICATION_ENABLED or Engine.is_editor_hint() or entrance or _lamp == null or held:
		return
	if _wants_open_now() != is_open:
		_set_open(not is_open, true)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or held:
		return
	var want_open: bool
	if entrance:
		want_open = _entrance_wants_open()
	else:
		want_open = _wants_open_now()
	# Never shut on Dad or a guard: stay open (or slide back open) until the doorway is clear.
	var closing_or_open := is_open or (_tween != null and _tween.is_running())
	if not want_open and closing_or_open and _someone_in_doorway():
		want_open = true
	if want_open != is_open:
		_set_open(want_open, false)


# Is the player or a guard inside the gap the halves close over? (Thrown kids don't hold a
# door: one caught in a shutting door is sent home, see hand.gd.)
func _someone_in_doorway() -> bool:
	var gap := get_gap_size()
	var rect := RectangleShape2D.new()
	rect.size = gap - Vector2.ONE * DOORWAY_MARGIN * 2.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = rect
	query.transform = global_transform * Transform2D(0.0, gap / 2.0)   # the gap's middle, turned like the door
	query.collision_mask = DOORWAY_BODIES
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func get_gap_size() -> Vector2:
	if vertical:
		return Vector2(THICKNESS, SIZE_TILES * TILE)
	return Vector2(SIZE_TILES * TILE, THICKNESS)


# Every button / lever in the game whose channel matches (they join the
# "puzzle_triggers" group when they're ready).
func _add_channel_triggers() -> void:
	for trigger in get_tree().get_nodes_in_group("puzzle_triggers"):
		var ch = trigger.get("channel")
		if channel != "" and ch == channel and not _triggers.has(trigger):
			_triggers.append(trigger)
		if close_channel != "" and ch == close_channel and not _close_triggers.has(trigger):
			_close_triggers.append(trigger)
	_wired_open = get_wired_triggers(false)
	_wired_close = get_wired_triggers(true)
	_wired_found = true
	_set_open(_wants_open_now(), true)


## The buttons / levers the wires run to: the trigger paths, plus channel triggers
## in this door's own room (wires don't run between rooms). Works in the editor too.
func get_wired_triggers(closing: bool) -> Array[Node]:
	if _wired_found:
		return _wired_close if closing else _wired_open
	var nodes := _find_nodes(close_trigger_paths if closing else trigger_paths)
	var ch := close_channel if closing else channel
	var room := _my_room()
	if ch == "" or room == null:
		return nodes
	for node in room.find_children("*", "", true, false):
		if node is PistonDoor or nodes.has(node):
			continue
		if node.get("channel") == ch:
			nodes.append(node)
	return nodes


func _my_room() -> Node:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	return node


func _find_nodes(paths: Array[NodePath]) -> Array[Node]:
	var nodes: Array[Node] = []
	for path in paths:
		var node := get_node_or_null(path)
		if node:
			nodes.append(node)
	return nodes


# --- Buttons and levers ---

## Its buttons and levers want it the other way (it will open or shut once it's not held).
func would_move() -> bool:
	return not entrance and _wants_open_now() != is_open


# What its buttons and levers want, unless it's a room's ExitDoor that Dad has already
# gone through: that one stays shut behind him.
func _wants_open_now() -> bool:
	return _wants_open() and not _sealed_behind()


func _wants_open() -> bool:
	if _any_on(_close_triggers):
		return false   # a closing trigger is on: shut, whatever else is on
	if start_open:
		return true
	if _triggers.is_empty():
		return not _close_triggers.is_empty()   # only closing triggers: open by default
	if require_all_triggers:
		return _all_on(_triggers)
	return _any_on(_triggers)


func _all_on(triggers: Array[Node]) -> bool:
	for trigger in triggers:
		if not is_instance_valid(trigger) or not _is_on(trigger):
			return false
	return true


func _any_on(triggers: Array[Node]) -> bool:
	for trigger in triggers:
		if is_instance_valid(trigger) and _is_on(trigger):
			return true
	return false


# Levers and puzzle buttons both have is_on(). Anything else counts as off.
func _is_on(trigger) -> bool:
	return trigger.has_method("is_on") and trigger.is_on()


# --- Entrance hatch ---

# Open while the player is in the gap or right below it. Once they're completely
# above it, it slides shut behind them and stays shut (they can stand on it), until
# they're back down under it.
func _entrance_wants_open() -> bool:
	if not _find_player():
		return false
	var gap := get_gap_size()
	var local := _player.global_position - global_position
	var in_column := local.x > -8.0 and local.x < gap.x + 8.0
	if _passed:
		# Back down under it (a pound dropped him back through it as it shut, or the floor
		# select took him down to a floor he'd climbed): it opens for him again as he comes
		# up, or the room above would stay sealed for good (2026-12-04, soft locks)
		if not (in_column and local.y > gap.y + 8.0):
			return false
		_passed = false
	if in_column and local.y < -8.0 and is_open:
		_passed = true   # feet are clear of the gap: shut for good
		return false
	# Standing on top never opens it; once open, it stays open until their feet are clear
	var top := 2.0
	if is_open:
		top = -8.0
	return in_column and local.y > top and local.y < gap.y + ENTRANCE_REACH


func _find_player() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as Node2D
	return _player != null


# --- Exit door: shut behind Dad ---

# A room's way out into the next room (a door named "ExitDoor" in a side wall) slams shut
# behind Dad once he's gone through it (his middle out of its room, past it on the far side)
# and stays shut, whatever its buttons and levers say. It's let go again as soon as he's back
# inside its room (the floor select, a fall, a restart), so it never seals him out of a room
# he's in. Hatches and every other door are left alone. (2026-12-04, the user: "when you
# enter a new door make the door close behind you")
func _sealed_behind() -> bool:
	if not vertical or name != "ExitDoor":
		return false
	var room := _my_room() as Room
	if room == null or not _find_player():
		return false
	var area := room.get_world_rect()
	var at := _player.global_position
	if area.has_point(at):
		_sealed = false   # back in its room
	elif not _sealed:
		var middle := global_transform * (get_gap_size() / 2.0)
		var reach := get_gap_size().x / 2.0 + SEAL_MARGIN
		if middle.x > area.get_center().x:
			_sealed = at.x > middle.x + reach   # a door in the room's right-hand wall
		else:
			_sealed = at.x < middle.x - reach   # in its left-hand wall
	return _sealed


# --- Opening and closing ---

func _set_open(open: bool, instant: bool) -> void:
	is_open = open
	if instant:
		_snap()
	else:
		_animate()
		if open:
			Sfx.play(self, "door_open")   # (the closing bang plays when the halves meet)
	_update_lamp()


# Straight to open or shut, no animation (loading in, or waking up out of sight).
func _snap() -> void:
	if _tween:
		_tween.kill()
	_shut = not is_open
	_bolt = 1.0 if is_open else 0.0
	for half in _halves:
		half.slide_to(half.get_target(is_open))
		half.set_nudge(0.0)
	_show_bolt()


# Also picks up wherever the last animation was cut off (a door told to close while still
# opening, or to open again because Dad walked into it while it was slamming).
func _animate() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if is_open:
		_animate_open()
	else:
		_animate_close()


func _animate_open() -> void:
	if _shut:
		# 1. The bolts pull back while the halves strain against each other
		_tween.tween_method(_unlocking, _bolt, 1.0, UNLOCK_TIME * (1.0 - _bolt))
		# 2. The seam unseals with a hiss of steam
		_tween.tween_callback(_unseal)
	# 3. The pistons shove the halves into the walls
	_slide(OPEN_TIME, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)


func _animate_close() -> void:
	if _shut:
		# It never got going: the bolts just go back in
		_tween.tween_method(_locking, _bolt, 0.0, LOCK_TIME * _bolt)
		return
	# 1. The halves slam together
	_slide(SLAM_TIME, Tween.TRANS_QUAD, Tween.EASE_IN)
	# 2. Bang: the seam flashes, dust puffs out and the halves bounce back a pixel
	_tween.tween_callback(_slam)
	_tween.tween_method(_bounce, 1.0, 0.0, BOUNCE_TIME)
	# 3. The bolts shoot back in
	_tween.tween_method(_locking, 1.0, 0.0, LOCK_TIME)


# Both halves to where they're going, at the same time.
func _slide(time: float, trans: Tween.TransitionType, easing: Tween.EaseType) -> void:
	for i in _halves.size():
		var half := _halves[i]
		var tween := _tween.parallel() if i > 0 else _tween
		tween.tween_method(half.slide_to, half.position, half.get_target(is_open), time) \
			.set_trans(trans).set_ease(easing)


# bolt: 0 = in .. 1 = pulled back. The seam cracks open a pixel and shuts again, three times.
func _unlocking(bolt: float) -> void:
	_bolt = bolt
	_show_bolt()
	var crack := 1.0 if int(bolt * 6.0) % 2 == 1 else 0.0
	for half in _halves:
		half.set_nudge(crack)


func _unseal() -> void:
	_shut = false
	_update_lamp()
	for half in _halves:
		half.set_nudge(0.0)
	_puff_seam(STEAM_COLOR)


func _slam() -> void:
	_shut = true
	_update_lamp()
	for half in _halves:
		half.set_frame(FRAME_SLAM)
	Sfx.play(self, "door_close")
	_puff_seam(DUST_COLOR)


func _bounce(pixels: float) -> void:
	for half in _halves:
		half.set_nudge(pixels)


func _locking(bolt: float) -> void:
	_bolt = bolt
	_show_bolt()
	for half in _halves:
		half.set_nudge(0.0)


func _show_bolt() -> void:
	for half in _halves:
		half.set_frame(roundi(_bolt * FRAME_UNLOCKED))


# A puff out of each end of the seam (both faces of the door). Off since 2026-12-04 (the user:
# "remove the dust particles made when opening and closing doors"); SHOW_PUFFS brings them back.
const SHOW_PUFFS := false

func _puff_seam(tint: Color) -> void:
	if not SHOW_PUFFS:
		return
	var gap := get_gap_size()
	if vertical:
		_puff(Vector2(0, gap.y / 2.0), Vector2.LEFT, tint)
		_puff(Vector2(gap.x, gap.y / 2.0), Vector2.RIGHT, tint)
	else:
		_puff(Vector2(gap.x / 2.0, 0), Vector2.UP, tint)
		_puff(Vector2(gap.x / 2.0, gap.y), Vector2.DOWN, tint)


func _puff(at: Vector2, out: Vector2, tint: Color) -> void:
	var puff := Sprite2D.new()
	puff.texture = SHEET
	puff.region_enabled = true
	puff.flip_h = randf() < 0.5
	puff.modulate = tint
	puff.z_index = 2   # in front of the room's tiles (the door itself is behind them)
	puff.position = at
	add_child(puff)
	_puff_frame(0.0, puff)
	var drift := out * PUFF_DRIFT + out.orthogonal() * randf_range(-2.0, 2.0)
	var tween := puff.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(_puff_frame.bind(puff), 0.0, 1.0, PUFF_TIME)
	tween.parallel().tween_property(puff, "position", at + drift, PUFF_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(puff.queue_free)


func _puff_frame(t: float, puff: Sprite2D) -> void:
	var frame := mini(int(t * PUFF_FRAMES), PUFF_FRAMES - 1)
	puff.region_rect = Rect2(frame * DoorHalf.CELL, PUFF_ROW * DoorHalf.CELL, DoorHalf.CELL, DoorHalf.CELL)


# Door lamp: it sits on the seam, so it only shows while the halves meet. The button color:
# dim while shut, lit up while the door unlocks.
# Entrance hatch lamp: always shown, green while open and red while shut.
func _update_lamp() -> void:
	if entrance:
		_lamp.visible = true
		if is_open:
			_lamp.modulate = ENTRANCE_OPEN_COLOR
		else:
			_lamp.modulate = ENTRANCE_SHUT_COLOR
	else:
		_lamp.visible = _shut
		if is_open:
			_lamp.modulate = color
		else:
			_lamp.modulate = color.darkened(0.6)


# --- Building the door ---

func _add_halves() -> void:
	var gap := get_gap_size()
	var half_size := gap
	if vertical:
		half_size.y /= 2.0
	else:
		half_size.x /= 2.0
	# Only the part of the halves inside the gap is drawn
	var clip := Polygon2D.new()
	clip.name = "Clip"
	clip.polygon = _rect(Vector2.ZERO, gap)
	clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(clip)
	for i in 2:
		var half := DoorHalf.new()
		half.setup(half_size, i, vertical, Rect2(Vector2.ZERO, gap), LIP, _sheet(), _half_row(i))
		clip.add_child(half)
		_halves.append(half)


# The sprite sheet the halves come from, and which row each half is (KeycardDoor has its own).
func _sheet() -> Texture2D:
	return SHEET


func _half_row(index: int) -> int:
	return (2 if vertical else 0) + index


# A lamp on the seam in the color of the button/lever that opens it
func _add_lamp() -> void:
	_lamp = Sprite2D.new()
	_lamp.texture = LAMP
	_lamp.centered = false
	_lamp.position = _lamp_position()
	_lamp.z_index = 1
	add_child(_lamp)


func _lamp_position() -> Vector2:
	return (get_gap_size() / 2.0 - Vector2(2, 2)).floor()


func _rect(pos: Vector2, size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])


# In the editor: draw the closed door so you can see where it sits.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var cell := Vector2(DoorHalf.CELL, DoorHalf.CELL)
	for i in 2:
		var at := Vector2(0, i * cell.y) if vertical else Vector2(i * cell.x, 0)
		draw_texture_rect_region(_sheet(), Rect2(at, cell), Rect2(Vector2(0, _half_row(i) * cell.y), cell))
	_draw_lamp()
	# Channel names, so linked doors in other rooms are easy to spot
	var label := ""
	if start_open and not entrance:
		label = "open"
	if channel != "":
		label += ("  " if label != "" else "") + "ch: " + channel
	if close_channel != "":
		label += ("  " if label != "" else "") + "close: " + close_channel
	if label != "":
		draw_string(ThemeDB.fallback_font, Vector2(0, -3), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)


# The lamp on the seam (KeycardDoor draws its reader here instead).
func _draw_lamp() -> void:
	draw_texture(LAMP, _lamp_position(), ENTRANCE_SHUT_COLOR if entrance else color)
