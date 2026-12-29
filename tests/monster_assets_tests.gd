extends SceneTree
## 两包的预制体名由包内原缩略图索引。自制变体不会混入源资源计数。
const PREVIEWS := "res://assets/enemy_monsters/previews"
const CLIPS: Array[StringName] = [&"Idle", &"Walk", &"Attack", &"Hit", &"Dead"]
var errors: int = 0
var checked: int = 0
var scenes: int = 0
var clips: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checked += 1
	if not ok:
		errors += 1
		push_error(reason)

func _run() -> void:
	for file: String in DirAccess.get_files_at(PREVIEWS):
		if file.ends_with(".png"):
			_check_scene(file.get_basename())
	_check(scenes == 100 and clips == 500, "两套原包应有 100 个场景、每款 5 个源动作")
	print("Enemy Monster · %d 场景 / %d 动作 / %d 项检查，%d 项失败" % [scenes, clips, checked, errors])
	quit(1 if errors else 0)

func _check_scene(id: String) -> void:
	var scene := load("res://scenes/monsters/%s.tscn" % id) as PackedScene
	_check(scene != null, id + " 缺失场景")
	if scene == null:
		return
	var unit := scene.instantiate() as Node2D
	root.add_child(unit)
	var player := unit.get_node("AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_check(unit.position.is_zero_approx() and unit.has_node("Shadow"), id + " 缺少原点或脚点")
	_check(player.has_animation(&"RESET") and player.autoplay == "Idle", id + " 默认状态错误")
	for part: Sprite2D in unit.find_children("*", "Sprite2D", true, false):
		_check(part.texture != null and part.texture.get_width() > 0, id + " 缺失分件 " + part.name)
	for action: StringName in CLIPS:
		var anim := player.get_animation(action)
		_check(anim != null and anim.length > 0 and anim.loop_mode == Animation.LOOP_LINEAR, id + " 动作异常 " + action)
		if not anim:
			continue
		if action == &"Attack":
			var contact: float = anim.get_meta(&"contact_time", -1.0)
			_check(contact >= 0.0 and contact < anim.length, id + " 缺少出手时刻")
		for index: int in anim.get_track_count():
			var path := anim.track_get_path(index)
			_check(unit.has_node(NodePath(path.get_concatenated_names())), id + " 无法绑定 " + str(path))
			if path.get_subname(0) == &"rotation":
				_check(anim.track_get_key_value(index, 0) is float, id + " 旋转轨道类型错误")
		player.play(action)
		player.seek(0.0, true)
		for frame: int in roundi(anim.length * 60.0):
			player.advance(1.0 / 60.0)
		clips += 1
	if id == "Goby_Mad":
		_check_goby(unit, player)
	if id == "Slime_Green":
		_check(is_equal_approx(player.get_animation(&"Attack").length, 35.0 / 60.0), "史莱姆的攻击时长")
		_check(is_equal_approx(player.get_animation(&"Attack").get_meta(&"contact_time"), 0.1), "史莱姆的攻击触点")
	if id == "Lizard_Fire":
		var fire := unit.get_node("Lizard_bone/Roll/Pelvis_bone/Body_bone/Fire_bone/Fire_01") as Sprite2D
		player.play(&"Idle")
		for i: int in 3:
			player.seek((5.0 * i + 1.0) / 60.0, true)
			_check(fire.texture.resource_path.ends_with("Fire_0%d.png" % (i+1)), "火蜥蜴原生换图轨道")
	unit.free()
	scenes += 1

func _check_goby(unit: Node2D, player: AnimationPlayer) -> void:
	var arm := unit.get_node("Goby_bone/Arm_bone") as Node2D
	var mouth := unit.get_node("Goby_bone/Body_bone/Mouth_bone/Mouth") as Sprite2D
	var bite := mouth.get_parent().get_node("Attack") as Sprite2D
	var attack := player.get_animation(&"Attack")
	_check(is_equal_approx(attack.length, 0.75), "大嘴怪的攻击时长")
	_check(is_equal_approx(attack.get_meta(&"contact_time"), 0.25), "大嘴怪的攻击触点")
	player.play(&"Attack")
	player.seek(10.0 / 60.0, true)
	_check(is_equal_approx(arm.rotation, deg_to_rad(25.008)), "预备姿势的前肢角度")
	_check(mouth.visible and not bite.visible, "出手前口型")
	player.seek(0.25, true)
	_check(bite.visible and not mouth.visible, "出手时口型")
	player.seek(20.0 / 60.0, true)
	_check(is_equal_approx(arm.rotation, deg_to_rad(-22.135)), "出手姿势的前肢角度")
	player.play(&"Idle")
	player.seek(0.0, true)
	_check(mouth.visible and not bite.visible, "从攻击中途转回待机，口型必须还原")
