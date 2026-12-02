@tool
class_name KeycardDoor
extends PistonDoor
# Placeholder piston door with a keycard reader on it (meant for wall doors).
# Stand next to it holding the blue keycard and press E: Dad's fist takes the card
# off his body, carries it over to the slot and pushes it in, the light turns green
# and the door opens for good (the reader keeps the card). Without a card the
# light just blinks. Buttons / levers can still be wired to it like any piston door.

const READER_SIZE := Vector2(10, 11)
const SLOT_HEIGHT := 6.0          # middle of the slot, this far above the bottom of the door (a player's middle)
const SLOT_Y := 1.0               # the slot's middle, from the reader's center
const REACH := 10.0               # the player can stand this far from the door and still press E
const CARD_HALF := Vector2(3, 2)  # half the card's size
const FIST_HALF := 2.5            # half a fist's size
const FRAME_COLOR := Color(0.12, 0.13, 0.17)
const FACE_COLOR := Color(0.32, 0.34, 0.42)
const SLOT_COLOR := Color(0.03, 0.03, 0.05)
const LOCKED_COLOR := Color(0.95, 0.2, 0.2)
const OPEN_COLOR := Color(0.3, 0.95, 0.4)
const BEEP_SOUND := preload("res://assets/sound effects/button.wav")
const DENIED_SOUND := preload("res://assets/sound effects/tick.wav")
const Keycards := preload("res://scripts/items/keycards.gd")

# Hand-over animation (about 1.1 seconds in all)
const GRAB_TIME := 0.18      # card hops from his body into his fist
const REACH_TIME := 0.3      # fist carries it to the slot
const INSERT_TIME := 0.22    # card slides into the slot
const BEEP_HOLD := 0.12      # green light, then the door opens
const RETURN_TIME := 0.2     # fist goes back to his side
const LEAN := 0.18           # body leans toward the door while reaching (skew)

var unlocked := false
var _busy := false
var _reader: Node2D
var _led: Polygon2D
var _face: Polygon2D


func _ready() -> void:
	if start_open and not Engine.is_editor_hint():
		unlocked = true   # already unlocked: open from the start, no card needed
	super._ready()
	if Engine.is_editor_hint():
		return
	_add_reader()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if Engine.is_editor_hint() or unlocked or _busy or _reader == null:
		return
	if not Input.is_action_just_pressed("interact"):
		return
	if not _find_player() or DeathEffect.is_dying(_player) or not _player_in_reach():
		return
	var body := _player as CharacterBody2D
	if not Keycards.has_card(_player):
		_deny()
	elif body != null and body.is_on_floor():
		_hand_over_card(body)


func _wants_open() -> bool:
	return unlocked or super._wants_open()


# The reader has its own light, so the piston door's lamp stays hidden.
func _update_lamp() -> void:
	_lamp.visible = false


# --- The reader ---

# Middle of the reader, in the door's own coordinates.
func _reader_center() -> Vector2:
	var gap := get_gap_size()
	if vertical:
		return Vector2(gap.x / 2.0, gap.y - SLOT_HEIGHT - SLOT_Y)
	return gap / 2.0


# The reader sits on the half it's on top of, so it slides away with it when the door opens.
func _add_reader() -> void:
	var center := _reader_center()
	var gap := get_gap_size()
	var half := _halves[0]
	if (vertical and center.y > gap.y / 2.0) or (not vertical and center.x > gap.x / 2.0):
		half = _halves[1]
	_reader = Node2D.new()
	_reader.name = "Reader"
	_reader.position = center - half.closed_position
	half.add_child(_reader)
	var size := READER_SIZE
	var top_left := -size / 2.0
	_reader.add_child(_poly(Rect2(top_left, size), FRAME_COLOR))
	_face = _poly(Rect2(top_left + Vector2.ONE, size - Vector2(2, 2)), FACE_COLOR)
	_reader.add_child(_face)
	# The slot runs right across, open at both sides, as tall as the card
	_reader.add_child(_poly(Rect2(top_left.x, SLOT_Y - CARD_HALF.y, size.x, CARD_HALF.y * 2.0), SLOT_COLOR))
	_led = _poly(Rect2(-1, top_left.y + 2, 2, 2), OPEN_COLOR if unlocked else LOCKED_COLOR)
	_reader.add_child(_led)


func _player_in_reach() -> bool:
	var to_player := _player.global_position - _reader.global_position
	var reach := get_gap_size().x / 2.0 + 6.0 + REACH   # door's half thickness + player's half width
	return absf(to_player.x) <= reach and absf(to_player.y - SLOT_Y) <= 10.0


# No card: the light blinks off and on.
func _deny() -> void:
	_busy = true
	CutsceneTools.play_sound(self, DENIED_SOUND, 0.7)
	var tween := create_tween()
	for i in 2:
		tween.tween_property(_led, "modulate:a", 0.15, 0.0)
		tween.tween_interval(0.08)
		tween.tween_property(_led, "modulate:a", 1.0, 0.0)
		tween.tween_interval(0.08)
	tween.tween_callback(func() -> void: _busy = false)


# --- The hand-over animation ---

func _hand_over_card(player: CharacterBody2D) -> void:
	_busy = true
	# Freeze Dad (movement, look, aiming and throwing) while his fist does the work
	player.velocity = Vector2.ZERO
	var old_mode := player.process_mode
	player.process_mode = Node.PROCESS_MODE_DISABLED

	var side := signf(player.global_position.x - _reader.global_position.x)   # which side of the door he's on
	if side == 0.0:
		side = -1.0
	var dir := -side   # toward the door
	var fist := _pick_fist(player, dir)
	var fist_home := Vector2.ZERO
	var fist_index := 0
	if fist:
		fist_home = fist.position
		fist_index = fist.get_index()
		player.move_child(fist, -1)   # in front of his body, so it shows even right up against the door
	var body := player.get_node("MainBody") as Polygon2D
	var card := Keycards.take(player)

	# Where things go, in Dad's coordinates (he isn't moving)
	var mouth := player.to_local(_reader.to_global(Vector2(side * READER_SIZE.x / 2.0, SLOT_Y)))
	var hold := Vector2(dir * (FIST_HALF + CARD_HALF.x), 0)   # card just in front of the fist
	var grab_spot := Vector2(dir * 9.0, mouth.y)               # beside his body, level with the slot
	var at_slot := mouth - Vector2(dir * CARD_HALF.x, 0) - hold  # fist here = card's front edge at the slot

	var tween := create_tween()
	# 1. Card hops off his body into his fist
	tween.tween_property(card, "position", grab_spot + hold, GRAB_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if fist:
		tween.parallel().tween_property(fist, "position", grab_spot, GRAB_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 2. Fist carries it to the slot (Dad leans in)
	tween.tween_property(card, "position", at_slot + hold, REACH_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if fist:
		tween.parallel().tween_property(fist, "position", at_slot, REACH_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(body, "skew", dir * LEAN, REACH_TIME)
	# 3. Pushes it in: the card's front edge stays at the slot while the rest disappears into it
	tween.tween_method(_slide_in.bind(card, mouth, dir), 0.0, 1.0, INSERT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if fist:
		tween.parallel().tween_property(fist, "position", at_slot + Vector2(dir * CARD_HALF.x * 2.0, 0), INSERT_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 4. Beep, green light
	tween.tween_callback(_accept_card.bind(card))
	tween.tween_interval(BEEP_HOLD)
	# 5. Door opens while the fist goes home and Dad straightens up
	tween.tween_callback(func() -> void: unlocked = true)
	if fist:
		tween.tween_property(fist, "position", fist_home, RETURN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_interval(RETURN_TIME)
	tween.parallel().tween_property(body, "skew", 0.0, RETURN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		if fist:
			player.move_child(fist, fist_index)   # back behind his body
		player.process_mode = old_mode
		_busy = false)


# The free fist on the door's side (a thrown kid leaves an empty fist), else the other one.
func _pick_fist(player: Node, dir: float) -> Polygon2D:
	var near := player.get_node_or_null("RightFist" if dir > 0.0 else "LeftFist") as Polygon2D
	var far := player.get_node_or_null("LeftFist" if dir > 0.0 else "RightFist") as Polygon2D
	for fist in [near, far]:
		if fist and not fist.polygon.is_empty():
			return fist
	return null


# t: 0 = whole card outside the slot, 1 = all the way in.
func _slide_in(t: float, card: Node2D, mouth: Vector2, dir: float) -> void:
	var left := 1.0 - t
	card.scale.x = maxf(left, 0.001)
	card.position = mouth - Vector2(dir * CARD_HALF.x * left, 0)


func _accept_card(card: Node2D) -> void:
	card.queue_free()
	_led.color = OPEN_COLOR
	CutsceneTools.play_sound(self, BEEP_SOUND, 1.3)
	_face.color = Color.WHITE
	create_tween().tween_property(_face, "color", FACE_COLOR, 0.15)


func _poly(area: Rect2, poly_color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	poly.color = poly_color
	poly.polygon = _rect(area.position, area.size)
	return poly


# In the editor: the reader on top of the closed door.
func _draw() -> void:
	super._draw()
	if not Engine.is_editor_hint():
		return
	var center := _reader_center()
	var top_left := center - READER_SIZE / 2.0
	draw_rect(Rect2(top_left, READER_SIZE), FRAME_COLOR)
	draw_rect(Rect2(top_left + Vector2.ONE, READER_SIZE - Vector2(2, 2)), FACE_COLOR)
	draw_rect(Rect2(top_left.x, center.y + SLOT_Y - CARD_HALF.y, READER_SIZE.x, CARD_HALF.y * 2.0), SLOT_COLOR)
	draw_rect(Rect2(center.x - 1, top_left.y + 2, 2, 2), OPEN_COLOR if start_open else LOCKED_COLOR)
