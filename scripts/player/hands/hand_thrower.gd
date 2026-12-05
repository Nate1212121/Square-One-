class_name HandThrower
extends Node2D
# Dad's two kids (his fists). This throws them, calls them back, and makes sure they
# never get left behind. Holding the mouse to aim is handled by the Aim child.

signal hand_thrown
signal hand_returned

const HAND_SCENE := preload("res://scenes/hand.tscn")
const WORLD_LAYER := 1 | 16   # what thrown kids bump into: World + HandBlocker

@export var aim_strength := 6.0      # throw speed per pixel dragged from where you pressed (higher = less drag needed)
@export var min_throw_speed := 80.0
@export var max_throw_speed := 480.0
@export var spin := 18.0             # so the kid tumbles through the air
@export var fling_lean := 0.25       # Dad leans into the throw...
@export var fling_hold := 0.08       # ...holds it for a moment...
@export var fling_time := 0.35       # ...then wobbles back upright
@export var pop_back_time := 0.3     # a kid popped on spikes grows back onto Dad this fast

var thrown := {}          # fist -> its Hand out in the level, in the order they were thrown
var hidden_shapes := {}   # fist -> its polygon while the kid is away
var lean_tween: Tween

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var fists: Array[Polygon2D] = [player.get_node("LeftFist"), player.get_node("RightFist")]


func _ready() -> void:
	_watch_rooms.call_deferred()


# Going into another room brings both kids home (2026-12-04, the user: "when u go into a new
# room you should auto recall your kids").
func _watch_rooms() -> void:
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower and tower.has_signal("room_entered"):
		tower.room_entered.connect(func(_room: Node) -> void: bring_all_home())


func _physics_process(_delta: float) -> void:
	if DeathEffect.is_dying(player):
		bring_all_home()   # you respawn holding both kids
		return

	if Input.is_action_just_pressed("recall"):
		recall_one()

	# A kid that fell way below Dad (into a pit, or its room got deleted) comes back
	for hand: Hand in thrown.values():
		if not hand.is_going_home() and not hand.is_popped() and hand.global_position.y > player.global_position.y + 400.0:
			recall_all()
			break


func throw_at(target: Vector2, from := Vector2.INF) -> bool:
	var fist := pick_fist(target)
	if fist == null:
		return false   # both kids are already out
	if from == Vector2.INF:
		from = throw_start(fist)

	var hand: Hand = HAND_SCENE.instantiate()
	hand.home = fist
	hand.add_child(copy_of(fist))
	hand.came_home.connect(_on_hand_came_home)
	player.get_parent().add_child(hand)
	hand.global_position = from
	hand.add_collision_exception_with(player)
	hand.linear_velocity = throw_velocity(from, target)
	hand.angular_velocity = spin * signf(hand.linear_velocity.x)
	# One roll per throw: 1 in 4 throws say something, once (kid_lines.gd THROW_CHANCE)
	hand.quip_left = 1 if randf() < KidLines.THROW_CHANCE else 0
	if hand.quip_left > 0 and randf() < KidLines.RELEASE_SHARE:
		hand.thrown_line_in = KidLines.THROWN_DELAY   # a moment after Dad lets go, it yells about it

	thrown[fist] = hand
	hide_fist(fist)
	Sfx.play(self, "throw")
	fling(target)
	hand_thrown.emit()
	return true


# Right click: the kid nearest the mouse comes back (with only one out, that one, wherever you
# point). A popped kid can't be called. (2026-12-03: it used to be the kid thrown first, so a
# kid parked on a button came back instead of the one you'd just used; the rooms need both
# "keep the first, call the second" and the other way round.)
#
# A kid off the screen counts as standing at the screen's edge on its side, so pointing at
# that edge picks it (2026-12-04: with Dad far from both, every spot on the screen was nearer
# the kid he could see, so the one left behind could never be picked).
func recall_one() -> void:
	var aim := player.get_global_mouse_position() if player is CanvasItem else Vector2.INF
	var view := _world_on_screen()
	var best: Hand = null
	var best_distance := INF
	for hand: Hand in thrown.values():
		if hand.is_going_home() or hand.is_popped():
			continue
		var at := hand.global_position
		if view.has_area():
			at = at.clamp(view.position, view.end)
		var distance := at.distance_to(aim)
		if best == null or distance < best_distance:
			best = hand
			best_distance = distance
	if best:
		best.go_home()


# The part of the world on the screen right now.
func _world_on_screen() -> Rect2:
	var item := player as CanvasItem
	if item == null:
		return Rect2()
	return item.get_canvas_transform().affine_inverse() * item.get_viewport_rect()


func recall_all() -> void:
	for hand: Hand in thrown.values():
		hand.go_home()


# Dying: both kids are back on Dad instantly.
func bring_all_home() -> void:
	for fist: Polygon2D in thrown.keys():
		thrown[fist].queue_free()
		show_fist(fist)
		fist.scale = Vector2.ONE   # in case it was mid pop-back
	thrown.clear()


func hands_left() -> int:
	return fists.size() - thrown.size()


# Aiming right throws the right kid first (and left throws the left one).
func pick_fist(target: Vector2) -> Polygon2D:
	var order := fists.duplicate()
	if target.x >= player.global_position.x:
		order.reverse()
	for fist in order:
		if not thrown.has(fist):
			return fist
	return null


# Throws (and the aim dots) leave from the center of Dad's body, the same point the
# slingshot pull is measured from. Dad's body is bigger than a kid, so this spot is
# never inside a wall.
func throw_start(_fist: Polygon2D) -> Vector2:
	return player.global_position


func throw_velocity(from: Vector2, target: Vector2) -> Vector2:
	var aim := target - from
	if aim.length() < 0.001:
		aim = Vector2.UP
	var speed := clampf(aim.length() * aim_strength, min_throw_speed, max_throw_speed)
	return aim.normalized() * speed


# Lean Dad's body (used by the wind-up while aiming).
func lean(amount: float) -> void:
	if lean_tween:
		lean_tween.kill()
	body.skew = amount


# On release Dad flings forward into the throw, then wobbles back upright.
func fling(target: Vector2) -> void:
	var side := 1.0 if target.x >= player.global_position.x else -1.0
	lean(side * fling_lean)
	lean_tween = create_tween()
	lean_tween.tween_interval(fling_hold)
	lean_tween.tween_property(body, "skew", 0.0, fling_time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# The fist is hidden by emptying its shape, not with visible = false, because the
# movement script's afterimages copy the shape (so no ghost fist appears either).
func hide_fist(fist: Polygon2D) -> void:
	hidden_shapes[fist] = fist.polygon
	fist.polygon = PackedVector2Array()


func show_fist(fist: Polygon2D) -> void:
	fist.polygon = hidden_shapes.get(fist, fist.polygon)
	hidden_shapes.erase(fist)


# The thrown kid looks exactly like the fist, so new fist art shows up on thrown kids too.
func copy_of(fist: Polygon2D) -> Polygon2D:
	var look := fist.duplicate() as Polygon2D
	look.position = Vector2.ZERO
	look.rotation = 0.0
	look.scale = Vector2.ONE
	return look


func _on_hand_came_home(hand: Hand) -> void:
	thrown.erase(hand.home)
	show_fist(hand.home)
	if hand.is_popped():
		pop_back(hand.home)
	hand.queue_free()
	Sfx.play(self, "catch")
	hand_returned.emit()


# A kid that popped on spikes grows back into place with a little overshoot.
func pop_back(fist: Polygon2D) -> void:
	fist.scale = Vector2.ZERO
	var t := fist.create_tween()
	t.tween_property(fist, "scale", Vector2.ONE, pop_back_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

