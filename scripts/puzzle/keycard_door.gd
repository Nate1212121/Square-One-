@tool
class_name KeycardDoor
extends PistonDoor
# A piston door with a keycard reader on it (meant for wall doors): a heavier security door
# with blue rails and a deadbolt across the seam. It opens and slams like any piston door.
# Stand next to it holding the blue keycard and press E: Dad's fist takes the card
# off his body, carries it over to the slot and pushes it in, the light turns green
# and the door opens for good (the reader keeps the card). Without a card the
# light just blinks. Buttons / levers can still be wired to it like any piston door.
#
# Art: assets/sprites/pieces/keycard_door.png (source: art/pieces/keycard_door.aseprite), 16x16 cells.
# Rows: wall door top half, bottom half, floor hatch left half, right half (same five frames as a
# piston door), then the reader's frames (10x11, at the top-left of each cell).

const KEYCARD_SHEET := preload("res://assets/sprites/pieces/keycard_door.png")
const READER_ROW := 4
const READER_SIZE := Vector2(10, 11)
const READER_OFFSET := Vector2(-5, -5)   # the reader's top-left, from the slot's reference point
# The reader's frames
const READER_LOCKED := 0      # red light
const READER_OFF := 1         # light off (the idle wink, and the deny blink)
const READER_READING := 2     # amber light, scanner lit, card in the slot
const READER_ACCEPTED := 3    # the whole face flashes
const READER_UNLOCKED := 4    # green light, keeps the card
const READER_DENIED := 5      # bright red
const READER_OPEN := 6        # green light, no card (a door that starts unlocked)

const SLOT_HEIGHT := 6.0          # middle of the slot, this far above the bottom of the door (a player's middle)
const SLOT_Y := 1.0               # the slot's middle, from the reader's reference point
const REACH := 10.0               # the player can stand this far from the door and still press E
const CARD_HALF := Vector2(3, 2)  # half the card's size
const FIST_HALF := 2.5            # half a fist's size
const BEEP_SOUND := preload("res://assets/sound effects/button.wav")
const DENIED_SOUND := preload("res://assets/sound effects/tick.wav")
const Keycards := preload("res://scripts/items/keycards.gd")

const IDLE_WINK_EVERY := 1.4  # the locked light winks off this often (seconds)...
const IDLE_WINK_TIME := 0.1   # ...for this long
const DENY_TIME := 0.32       # no card: the light blinks bright red and off
const DENY_BLINK := 0.08
const FLASH_TIME := 0.12      # card accepted: the face flashes white

# Hand-over animation (about 1.1 seconds in all)
const GRAB_TIME := 0.18      # card hops from his body into his fist
const REACH_TIME := 0.3      # fist carries it to the slot
const INSERT_TIME := 0.22    # card slides into the slot
const BEEP_HOLD := 0.12      # green light, then the door opens
const RETURN_TIME := 0.2     # fist goes back to his side
const LEAN := 0.18           # body leans toward the door while reaching (skew)

var unlocked := false
var _busy := false
var _reader: Sprite2D
var _reading := false        # a card is going into the slot
var _card_kept := false      # the reader has a card in it
var _deny_left := 0.0
var _flash_left := 0.0
var _clock := 0.0


func _ready() -> void:
	if start_open and not Engine.is_editor_hint():
		unlocked = true   # already unlocked: open from the start, no card needed
	super._ready()
	if Engine.is_editor_hint():
		return
	_add_reader()
	add_to_group("interactable")   # InteractPrompt shows an E over it (scripts/ui/interact_prompt.gd)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if Engine.is_editor_hint() or _reader == null:
		return
	_update_reader(delta)
	if unlocked or _busy:
		return
	if not Input.is_action_just_pressed("interact"):
		return
	if not _find_player():
		return
	if can_interact(_player):
		_hand_over_card(_player as CharacterBody2D)
	elif _in_reach(_player) and not Keycards.has_card(_player):
		_deny()


## Would E open it right now? `by` (Dad) is alive, on the floor, next to the locked reader and
## holding the keycard. (Without a card E only blinks the light: that gets no prompt.)
## InteractPrompt asks this too.
func can_interact(by: Node2D) -> bool:
	var body := by as CharacterBody2D
	return _in_reach(by) and Keycards.has_card(by) and body != null and body.is_on_floor()


## Where InteractPrompt's E goes (the key cap's bottom middle): just above the reader.
func prompt_position() -> Vector2:
	var reader := _reader.global_position if _reader else to_global(_reader_center())
	return reader + Vector2(0, READER_OFFSET.y - 2.0)


# E does something here (opens it, or blinks "no card"): the reader's locked and not busy,
# and `by` is alive and in reach of it.
func _in_reach(by: Node2D) -> bool:
	return not unlocked and not _busy and _reader != null and by != null \
		and not DeathEffect.is_dying(by) and _player_in_reach(by)


func _wants_open() -> bool:
	return unlocked or super._wants_open()


# The reader has its own light, so the piston door's lamp stays hidden.
func _update_lamp() -> void:
	_lamp.visible = false


func _sheet() -> Texture2D:
	return KEYCARD_SHEET


func _half_row(index: int) -> int:
	return (0 if vertical else 2) + index


# --- The reader ---

# The reader's reference point (the slot's mouth is level with it), in the door's own coordinates.
func _reader_center() -> Vector2:
	var gap := get_gap_size()
	if vertical:
		return Vector2(gap.x / 2.0, gap.y - SLOT_HEIGHT - SLOT_Y)
	return gap / 2.0


# The reader sits on the half it's on top of, so it shudders and slides away with it.
func _add_reader() -> void:
	var center := _reader_center()
	var gap := get_gap_size()
	var half := _halves[0]
	if (vertical and center.y > gap.y / 2.0) or (not vertical and center.x > gap.x / 2.0):
		half = _halves[1]
	_reader = Sprite2D.new()
	_reader.name = "Reader"
	_reader.texture = KEYCARD_SHEET
	_reader.region_enabled = true
	_reader.centered = false
	_reader.offset = READER_OFFSET
	_reader.position = center - half.closed_position
	half.attach(_reader)
	_update_reader(0.0)


func _update_reader(delta: float) -> void:
	_clock += delta
	_deny_left = maxf(_deny_left - delta, 0.0)
	_flash_left = maxf(_flash_left - delta, 0.0)
	_reader.region_rect = _reader_region(_reader_frame())


func _reader_frame() -> int:
	if _flash_left > 0.0:
		return READER_ACCEPTED
	if unlocked:
		return READER_UNLOCKED if _card_kept else READER_OPEN
	if _reading:
		return READER_READING
	if _deny_left > 0.0:
		var blink := int((DENY_TIME - _deny_left) / DENY_BLINK)
		return READER_DENIED if blink % 2 == 0 else READER_OFF
	if fmod(_clock, IDLE_WINK_EVERY) > IDLE_WINK_EVERY - IDLE_WINK_TIME:
		return READER_OFF
	return READER_LOCKED


func _reader_region(frame: int) -> Rect2:
	return Rect2(Vector2(frame * DoorHalf.CELL, READER_ROW * DoorHalf.CELL), READER_SIZE)


func _player_in_reach(by: Node2D) -> bool:
	var to_player := by.global_position - _reader.global_position
	var reach := get_gap_size().x / 2.0 + 6.0 + REACH   # door's half thickness + player's half width
	return absf(to_player.x) <= reach and absf(to_player.y - SLOT_Y) <= 10.0


# No card: the light blinks bright red and off.
func _deny() -> void:
	_busy = true
	_deny_left = DENY_TIME
	CutsceneTools.play_sound(self, DENIED_SOUND, 0.7)
	var tween := create_tween()
	tween.tween_interval(DENY_TIME)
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
	# 3. Pushes it in: the card's front edge stays at the slot while the rest disappears into it.
	#    The reader lights up amber and scans it.
	tween.tween_callback(func() -> void: _reading = true)
	tween.tween_method(_slide_in.bind(card, mouth, dir), 0.0, 1.0, INSERT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if fist:
		tween.parallel().tween_property(fist, "position", at_slot + Vector2(dir * CARD_HALF.x * 2.0, 0), INSERT_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 4. Beep, flash, green light
	tween.tween_callback(_accept_card.bind(card))
	tween.tween_interval(BEEP_HOLD)
	# 5. Door unlocks (the deadbolt pulls back, then it opens) while the fist goes home and Dad straightens up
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
	_reading = false
	_card_kept = true
	_flash_left = FLASH_TIME
	CutsceneTools.play_sound(self, BEEP_SOUND, 1.3)


# In the editor: the reader on the closed door, instead of the piston door's lamp.
func _draw_lamp() -> void:
	var top_left := _reader_center() + READER_OFFSET
	draw_texture_rect_region(KEYCARD_SHEET, Rect2(top_left, READER_SIZE),
		_reader_region(READER_OPEN if start_open else READER_LOCKED))
