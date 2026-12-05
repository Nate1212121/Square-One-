class_name HandThrower
extends Node2D

const HAND_SCENE := preload("res://scenes/hand.tscn")
const WORLD_LAYER := 1 | 16

@export var aim_strength := 6.0
@export var min_throw_speed := 80.0
@export var max_throw_speed := 480.0
@export var spin := 18.0
@export var fling_lean := 0.25
@export var fling_hold := 0.08
@export var fling_time := 0.35
@export var pop_back_time := 0.3

var thrown := {}
var hidden_shapes := {}
var lean_tween: Tween
var _throws_to_line := 2

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var fists: Array[Polygon2D] = [player.get_node("LeftFist"), player.get_node("RightFist")]


func _ready() -> void:
	_watch_rooms.call_deferred()


func _watch_rooms() -> void:
	var tower := get_tree().root.find_child("Tower", true, false)
	if tower and tower.has_signal("room_entered"):
		tower.room_entered.connect(func(_room: Node) -> void: bring_all_home())


func _physics_process(_delta: float) -> void:
	if DeathEffect.is_dying(player):
		bring_all_home()
		return

	if Input.is_action_just_pressed("recall"):
		recall_one()

	for hand: Hand in thrown.values():
		if not hand.is_going_home() and not hand.is_popped() and hand.global_position.y > player.global_position.y + 400.0:
			recall_all()
			break


func throw_at(target: Vector2, from := Vector2.INF) -> bool:
	var fist := pick_fist(target)
	if fist == null:
		return false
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
	_throws_to_line -= 1
	if _throws_to_line <= 0:
		_throws_to_line = randi_range(KidLines.LINE_EVERY_MIN, KidLines.LINE_EVERY_MAX)
		hand.quip_left = 1
		if randf() < KidLines.RELEASE_SHARE:
			hand.thrown_line_in = KidLines.THROWN_DELAY

	thrown[fist] = hand
	hide_fist(fist)
	Sfx.play(self, "throw")
	fling(target)
	return true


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


func _world_on_screen() -> Rect2:
	var item := player as CanvasItem
	if item == null:
		return Rect2()
	return item.get_canvas_transform().affine_inverse() * item.get_viewport_rect()


func recall_all() -> void:
	for hand: Hand in thrown.values():
		hand.go_home()


func bring_all_home() -> void:
	for fist: Polygon2D in thrown.keys():
		thrown[fist].queue_free()
		show_fist(fist)
		fist.scale = Vector2.ONE
	thrown.clear()


func hands_left() -> int:
	return fists.size() - thrown.size()


func pick_fist(target: Vector2) -> Polygon2D:
	var order := fists.duplicate()
	if target.x >= player.global_position.x:
		order.reverse()
	for fist in order:
		if not thrown.has(fist):
			return fist
	return null


func throw_start(_fist: Polygon2D) -> Vector2:
	return player.global_position


func throw_velocity(from: Vector2, target: Vector2) -> Vector2:
	var aim := target - from
	if aim.length() < 0.001:
		aim = Vector2.UP
	var speed := clampf(aim.length() * aim_strength, min_throw_speed, max_throw_speed)
	return aim.normalized() * speed


func lean(amount: float) -> void:
	if lean_tween:
		lean_tween.kill()
	body.skew = amount


func fling(target: Vector2) -> void:
	var side := 1.0 if target.x >= player.global_position.x else -1.0
	lean(side * fling_lean)
	lean_tween = create_tween()
	lean_tween.tween_interval(fling_hold)
	lean_tween.tween_property(body, "skew", 0.0, fling_time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func hide_fist(fist: Polygon2D) -> void:
	hidden_shapes[fist] = fist.polygon
	fist.polygon = PackedVector2Array()


func show_fist(fist: Polygon2D) -> void:
	fist.polygon = hidden_shapes.get(fist, fist.polygon)
	hidden_shapes.erase(fist)


func copy_of(fist: Polygon2D) -> Polygon2D:
	var look := fist.duplicate() as Polygon2D
	look.position = Vector2.ZERO
	look.rotation = 0.0
	look.scale = Vector2.ONE
	return look


func _on_hand_came_home(hand: Hand) -> void:
	if hand.quip_left > 0:
		_throws_to_line = 1
	thrown.erase(hand.home)
	show_fist(hand.home)
	if hand.is_popped():
		pop_back(hand.home)
	hand.queue_free()
	Sfx.play(self, "catch")


func pop_back(fist: Polygon2D) -> void:
	fist.scale = Vector2.ZERO
	var t := fist.create_tween()
	t.tween_property(fist, "scale", Vector2.ONE, pop_back_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
