class_name HoldToSkip
extends CanvasLayer
# Hold Space to skip a cutscene (the user, 2026-12-04: "for cutscenes dont make a single button
# click skip it, make it so that you have to hold a specific key to skip it and that shows up on
# the bottom right like in a lot of games").
# A small "hold [SPACE] to skip" in the bottom-right corner (the tutorial signs' own SPACE cap,
# PIXY at 10 px) on a dark plate, with a bar under it that fills while Space is held (HOLD_TIME)
# and drains fast when it's let go. Full, it emits `skipped` (once per open()) and fades away.
# It fades in once the player presses any key or clicks (or by itself after SHOW_AFTER), so it
# doesn't sit on the first shot of every cutscene. Only a Space press made while it's open
# counts: a jump still held from the game can't skip anything. Real time: Engine.time_scale
# doesn't slow it. It pauses with the game (only the pause menu pauses, never in a cutscene).
# A cutscene uses it like this (preloaded, so no class cache is needed):
#   const HOLD_TO_SKIP := preload("res://scripts/ui/hold_to_skip.gd")
#   _skip_prompt = HOLD_TO_SKIP.new(); add_child(_skip_prompt)
#   _skip_prompt.skipped.connect(<what the skip does>)
#   _skip_prompt.open()    # ...and close() when the skippable part is over

signal skipped

const KEY := preload("res://assets/sprites/tutorial/key_SPACE.png")
const FONT := preload("res://assets/fonts/PIXY.ttf")
const FONT_SIZE := 10            # the PIXY font is crisp at 10, 20, 30, 40
const SCREEN := Vector2i(400, 225)
const HOLD_TIME := 0.9           # seconds of holding Space to skip
const DRAIN_TIME := 0.25         # seconds for a full bar to empty once Space is let go
const SHOW_AFTER := 1.0          # it shows by itself after this long (at once if a key is pressed)
const FADE_TIME := 0.2
const MAX_STEP := 0.1            # (a hitch can't jump the bar)
const MARGIN := 4                # px from the screen's right edge (and the bottom, by default)
const PAD := Vector2i(4, 3)      # the plate's padding round the words
const GAP := 3                   # between the words and the cap
const BAR_H := 2                 # the fill bar under the words
const TEXT := Color(0.85, 0.84, 0.92)   # the theme's off-white
const PLATE := Color(0, 0, 0, 0.55)
const TRACK := Color(1, 1, 1, 0.18)

# px from the bottom of the screen to the plate (the intro lifts it over its letterbox bar).
var bottom_margin := MARGIN

var _plate: Control
var _open := false
var _held := false               # Space went down while open and hasn't come up yet
var _progress := 0.0             # 0 -> 1 while Space is held
var _open_for := 0.0             # real seconds since open()
var _revealed := false
var _fired := false
var _last_usec := 0
var _hold_w := 0
var _skip_w := 0


func _ready() -> void:
	layer = 30                   # over the cutscenes' fades, the alarm cutaway (15) and the story HUD (20)
	_hold_w = ceili(FONT.get_string_size("hold", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	_skip_w = ceili(FONT.get_string_size("to skip", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	_plate = Control.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.size = Vector2(_hold_w + GAP + KEY.get_width() + GAP + _skip_w + PAD.x * 2,
			PAD.y + KEY.get_height() + 2 + BAR_H + PAD.y)
	_plate.position = Vector2(SCREEN.x - MARGIN - int(_plate.size.x), SCREEN.y - bottom_margin - int(_plate.size.y))
	_plate.modulate.a = 0.0
	_plate.draw.connect(_draw_plate)
	add_child(_plate)
	_last_usec = Time.get_ticks_usec()


# Starts listening (from nothing: an empty bar, hidden until a key or SHOW_AFTER).
func open() -> void:
	_open = true
	_held = false
	_progress = 0.0
	_open_for = 0.0
	_revealed = false
	_fired = false
	_last_usec = Time.get_ticks_usec()


# Stops listening and fades away (call it when the skippable part is over).
func close() -> void:
	_open = false
	_held = false


func is_open() -> bool:
	return _open


func get_progress() -> float:
	return _progress


func _input(event: InputEvent) -> void:
	if not _open:
		return
	var key := event as InputEventKey
	if key and (key.physical_keycode == KEY_SPACE or key.keycode == KEY_SPACE):
		if not key.echo:
			_held = key.pressed
			if key.pressed:
				_revealed = true
	elif event.is_pressed() and not event.is_echo() and (event is InputEventKey \
			or event is InputEventMouseButton or event is InputEventJoypadButton):
		_revealed = true         # any other key: show how to skip


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held = false            # (its key-up may never come)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last_usec) / 1000000.0, MAX_STEP)   # real time, whatever Engine.time_scale is
	_last_usec = now
	if _open:
		_open_for += dt
		if _open_for >= SHOW_AFTER:
			_revealed = true
		if _held:
			_progress = minf(_progress + dt / HOLD_TIME, 1.0)
		else:
			_progress = maxf(_progress - dt / DRAIN_TIME, 0.0)
		if _progress >= 1.0 and not _fired:
			_fired = true
			close()
			skipped.emit()
	var showing := _open and _revealed
	_plate.modulate.a = move_toward(_plate.modulate.a, 1.0 if showing else 0.0, dt / FADE_TIME)
	_plate.visible = _plate.modulate.a > 0.0
	if _plate.visible:
		_plate.queue_redraw()


# The plate: "hold [SPACE] to skip" over the bar. Every edge on a whole pixel.
func _draw_plate() -> void:
	var plate_size := Vector2i(_plate.size)
	_plate.draw_rect(Rect2(Vector2.ZERO, plate_size), PLATE)
	var row_h := KEY.get_height()
	var line_h := FONT.get_ascent(FONT_SIZE) + FONT.get_descent(FONT_SIZE)
	var baseline := PAD.y + roundi((row_h - line_h) / 2.0 + FONT.get_ascent(FONT_SIZE))
	var x := PAD.x
	_plate.draw_string(FONT, Vector2(x, baseline), "hold", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
	x += _hold_w + GAP
	var pressed := 1 if _held else 0   # the cap goes down a pixel while it's held
	_plate.draw_texture(KEY, Vector2(x, PAD.y + pressed))
	x += KEY.get_width() + GAP
	_plate.draw_string(FONT, Vector2(x, baseline), "to skip", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
	var bar := Rect2i(PAD.x, PAD.y + row_h + 2, plate_size.x - PAD.x * 2, BAR_H)
	_plate.draw_rect(bar, TRACK)
	var filled := roundi(bar.size.x * _progress)
	if filled > 0:
		_plate.draw_rect(Rect2i(bar.position, Vector2i(filled, BAR_H)), TEXT)
