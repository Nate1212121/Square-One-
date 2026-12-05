@tool
class_name AwardTV
extends Node2D
## The big old TV that comes down over the stage in the award room
## (scenes/story/award_tv.tscn), hung on two cables from above the ceiling.
## The node sits where the TV hangs once it's down (the middle of its top
## edge); Lowered slides it down from Drop Height above that.
##
## Keyframe these from a cutscene:
##   Lowered  0 = up out of sight, 1 = hanging here (go a bit past 1 and back
##            for a bounce when it stops)
##   Power    0 = off, up to 0.4 = the tube warming up (a line of light, then a
##            flash), 1 = on
##   Snow     how much static covers the picture: 1 = all static, 0 = just
##            whatever is under Rig/Screen/Picture (put the broadcast there: it's
##            clipped to the glass)
## The static hisses while it shows (Rig/Hiss), louder the more snow there is.

## How far above its hanging spot the TV starts (far enough to be out of the room).
@export var drop_height := 200.0:
	set(value):
		drop_height = value
		_update_rig()
## 0 = up out of sight, 1 = hanging here.
@export_range(0.0, 1.2, 0.01) var lowered := 1.0:
	set(value):
		lowered = value
		_update_rig()
## 0 = off, 0..0.4 = warming up, 1 = on.
@export_range(0.0, 1.0, 0.01) var power := 0.0:
	set(value):
		power = value
		_update_screen()
## How much of the picture is static (once it's on).
@export_range(0.0, 1.0, 0.01) var snow := 1.0:
	set(value):
		snow = value
		_update_screen()
## The cables' color.
@export var cable_color := Color(0.06, 0.08, 0.12)

const CABLE_X: Array[float] = [-20.0, 19.0]   # where the cables hook on (the gold rings)
const WARM_UP := 0.4                          # Power below this: the tube warming up
const SNOW_FPS := 18.0
const HISS_DB := -16.0                        # the hiss with the screen all snow

var _snow_time := 0.0

@onready var rig: Node2D = $Rig
@onready var screen: Control = $Rig/Screen
@onready var picture: Node2D = $Rig/Screen/Picture
@onready var snow_sprite: Sprite2D = $Rig/Screen/Snow
@onready var glow: ColorRect = $Rig/Screen/Glow
@onready var led: ColorRect = $Rig/Led
@onready var hiss: AudioStreamPlayer2D = get_node_or_null("Rig/Hiss")


func _ready() -> void:
	_update_rig()
	_update_screen()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or snow_sprite == null:
		return
	if snow_sprite.visible:
		_snow_time += delta
		if _snow_time >= 1.0 / SNOW_FPS:
			_snow_time = 0.0
			snow_sprite.frame = (snow_sprite.frame + 1 + randi() % (snow_sprite.hframes - 1)) % snow_sprite.hframes
			snow_sprite.flip_h = randf() < 0.5
			snow_sprite.flip_v = randf() < 0.5
	_update_hiss()


func _update_rig() -> void:
	if not is_node_ready():
		return
	rig.position.y = roundf(-drop_height * (1.0 - lowered))
	rig.visible = lowered > 0.0 or Engine.is_editor_hint()
	queue_redraw()


func _update_screen() -> void:
	if not is_node_ready():
		return
	var size := screen.size
	led.visible = power > 0.0
	if power <= 0.0:
		glow.visible = false
		snow_sprite.visible = false
		picture.visible = false
		return
	glow.visible = true
	if power < WARM_UP:
		# A dot of light stretches into a line across the middle, then opens up
		var t := power / WARM_UP
		snow_sprite.visible = false
		picture.visible = false
		var line := Vector2(size.x, 1.0)
		if t < 0.5:
			line.x = maxf(2.0, roundf(size.x * t / 0.5))
		else:
			line.y = maxf(1.0, roundf(size.y * (t - 0.5) / 0.5))
		glow.size = line
		glow.position = ((size - line) / 2.0).round()
		glow.color = Color(0.92, 0.93, 0.91, 1.0)
	else:
		# On: the flash fades, and there's the picture (under however much snow)
		var t := (power - WARM_UP) / (1.0 - WARM_UP)
		glow.position = Vector2.ZERO
		glow.size = size
		glow.color = Color(0.92, 0.93, 0.91, 1.0 - t)
		picture.visible = snow < 1.0
		snow_sprite.visible = snow > 0.0
		snow_sprite.modulate.a = snow
	_update_hiss()


func _update_hiss() -> void:
	if hiss == null or Engine.is_editor_hint():
		return
	var loud := snow if power >= WARM_UP else 0.0
	if loud <= 0.01 or not is_visible_in_tree():
		if hiss.playing:
			hiss.stop()
		return
	hiss.volume_db = HISS_DB + linear_to_db(loud)
	if not hiss.playing:
		hiss.play()


# The cables, from the gold rings up past the ceiling (the ceiling tiles hide
# their ends: the TV draws behind the room's foreground). In the editor, a
# dashed outline shows where it hangs when it's down.
func _draw() -> void:
	if not is_node_ready():
		return
	var top := _room_top() - 8.0
	var hook_y := rig.position.y
	if hook_y > top:
		for x in CABLE_X:
			draw_rect(Rect2(x, top, 1.0, hook_y - top + 1.0), cable_color)
	if Engine.is_editor_hint() and lowered < 1.0:
		draw_dashed_line(Vector2(-32, 0), Vector2(32, 0), Color(1, 0.8, 0.3, 0.6), 1.0, 3.0)
		draw_dashed_line(Vector2(-32, 48), Vector2(32, 48), Color(1, 0.8, 0.3, 0.6), 1.0, 3.0)
		draw_dashed_line(Vector2(-32, 0), Vector2(-32, 48), Color(1, 0.8, 0.3, 0.6), 1.0, 3.0)
		draw_dashed_line(Vector2(32, 0), Vector2(32, 48), Color(1, 0.8, 0.3, 0.6), 1.0, 3.0)


# The top of the room the TV is in, in this node's coordinates.
func _room_top() -> float:
	var node := get_parent()
	while node != null and not node is Room:
		node = node.get_parent()
	if node == null:
		return -drop_height - 64.0
	return to_local((node as Node2D).global_position).y
