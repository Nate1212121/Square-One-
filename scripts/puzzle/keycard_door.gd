@tool
class_name KeycardDoor
extends PistonDoor

const KEYCARD_SHEET := preload("res://assets/sprites/pieces/keycard_door.png")
const READER_ROW := 4
const READER_SIZE := Vector2(10, 11)
const READER_OFFSET := Vector2(-5, -5)
const READER_LOCKED := 0
const READER_OFF := 1
const READER_READING := 2
const READER_ACCEPTED := 3
const READER_UNLOCKED := 4
const READER_DENIED := 5
const READER_OPEN := 6

const SLOT_HEIGHT := 6.0
const SLOT_Y := 1.0
const REACH := 10.0
const CARD_HALF := Vector2(3, 2)
const FIST_HALF := 2.5
const BEEP_SOUND := preload("res://assets/sound effects/button.wav")
const DENIED_SOUND := preload("res://assets/sound effects/tick.wav")
const Keycards := preload("res://scripts/items/keycards.gd")

const IDLE_WINK_EVERY := 1.4
const IDLE_WINK_TIME := 0.1
const DENY_TIME := 0.32
const DENY_BLINK := 0.08
const FLASH_TIME := 0.12

const GRAB_TIME := 0.18
const REACH_TIME := 0.3
const INSERT_TIME := 0.22
const BEEP_HOLD := 0.12
const RETURN_TIME := 0.2
const LEAN := 0.18

var unlocked := false
var _busy := false
var _reader: Sprite2D
var _reading := false
var _card_kept := false
var _deny_left := 0.0
var _flash_left := 0.0
var _clock := 0.0


func _ready() -> void:
	if start_open and not Engine.is_editor_hint():
		unlocked = true
	super._ready()
	if Engine.is_editor_hint():
		return
	_add_reader()
	add_to_group("interactable")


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


func can_interact(by: Node2D) -> bool:
	var body := by as CharacterBody2D
	return _in_reach(by) and Keycards.has_card(by) and body != null and body.is_on_floor()


func prompt_position() -> Vector2:
	var reader := _reader.global_position if _reader else to_global(_reader_center())
	return reader + Vector2(0, READER_OFFSET.y - 2.0)


func _in_reach(by: Node2D) -> bool:
	return not unlocked and not _busy and _reader != null and by != null \
		and not DeathEffect.is_dying(by) and _player_in_reach(by)


func _wants_open() -> bool:
	return unlocked or super._wants_open()


func _update_lamp() -> void:
	_lamp.visible = false


func _sheet() -> Texture2D:
	return KEYCARD_SHEET


func _half_row(index: int) -> int:
	return (0 if vertical else 2) + index


func _reader_center() -> Vector2:
	var gap := get_gap_size()
	if vertical:
		return Vector2(gap.x / 2.0, gap.y - SLOT_HEIGHT - SLOT_Y)
	return gap / 2.0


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
	var reach := get_gap_size().x / 2.0 + 6.0 + REACH
	return absf(to_player.x) <= reach and absf(to_player.y - SLOT_Y) <= 10.0


func _deny() -> void:
	_busy = true
	_deny_left = DENY_TIME
	CutsceneTools.play_sound(self, DENIED_SOUND, 0.7)
	var tween := create_tween()
	tween.tween_interval(DENY_TIME)
	tween.tween_callback(func() -> void: _busy = false)


func _hand_over_card(player: CharacterBody2D) -> void:
	_busy = true
	player.velocity = Vector2.ZERO
	var old_mode := player.process_mode
	player.process_mode = Node.PROCESS_MODE_DISABLED

	var side := signf(player.global_position.x - _reader.global_position.x)
	if side == 0.0:
		side = -1.0
	var dir := -side
	var fist := _pick_fist(player, dir)
	var fist_home := Vector2.ZERO
	var fist_index := 0
	if fist:
		fist_home = fist.position
		fist_index = fist.get_index()
		player.move_child(fist, -1)
	var body := player.get_node("MainBody") as Polygon2D
	var card := Keycards.take(player)

	var mouth := player.to_local(_reader.to_global(Vector2(side * READER_SIZE.x / 2.0, SLOT_Y)))
	var hold := Vector2(dir * (FIST_HALF + CARD_HALF.x), 0)
	var grab_spot := Vector2(dir * 9.0, mouth.y)
	var at_slot := mouth - Vector2(dir * CARD_HALF.x, 0) - hold

	var tween := create_tween()
	tween.tween_property(card, "position", grab_spot + hold, GRAB_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if fist:
		tween.parallel().tween_property(fist, "position", grab_spot, GRAB_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "position", at_slot + hold, REACH_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if fist:
		tween.parallel().tween_property(fist, "position", at_slot, REACH_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(body, "skew", dir * LEAN, REACH_TIME)
	tween.tween_callback(func() -> void: _reading = true)
	tween.tween_method(_slide_in.bind(card, mouth, dir), 0.0, 1.0, INSERT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if fist:
		tween.parallel().tween_property(fist, "position", at_slot + Vector2(dir * CARD_HALF.x * 2.0, 0), INSERT_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_accept_card.bind(card))
	tween.tween_interval(BEEP_HOLD)
	tween.tween_callback(func() -> void: unlocked = true)
	if fist:
		tween.tween_property(fist, "position", fist_home, RETURN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_interval(RETURN_TIME)
	tween.parallel().tween_property(body, "skew", 0.0, RETURN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		if fist:
			player.move_child(fist, fist_index)
		player.process_mode = old_mode
		_busy = false)


func _pick_fist(player: Node, dir: float) -> Polygon2D:
	var near := player.get_node_or_null("RightFist" if dir > 0.0 else "LeftFist") as Polygon2D
	var far := player.get_node_or_null("LeftFist" if dir > 0.0 else "RightFist") as Polygon2D
	for fist in [near, far]:
		if fist and not fist.polygon.is_empty():
			return fist
	return null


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


func _draw_lamp() -> void:
	var top_left := _reader_center() + READER_OFFSET
	draw_texture_rect_region(KEYCARD_SHEET, Rect2(top_left, READER_SIZE),
		_reader_region(READER_OPEN if start_open else READER_LOCKED))
