class_name InteractPrompt
extends Node2D
# The E key cap that pops up over whatever pressing E ("interact") would work on right now (the
# user, 2026-12-04: "add an e popup for things interactible with e"): a lever Dad can flick,
# binoculars he can look through, a keycard door he can open. It shows over the nearest one and
# fades out when there's none.
# Each of those joins the group "interactable" and has can_interact(by) (the same check its own
# E handling uses, so the two never disagree) and prompt_position() (where the cap's bottom
# middle goes: just above the thing).
# The cap is the tutorial signs' own E key (assets/sprites/tutorial/key_E.png). Hidden while a
# cutscene plays (StoryDirector.busy) or Dad's frozen, dying or hidden.
# StoryDirector adds it (add_child(InteractPrompt.new())); it finds Dad by himself.

const GROUP := "interact_prompt"   # Binoculars keep their own E hidden while one of these is around
const KEY := preload("res://assets/sprites/tutorial/key_E.png")
# Over everything in the rooms (props, tutorial signs, sign blocks' text at 5), under the HUD.
# Dad comes before us in the tree, so he can't be drawn over it: it never sits on him instead.
const Z := 10
const POP_TIME := 0.18     # seconds to pop up to full size
const POP_FROM := 0.4      # its size when it starts to pop
const FADE_IN := 12.0      # alpha per second
const FADE_OUT := 6.0
const CLEAR := 2.0         # pixels kept between the cap and Dad
const BODY := Rect2(-6, -6, 12, 12)   # Dad's body (MainBody's square), in its own coordinates

var _player: CharacterBody2D
var _director: Node
var _target: Node2D        # what it's over now (null: fading out, or gone)
var _key: Sprite2D
var _pop := 1.0            # 0 -> 1 while it pops up


func _ready() -> void:
	add_to_group(GROUP)
	z_as_relative = false
	z_index = Z
	_key = Sprite2D.new()
	_key.name = "Key"
	_key.texture = KEY
	_key.centered = false
	_key.offset = Vector2(-floorf(KEY.get_width() / 2.0), -KEY.get_height())   # bottom middle on our origin
	add_child(_key)
	modulate.a = 0.0
	visible = false


func _process(delta: float) -> void:
	var target := _find_target()
	if target != null and target != _target:
		_pop = 0.0   # something new: pop up over it
	_target = target
	if target:
		global_position = _spot(target)
		modulate.a = move_toward(modulate.a, 1.0, delta * FADE_IN)
	else:
		modulate.a = move_toward(modulate.a, 0.0, delta * FADE_OUT)   # fades where it was
	_pop = minf(_pop + delta / POP_TIME, 1.0)
	_key.scale = Vector2.ONE * lerpf(POP_FROM, 1.0, _ease_out_back(_pop))
	visible = modulate.a > 0.0


# Is the prompt showing over something now? (For tests and other scripts.)
func is_showing() -> bool:
	return _target != null


func get_target() -> Node2D:
	return _target


# The nearest thing E would work on right now, or null (none, or Dad's busy).
func _find_target() -> Node2D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().root.find_child("Player", true, false) as CharacterBody2D
		if _player == null:
			return null
	if _hidden():
		return null
	var best: Node2D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		var thing := node as Node2D
		if thing == null or not thing.can_process() or not thing.is_physics_processing():
			continue   # its room is asleep (or it's switched off): E does nothing there
		if not thing.has_method("can_interact") or not thing.can_interact(_player):
			continue
		var distance := _player.global_position.distance_squared_to(thing.prompt_position())
		if distance < best_distance:
			best = thing
			best_distance = distance
	return best


# A cutscene, or Dad frozen (cutscenes, the keycard hand-over), dying or hidden: no prompt.
func _hidden() -> bool:
	if DeathEffect.is_dying(_player) or not _player.can_process() or not _player.is_visible_in_tree():
		return true
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("story_director")
	return _director != null and (_director.busy or _director.climb_over)


# Where the cap's bottom middle goes: the thing's spot, or just over Dad's head if the cap
# would cover him there (say he's jumping past a lever).
func _spot(target: Node2D) -> Vector2:
	var spot: Vector2 = target.prompt_position().round()
	var cap := Rect2(spot + _key.offset, KEY.get_size())
	var dad := _dad_rect().grow(CLEAR)
	if cap.intersects(dad):
		spot.y = floorf(dad.position.y)
	return spot


# Dad's body as drawn (it squashes and stretches), in the world.
func _dad_rect() -> Rect2:
	var body := _player.get_node_or_null("MainBody") as Node2D
	if body:
		return body.global_transform * BODY
	return Rect2(_player.global_position + BODY.position, BODY.size)


# 0 -> 1, overshooting a little before it settles (the pop).
static func _ease_out_back(t: float) -> float:
	var s := 1.70158
	var u := t - 1.0
	return 1.0 + (s + 1.0) * u * u * u + s * u * u
