extends Node2D
## 双角色动作台。只驱动场景内的显示对象，不创建军团或改写委托。
const TIP := Vector2(423, 20)
const FPS := 60.0

@onready var frog: AnimationPlayer = $Frog/AnimationPlayer
@onready var rig: Skeleton2D = $Frog/Rig
@onready var tongue: Bone2D = rig.find_child("tongue") as Bone2D
@onready var neck: Bone2D = rig.find_child("neck") as Bone2D
@onready var chin: Sprite2D = rig.find_child("slot_chin") as Sprite2D
@onready var skull: Sprite2D = rig.find_child("slot_skull") as Sprite2D
@onready var mouth_mask: Polygon2D = $MouthMask
@onready var guard: LegionSoldier = $MouthMask/Guard
@onready var shadow: Sprite2D = $MouthMask/Guard/Visual/Shadow
@onready var body: Sprite2D = $MouthMask/Guard/Visual/Body
@onready var head: Sprite2D = $MouthMask/Guard/Visual/Body/Head
@onready var hair: Sprite2D = $MouthMask/Guard/Visual/Body/Head/Hair
@onready var _body_color := body.self_modulate
@onready var _head_color := head.self_modulate
@onready var _hair_color := hair.self_modulate
var catch_at: float
var close_at: float
var duration: float
var clock := 0.0
var playing := true
var _start: Vector2
var _grip: Vector2

func _ready() -> void:
	frog.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var clip := frog.get_animation(&"Swallow")
	duration = round(clip.length * FPS) / FPS
	catch_at = clip.get_meta(&"TongueCatch")
	close_at = clip.get_meta(&"MouthClosed")
	frog.play(&"Swallow")
	frog.seek(catch_at, true)
	_start = to_local(tongue.to_global(TIP))
	_grip = Vector2(0, _start.y)
	# 仅在双角色场景把下颌提到上颌层。同层先画卫兵，使舌头留在身后、嘴唇挡在身前。
	chin.z_index = skull.z_index
	mouth_mask.z_index = skull.z_index
	seek(0.0)
	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit() -> void:
	var size := get_viewport_rect().size
	scale = Vector2.ONE * minf(size.x / 405.0, size.y / 234.0)
	position = size * Vector2(0.685, 0.76)

func seek(seconds: float) -> void:
	clock = clampf(seconds, 0.0, duration)
	frog.seek(clock, true)
	var caught := clock >= catch_at
	var phase := clampf(inverse_lerp(catch_at, close_at, clock), 0.0, 1.0)
	var anim: StringName = LegionSoldier.HIT_REACTION_CLIP if caught else &"Idle"
	if guard.animation.current_animation != anim:
		guard.animation.play(&"RESET")
		guard.animation.advance(0.0)
		# RESET 会清掉角色场景的肤色。动作台没有军团可用来重新配装。
		body.self_modulate = _body_color
		head.self_modulate = _head_color
		hair.self_modulate = _hair_color
		guard.cape.modulate = Color("a9dfff")
		guard.animation.play(anim)
	guard.animation.seek(minf(clock - catch_at if caught else clock, guard.animation.current_animation_length), true)
	guard.visible = clock < close_at
	var point := _start
	if caught:
		# 舌尖粘住胸甲，重心先被拉起，脚后甩。到唇边时改由上下颌遮挡。
		point = to_local(tongue.to_global(TIP))
		var throat := to_local(neck.to_global(Vector2(155, -130)))
		point = point.lerp(throat, smoothstep(0.69, 1.0, phase))
	# 喉口边界随颈骨移动，让头盔、身体和剑依次进入，避免整个人突然换层。
	var edge := to_local(neck.global_position).x
	mouth_mask.polygon = PackedVector2Array([Vector2(-400, -220), Vector2(edge, -220),
		Vector2(edge, 100), Vector2(-400, 100)])
	guard.rotation = deg_to_rad(88.0 * smoothstep(0.09, 0.72, phase) - 11.0 * sin(phase * TAU))
	guard.position = point - _grip.rotated(guard.rotation)
	shadow.global_rotation = 0.0
	shadow.global_position = to_global(Vector2(point.x, 0))
	shadow.modulate.a = 1.0 - smoothstep(0.16, 0.54, phase)

func _process(delta: float) -> void:
	if playing:
		seek(fposmod(clock + delta, duration))

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo(): return
	var key := (event as InputEventKey).keycode
	match key:
		KEY_SPACE: playing = not playing
		KEY_LEFT, KEY_RIGHT:
			playing = false
			var frame := roundi(clock * FPS) + (1 if key == KEY_RIGHT else -1)
			seek(frame / FPS)
		KEY_HOME: seek(0.0)
