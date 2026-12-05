class_name Scandal
extends Node2D

const DAD := preload("res://assets/sprites/characters/dad.png")
const KID := preload("res://assets/sprites/characters/kid.png")
const TROPHY := preload("res://assets/sprites/story/mini_trophy.png")
const GLINT := preload("res://assets/sprites/story/glint.png")
const FONT := preload("res://assets/fonts/PIXY.ttf")
const HOLD_TO_SKIP := preload("res://scripts/ui/hold_to_skip.gd")

const LINE := "I gotta get that trophy... 'cause I am the BEST dad!"
const TV_LOOK := Vector2(400, 66)
const TV_ZOOM := Vector2(3, 3)
const THROWS := 3
const WALL_RED := Color(0.55, 0.27, 0.24)
const WALL_DARK := Color(0.36, 0.17, 0.17)
const FLOOR_COLOR := Color(0.2, 0.24, 0.31)
const STREET_Y := 470.0
const DOOR_X := 200.0
const LAND_X := 312.0
const TROPHY_FLOOR := 8
const TROPHY_Y := AlarmCutaway.FLOOR_TOP + TROPHY_FLOOR * AlarmCutaway.FLOOR_H + 12.0
const AWARD_AT := 1.6
const TROPHY_HELD := Vector2(0, -13)
const KIDS_HOLDING := 7.0
const KIDS_HOLDING_Y := -11.0
const KID_REST := Vector2(9, 2)

var _cut: RoomCutscene
var _skipped := false
var _skip_prompt: HOLD_TO_SKIP
var _tweens: Array[Tween] = []
var _trophy: Sprite2D


func play(cut: RoomCutscene = null) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_cut = cut
	_skipped = false
	_skip_prompt = HOLD_TO_SKIP.new()
	add_child(_skip_prompt)
	_skip_prompt.skipped.connect(_skip)
	_skip_prompt.open()
	if not _skipped:
		await _tape()
	if not _skipped:
		await _gasp()
	if not _skipped:
		await _carried_off()
	if not _skipped:
		await _outside()
	_finish()
	if is_instance_valid(_skip_prompt):
		_skip_prompt.queue_free()


func hand_over_trophy(cut: RoomCutscene) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var puppet := cut.puppet if cut else null
	if puppet == null:
		return
	await get_tree().create_timer(AWARD_AT, false).timeout
	if not is_instance_valid(puppet) or not cut.playing or _trophy:
		return
	_trophy = Sprite2D.new()
	_trophy.texture = TROPHY
	_trophy.position = TROPHY_HELD + Vector2(0, 8)
	_trophy.modulate.a = 0.0
	puppet.add_child(_trophy)
	var up := create_tween().set_parallel(true)
	up.tween_property(_trophy, "position", TROPHY_HELD, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	up.tween_property(_trophy, "modulate:a", 1.0, 0.12)
	for side in [-1, 1]:
		var kid := _kid(puppet, side)
		if kid:
			up.tween_property(kid, "position", Vector2(KIDS_HOLDING * side, KIDS_HOLDING_Y), 0.3)
	Sfx.play(self, "trophy_chime")
	var glint := Sprite2D.new()
	glint.texture = GLINT
	glint.position = Vector2(3, -4)
	_trophy.add_child(glint)
	var shine := create_tween()
	shine.tween_property(glint, "modulate:a", 0.0, 0.6).set_delay(0.3)
	shine.tween_callback(glint.queue_free)


func _take_trophy() -> void:
	if _trophy == null or not is_instance_valid(_trophy):
		return
	var away := _tween().set_parallel(true)
	away.tween_property(_trophy, "position:y", _trophy.position.y - 48.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	away.tween_property(_trophy, "modulate:a", 0.0, 0.6)
	var puppet := _trophy.get_parent() as Node2D
	for side in [-1, 1]:
		var kid := _kid(puppet, side)
		if kid:
			away.tween_property(kid, "position", Vector2(KID_REST.x * side, KID_REST.y), 0.2)


func _drop_trophy() -> void:
	if _trophy and is_instance_valid(_trophy):
		var puppet := _trophy.get_parent() as Node2D
		for side in [-1, 1]:
			var kid := _kid(puppet, side)
			if kid:
				kid.position = Vector2(KID_REST.x * side, KID_REST.y)
		_trophy.queue_free()
	_trophy = null


func _kid(puppet: Node2D, side: int) -> Node2D:
	if puppet == null:
		return null
	return puppet.get_node_or_null("LeftKid" if side < 0 else "RightKid") as Node2D


func _skip() -> void:
	_skipped = true
	for tween in _tweens:
		if tween and tween.is_valid():
			tween.kill()
	_tweens.clear()


func _tape() -> void:
	var tv := _room_node("AwardTV")
	var picture: Node2D = tv.get_node_or_null("Rig/Screen/Picture") if tv else null
	if picture == null:
		return
	var screen := picture.get_parent() as Control
	var size := screen.size if screen else Vector2(38, 28)
	for child in picture.get_children():
		child.queue_free()
	var floor_rect := _rect(picture, Rect2(0, size.y - 5, size.x, 5), FLOOR_COLOR)
	floor_rect.z_index = 0
	_rect(picture, Rect2(size.x - 6, 0, 6, size.y - 5), WALL_RED)
	for y in range(2, int(size.y) - 5, 4):
		_rect(picture, Rect2(size.x - 6, y, 6, 1), WALL_DARK)
	var dad := Sprite2D.new()
	dad.texture = DAD
	dad.hframes = 4
	dad.position = Vector2(8, size.y - 11)
	picture.add_child(dad)
	var kid := Sprite2D.new()
	kid.texture = KID
	picture.add_child(kid)
	var ow := Label.new()
	ow.text = "OW!"
	ow.add_theme_font_override("font", FONT)
	ow.add_theme_font_size_override("font_size", 10)
	ow.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	ow.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.1))
	ow.add_theme_constant_override("outline_size", 2)
	ow.position = Vector2(size.x - 24, 1)
	ow.hide()
	picture.add_child(ow)

	_tween_camera(TV_LOOK, TV_ZOOM, 0.9)
	var clear := _tween()
	clear.tween_property(tv, "snow", 0.0, 0.8)
	await _beat(1.0)
	var hand := Vector2(15, size.y - 9)
	var wall := Vector2(size.x - 9, size.y - 15)
	for i in THROWS:
		if _skipped:
			return
		kid.position = hand
		dad.frame = 0
		await _beat(0.25)
		var fly := _tween()
		fly.tween_property(kid, "position", wall, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		Sfx.play(self, "throw")
		await _beat(0.22)
		Sfx.play(self, "kid_bonk")
		ow.show()
		ow.scale = Vector2.ONE
		dad.frame = 1
		var back := _tween()
		back.tween_property(kid, "position", hand + Vector2(0, -6), 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		back.tween_property(kid, "position", hand, 0.12)
		await _beat(0.5)
		ow.hide()
	await _beat(0.2)


func _gasp() -> void:
	_tween_camera(Vector2(400, 112), Vector2.ONE, 0.5)
	await _beat(0.35)
	Sfx.play(self, "guard_alert")
	var rows := _rows()
	for row in rows:
		row.excitement = 2.0
	var gasp := Label.new()
	gasp.text = "*GASP!*"
	gasp.add_theme_font_override("font", FONT)
	gasp.add_theme_font_size_override("font_size", 20)
	gasp.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	gasp.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.1))
	gasp.add_theme_constant_override("outline_size", 4)
	gasp.z_index = 60
	gasp.z_as_relative = false
	gasp.position = Vector2(400 - 44, 186)
	add_child(gasp)
	await _beat(0.45)
	for row in rows:
		row.excitement = 0.0
	await _beat(1.1)
	gasp.queue_free()


func _carried_off() -> void:
	var puppet: Node2D = _cut.puppet if _cut else null
	if puppet == null:
		return
	var at := puppet.position
	var guards: Array[Node2D] = []
	for side in [-1, 1]:
		var guard := CutsceneTools.guard_puppet()
		guard.position = Vector2(at.x + 150 * side, at.y - 1)
		guard.scale.x = -side
		guard.z_index = 2
		_cut.add_child(guard)
		guards.append(guard)
	Sfx.play(self, "guard_alert", 0.9)
	for i in guards.size():
		var walk := _tween()
		walk.tween_property(guards[i], "position:x", at.x + (14 if i == 1 else -14), 1.0)
	await _bob(guards, 1.0)
	if _skipped:
		return
	Sfx.play(self, "guard_punch")
	_take_trophy()
	var lift := _tween()
	lift.tween_property(puppet, "position:y", at.y - 10, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _beat(0.3)
	for guard in guards:
		guard.scale.x = -1
	var off_x := at.x - 260
	var carry := _tween().set_parallel(true)
	carry.tween_property(puppet, "position:x", off_x, 1.8)
	for i in guards.size():
		carry.tween_property(guards[i], "position:x", off_x + (14 if i == 1 else -14), 1.8)
	var carried: Array[Node2D] = guards.duplicate()
	carried.append(puppet)
	_bob(carried, 1.8)
	await _beat(1.9)
	for guard in guards:
		guard.queue_free()


func _outside() -> void:
	var outside := AlarmCutaway.new()
	add_child(outside)
	outside.show()
	outside.black.color.a = 1.0
	outside._look_at(AlarmCutaway.BOTTOM_Y)
	var dad := CutsceneTools.dad_puppet()
	dad.position = Vector2(DOOR_X, STREET_Y - 6)
	dad.z_index = -2
	dad.hide()
	outside.world.add_child(dad)
	var guard := CutsceneTools.guard_puppet()
	guard.position = Vector2(DOOR_X + 6, STREET_Y - 7)
	guard.scale.x = 1
	guard.z_index = -3
	guard.hide()
	outside.world.add_child(guard)
	var trophy := Sprite2D.new()
	trophy.texture = TROPHY
	trophy.position = Vector2(DOOR_X, STREET_Y - 30)
	trophy.z_index = -9
	trophy.hide()
	outside.world.add_child(trophy)

	await outside._fade(outside.black, 0.0, 0.5)
	if _skipped:
		outside.queue_free()
		return
	dad.show()
	guard.show()
	Sfx.play(self, "door_open")
	var throw := _tween()
	throw.tween_property(dad, "position", Vector2(LAND_X, STREET_Y - 6), 0.5)
	var hop := _tween()
	hop.tween_property(dad, "position:y", STREET_Y - 26, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(dad, "position:y", STREET_Y - 6, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	dad.scale.x = 1
	await _beat(0.5)
	Sfx.play(self, "land_hard")
	CutsceneTools.shake_camera(self, 2.0)
	var squash := _tween()
	squash.tween_property(dad, "scale", Vector2(1.3, 0.7), 0.06)
	squash.tween_property(dad, "scale", Vector2(1, 1), 0.15)
	await _beat(0.5)
	guard.hide()
	Sfx.play(self, "door_close")
	await _beat(0.3)
	trophy.show()
	Sfx.play(self, "trophy_chime", 0.8)
	var up_time := 1.8
	var rise := _tween()
	rise.tween_property(trophy, "position:y", TROPHY_Y, up_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var pan := _tween()
	pan.tween_method(outside._look_at, AlarmCutaway.BOTTOM_Y, TROPHY_Y, up_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _beat(up_time + 0.1)
	if _skipped:
		outside.queue_free()
		return
	var glint := Sprite2D.new()
	glint.texture = GLINT
	glint.position = trophy.position + Vector2(3, -4)
	glint.z_index = -8
	outside.world.add_child(glint)
	Sfx.play(self, "trophy_chime")
	await _beat(0.9)
	glint.queue_free()
	dad.scale.x = -1
	var down := _tween()
	down.tween_method(outside._look_at, TROPHY_Y, AlarmCutaway.BOTTOM_Y, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _beat(1.3)
	if _skipped:
		outside.queue_free()
		return
	var director := get_tree().get_first_node_in_group("story_director")
	if director and director.text_box:
		await director.text_box.say(LINE)
	else:
		await _beat(2.5)
	await outside._fade(outside.black, 1.0, 0.4)
	_to_the_lobby()
	await outside._fade(outside.black, 0.0, 0.4)
	outside.queue_free()


func _to_the_lobby() -> void:
	if _cut == null or _cut.puppet == null:
		return
	var lobby := _lobby()
	var start: Node2D = null
	if lobby:
		start = lobby.get_node_or_null("PlayerStart") as Node2D
	if start == null:
		start = _room_node("PlayerStart") as Node2D
	var spot := start.global_position if start else _cut.to_global(Vector2(40, 160))
	var puppet := _cut.puppet
	puppet.global_position = spot
	puppet.scale = Vector2.ONE
	var lift := get_tree().get_first_node_in_group("exit_lift")
	if lift:
		lift.lifting = false
	var player := get_tree().root.find_child("Player", true, false) as Node2D
	if player:
		player.global_position = spot
		player.show()
		puppet.hide()
	else:
		puppet.show()
	for cam in get_tree().root.find_children("*", "Camera2D", true, false):
		if cam is RoomCamera:
			cam.has_room = false
	if _cut.camera:
		_cut.camera.zoom = Vector2.ONE
		if lobby:
			_cut.camera.global_position = _lobby_screen(lobby, start)
		else:
			_cut.camera.position = Vector2(200, 112)


func _lobby() -> Room:
	var hall := get_parent()
	var tower := hall.get_parent() if hall else null
	if tower == null or not tower.has_method("get_rooms"):
		return null
	var rooms: Array = tower.get_rooms()
	var at := rooms.find(hall)
	return rooms[at + 1] if at >= 0 and at + 1 < rooms.size() else null


func _lobby_screen(lobby: Room, start: Node2D) -> Vector2:
	var rect := lobby.get_world_rect()
	var spot := start.global_position if start else rect.get_center()
	var screen := ((spot - rect.position) / Room.SCREEN).floor()
	return rect.position + (screen + Vector2(0.5, 0.5)) * Room.SCREEN


func _finish() -> void:
	_drop_trophy()
	for row in _rows():
		row.excitement = 0.0
	var tv := _room_node("AwardTV")
	if tv:
		tv.set("power", 0.0)
	if _skipped:
		for child in get_children():
			if child is AlarmCutaway or child is Label:
				child.queue_free()
		if _cut:
			for child in _cut.get_children():
				if child != _cut.puppet and child != _cut.camera and child != _cut.timeline:
					child.queue_free()
		_to_the_lobby()


func _room_node(node_name: String) -> Node:
	var room := get_parent()
	return room.get_node_or_null(node_name) if room else null


func _rows() -> Array:
	var audience := _room_node("Audience")
	return audience.get_children() if audience else []


func _rect(parent: Node, rect: Rect2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = rect.position
	r.size = rect.size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _tween() -> Tween:
	var tween := create_tween()
	_tweens.append(tween)
	return tween


func _tween_camera(look: Vector2, zoom: Vector2, seconds: float) -> void:
	if _cut == null or _cut.camera == null:
		return
	var tween := _tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_cut.camera, "global_position", _cut.get_parent().to_global(look), seconds)
	tween.tween_property(_cut.camera, "zoom", zoom, seconds)


func _bob(nodes: Array[Node2D], seconds: float) -> void:
	var base: Array[float] = []
	for node in nodes:
		base.append(node.position.y)
	var t := 0.0
	while t < seconds and not _skipped and is_inside_tree():
		await get_tree().process_frame
		t += get_process_delta_time()
		for i in nodes.size():
			if is_instance_valid(nodes[i]):
				nodes[i].position.y = base[i] - roundf(absf(sin(t * 12.0)) * 2.0)
	for i in nodes.size():
		if is_instance_valid(nodes[i]):
			nodes[i].position.y = base[i]


func _beat(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not _skipped and is_inside_tree():
		await get_tree().process_frame
		left -= get_process_delta_time()
