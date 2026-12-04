class_name CutsceneTools
extends RefCounted
# Small helpers the story scenes share: one-shot sounds, camera shake, guard puppets,
# hatch debris and finding rooms and hatches. Use them as CutsceneTools.play_sound(self, ...).

const GUARD_SCENE := preload("res://scenes/guard.tscn")
const DAD_BODY := preload("res://assets/sprites/characters/dad.png")   # 4 frames: right, blink, left, blink
const KID_BODY := preload("res://assets/sprites/characters/kid.png")
const DAD_GREEN := Color(0.45, 0.86, 0.33)   # the player's colour (player.tscn tints the grey sprites)
const SLAB := preload("res://assets/sprites/pieces/hatch.png")   # a broken hatch's bits fly off it


# Plays a sound once (as a child of `parent`) and frees the player when it's done.
static func play_sound(parent: Node, stream: AudioStream, pitch: float, volume_db := 0.0) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	parent.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


# Shakes the current camera a little (bigger amount = harder shake).
static func shake_camera(any_node: Node, amount: float) -> void:
	var cam := any_node.get_viewport().get_camera_2d()
	if cam == null:
		return
	var tween := cam.create_tween()
	for i in 4:
		var a := amount * (1.0 - i / 4.0)
		tween.tween_property(cam, "offset", Vector2(randf_range(-a, a), randf_range(-a, a)), 0.03)
	tween.tween_property(cam, "offset", Vector2.ZERO, 0.04)


# A copy of a guard's look (the "Visual" child of scenes/guard.tscn) with no brain:
# a puppet for cutscenes.
static func guard_puppet() -> Node2D:
	var guard := GUARD_SCENE.instantiate()
	var look: Node2D = guard.get_node("Visual").duplicate()
	guard.free()
	return look


# Dad for cutscenes, with no brain: his body (12 x 12, its middle at 0, 0) and a kid on
# each side where his fists are ("LeftKid" and "RightKid", 5 x 5).
static func dad_puppet() -> Node2D:
	var dad := Node2D.new()
	var body := Sprite2D.new()
	body.name = "Body"
	body.texture = DAD_BODY
	body.hframes = 4   # (frame 0: looking right; flip him with scale.x)
	dad.add_child(body)
	for side in [-1, 1]:
		var kid := kid_puppet()
		kid.name = "RightKid" if side > 0 else "LeftKid"
		kid.position = Vector2(9 * side, 2)
		dad.add_child(kid)
	return dad


# One of Dad's kids (his fists) for cutscenes.
static func kid_puppet() -> Sprite2D:
	var kid := Sprite2D.new()
	kid.texture = KID_BODY
	return kid


# Throws 14 bits of a broken hatch up from `at` (in `parent`'s coordinates).
static func throw_debris(parent: Node2D, at: Vector2, spread: float, z: int) -> void:
	for i in 14:
		var piece := Sprite2D.new()
		piece.texture = SLAB
		piece.region_enabled = true
		piece.region_rect = Rect2(randi_range(0, 10), randi_range(0, 10), randi_range(3, 6), randi_range(3, 5))
		piece.z_index = z
		parent.add_child(piece)
		var start := at + Vector2(randf_range(-spread, spread), randf_range(-2, 4))
		var velocity := Vector2(randf_range(-110, 110), randf_range(-260, -120))
		var spin := randf_range(-12, 12)
		var tween := piece.create_tween()
		tween.tween_method(CutsceneTools._move_debris.bind(piece, start, velocity, spin), 0.0, 1.4, 1.4)
		tween.tween_callback(piece.queue_free)


# One debris piece at time t: flying out and falling under gravity, spinning.
static func _move_debris(t: float, piece: Sprite2D, start: Vector2, velocity: Vector2, spin: float) -> void:
	piece.position = start + velocity * t + Vector2(0, 450) * t * t
	piece.rotation = spin * t


# The room (from the "rooms" group) that has this point in it, or null.
static func room_at(tree: SceneTree, point: Vector2) -> Node2D:
	for room in tree.get_nodes_in_group("rooms"):
		if room.get_world_rect().has_point(point):
			return room
	return null


# The x of the middle of a room's floor opening (its EntranceHatch or Entrance marker).
static func hatch_x(room: Node2D) -> float:
	var hatch := room.get_node_or_null("EntranceHatch") as Node2D
	if hatch:
		if hatch.has_method("get_gap_size"):
			return hatch.global_position.x + hatch.get_gap_size().x / 2.0
		return hatch.global_position.x + 24.0
	var marker := room.get_node_or_null("Entrance") as Node2D
	if marker:
		return marker.global_position.x
	return room.get_world_rect().get_center().x


# The hatches between a room and the room below it: this room's EntranceHatch and
# the lower room's ExitHatch.
static func hatches_under(room: Node2D) -> Array[Node2D]:
	var found: Array[Node2D] = []
	var hatch := room.get_node_or_null("EntranceHatch") as Node2D
	if hatch:
		found.append(hatch)
	var below := room_at(room.get_tree(), Vector2(hatch_x(room), room.get_world_rect().end.y + 8.0))
	if below:
		var exit := below.get_node_or_null("ExitHatch") as Node2D
		if exit:
			found.append(exit)
	return found
