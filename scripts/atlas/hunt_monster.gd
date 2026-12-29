extends LegionSoldier

## 时间轴的咬合事件来自巨蛙 Spine 数据，伤害、死亡与接触判定仍由共享战斗系统处理。
var body: Node2D
var _contact_time: float

static func supports_body(node: Node) -> bool:
	if not node is Node2D:
		return false
	var player := node.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null:
		return false
	for clip: StringName in [&"Idle", &"Walk", &"Attack", &"Hit", &"Dead"]:
		if not player.has_animation(clip) or player.get_animation(clip).length <= 0.0:
			return false
	var attack := player.get_animation(&"Attack")
	var contact: float = attack.get_meta(&"contact_time", -1.0)
	return contact >= 0.0 and contact < attack.length

func _ready() -> void:
	animation = body.get_node("AnimationPlayer") as AnimationPlayer
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	hit_reaction = animation.get_animation(&"Hit")
	_contact_time = animation.get_animation(&"Attack").get_meta(&"contact_time")
	visual.add_child(body)

func _face(facing_x: float) -> void:
	# 原画朝左，翻外层容器，不改动画控制的骨骼。
	visual.scale.x = -signf(facing_x) * absf(visual.scale.x)

func _play_native(clip: StringName) -> void:
	var source := clip
	match clip:
		&"Run": source = &"Walk"
		HIT_REACTION_CLIP: source = &"Hit"
		&"Dead1", &"Dead2": source = &"Dead"
		&"Victory", &"Defeat": source = &"Idle"
	animation.play(source)
	animation.seek(0.0, true)
	_state = clip

func _present(delta: float, attack_step: float) -> void:
	var before := animation.current_animation_position if attack_step > 0.0 else 0.0
	super._present(delta, attack_step)
	# 只在物理步跨过咬合事件时上报，攻击是否仍然有效由 combat_state 判定。
	if attack_step > 0.0 and (before == 0.0 or before + 0.000001 < _contact_time) \
			and animation.current_animation_position + 0.000001 >= _contact_time:
		on_native_event("OnAttackHit")
