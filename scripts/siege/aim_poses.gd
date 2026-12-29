extends RefCounted
## 攻城兵的朝右局部姿态。镜像和镜头投影由显示层处理，缓存跟驻军同寿命。
const Garrison := preload("res://scripts/march_garrison.gd")

static func clip(library: Garrison, profile: Full3dUnitProfile, slope: int, unshielded: bool) -> Garrison.Poses:
	slope = clampi(slope, -4, 4)
	unshielded = unshielded and profile.stats.shield > 0.0
	var attack: StringName = profile.attack_clips[0]
	var key := "siege/aim/%d/%s/%d/%d" % [profile.get_instance_id(), attack, slope, int(unshielded)]
	if not library._clips.has(key):
		var direction := Vector2.from_angle(slope * PI / 8.0)
		var aim := _calibrate.bind(profile.stats.visual_scene, attack, direction, unshielded)
		library._clips[key] = library._sample(profile, attack, false, aim)
	return library._clips[key]

static func _calibrate(visual: Node2D, parts: Array[Sprite2D], scene: PackedScene,
		attack: StringName, direction: Vector2, unshielded: bool) -> Callable:
	if unshielded:
		parts.erase(visual.get_node("HandLeft/Shield"))
	# 驻军为采样卸掉了角色脚本。只在离树实例读取该兵种的挂点与偏移，绝不启动战斗。
	var config := scene.instantiate() as LegionSoldier
	var source := visual.get_parent()
	var weapon := source.get_node(config.get_path_to(config.directional_attack_weapon)) as Node2D
	var axis: Node2D
	if config.directional_attack_axis:
		axis = source.get_node(config.get_path_to(config.directional_attack_axis))
	var player := source.get_node("AnimationPlayer") as AnimationPlayer
	var motion := player.get_animation(attack)
	var contact := WeaponDirection2D.contact_time(motion, config.directional_attack_event, &"OnAttackHit")
	var aim := WeaponDirection2D.new()
	aim.bind(weapon, visual, config.directional_attack_grip)
	aim.vertical_offset = config.directional_attack_vertical_offset
	config.free()
	assert(contact >= 0.0, "方向攻击缺少命中或释放事件")
	player.play(attack)
	player.seek(contact, true, true)
	var local_axis := weapon.global_transform.affine_inverse().basis_xform(axis.global_transform.x) if axis else Vector2.RIGHT
	aim.register_pose(attack, local_axis)
	return func(phase: float) -> void:
		# 回调在 seek 之后。先还原上帧修正，再重求当前源姿态，避免把上一帧写回本帧。
		if aim.applied:
			aim.restore()
			player.seek(motion.length * phase, true, true)
		aim.apply(direction, attack)
