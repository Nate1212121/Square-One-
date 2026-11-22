class_name HandThrower
extends Node2D
# Dad's two kids (his fists). This throws them, calls them back, and makes sure they
# never get left behind. Holding the mouse to aim is handled by the Aim child.

signal hand_thrown
signal hand_returned

const HAND_SCENE := preload("res://scenes/hand.tscn")
const WORLD_LAYER := 1   # what thrown kids bump into

@export var aim_strength := 3.0      # throw speed per pixel between Dad and the mouse
@export var min_throw_speed := 80.0
@export var max_throw_speed := 480.0
@export var spin := 18.0             # so the kid tumbles through the air
@export var fling_lean := 0.25       # Dad leans into the throw...
@export var fling_hold := 0.08       # ...holds it for a moment...
@export var fling_time := 0.35       # ...then wobbles back upright
@export var throw_sound: AudioStream = preload("res://assets/sound effects/throw.wav")

var thrown := {}          # fist -> its Hand out in the level, in the order they were thrown
var hidden_shapes := {}   # fist -> its polygon while the kid is away
var lean_tween: Tween
var throw_player: AudioStreamPlayer

@onready var player: PlayerMovement = get_parent()
@onready var body: Polygon2D = player.get_node("MainBody")
@onready var fists: Array[Polygon2D] = [player.get_node("LeftFist"), player.get_node("RightFist")]


func _ready() -> void:
	throw_player = AudioStreamPlayer.new()
	throw_player.stream = throw_sound
	add_child(throw_player)

	var generator := get_tree().root.find_child("LevelGenerator", true, false)
	if generator:
		generator.room_entered.connect(_on_new_floor)


func _physics_process(_delta: float) -> void:
	if DeathEffect.is_dying(player):
		bring_all_home()   # you respawn holding both kids
		return

	if Input.is_action_just_pressed("recall"):
		recall_one()

	# A kid that fell way below Dad (into a pit, or its room got deleted) comes back
	for hand: Hand in thrown.values():
		if not hand.is_going_home() and hand.global_position.y > player.global_position.y + 400.0:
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

	thrown[fist] = hand
	hide_fist(fist)
	throw_player.play()
	fling(target)
	hand_thrown.emit()
	return true


# Right click: only the kid that was thrown first comes back.
func recall_one() -> void:
	for hand: Hand in thrown.values():
		if not hand.is_going_home():
			hand.go_home()
			return


func recall_all() -> void:
	for hand: Hand in thrown.values():
		hand.go_home()


# Dying: both kids are back on Dad instantly.
func bring_all_home() -> void:
	for fist: Polygon2D in thrown.keys():
		thrown[fist].queue_free()
		show_fist(fist)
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


# Throws leave from where the fist is drawn. If that spot is inside a wall or the floor,
# slide it toward Dad until it's free, so the kid doesn't get knocked off course.
func throw_start(fist: Polygon2D) -> Vector2:
	var start := fist.to_global(fist.offset)

	var circle := CircleShape2D.new()
	circle.radius = Hand.RADIUS + 0.5
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.collision_mask = WORLD_LAYER
	query.exclude = [player.get_rid()]

	var space := player.get_world_2d().direct_space_state
	var dad_center := player.global_position + Vector2(0, -2)
	for i in 12:
		query.transform = Transform2D(0.0, start)
		if space.intersect_shape(query, 1).is_empty():
			break
		start = start.move_toward(dad_center, 1.0)
	return start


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
	hand.queue_free()
	hand_returned.emit()


func _on_new_floor(_index: int, _room: Node2D) -> void:
	recall_all()   # the floor below gets deleted soon, so the kids come along
