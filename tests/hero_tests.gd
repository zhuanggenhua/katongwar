extends SceneTree
## 验证双招的正式输入、木桩计数与受击表现。

const TRIAL: PackedScene = preload("res://scenes/greatsword_trial.tscn")
const STOCK_UNIT: PackedScene = preload("res://scenes/units/character_3.tscn")
const NATIVE_ANIMATIONS: AnimationLibrary = preload("res://assets/character_maker/animations/native_library.tres")
const REACTIONS: AnimationLibrary = preload("res://data/animations/humanoid_reactions.tres")

func _initialize() -> void:
    _run.call_deferred()

func _run() -> void:
    var trial: Node2D = TRIAL.instantiate()
    root.add_child(trial)
    current_scene = trial
    await process_frame
    assert(trial._targets.size() == 1, "正式试斩默认只显示一个假人")
    var preview_target: TrainingDummy = trial._targets[0]
    _verify_authored_hit(preview_target)
    _verify_original_walk(trial)
    assert(preview_target.visual.scale.x < 0.0, "右侧假人须面对左侧玩家")
    trial.hero.reset_at(trial.START + Vector2(150, 0))
    trial._physics_process(1.0 / 60.0)
    assert(preview_target.visual.scale.x > 0.0, "玩家绕到另一边时假人仍须面对玩家")
    trial.hero.reset_at(trial.START)
    trial._physics_process(1.0 / 60.0)
    assert(preview_target.visual.scale.x < 0.0, "玩家返回后恢复朝向，原比例不变")
    _press_q()
    await process_frame
    trial._physics_process(trial.hero.SPIN_DURATION + 0.4)
    assert(trial.last_hits == 1, "单假人旋风试斩只命中该假人一次")
    assert(preview_target.visual.scale.x < 0.0, "原受击复位后仍须面向玩家")
    # 范围、误击与重复命中用专属多目标夹具，不改变正式展示配置。
    trial.target_offsets = PackedVector2Array([Vector2(73, -30), Vector2(82, 1),
        Vector2(73, 33), Vector2(150, 11), Vector2(-72, -6), Vector2(0, -65), Vector2(0, 60)])
    trial._reset_drill()
    var hero: GreatswordHero = trial.hero
    var rig: Node2D = hero.bone_sweep
    var body: Sprite2D = rig.get_node("Skeleton2D/Hips/Chest/Body")
    var stock_body: Sprite2D = hero.source_body as Sprite2D
    assert(body.texture == stock_body.texture and body.self_modulate.is_equal_approx(stock_body.self_modulate), "英雄复用原身体与肤色")
    var clothes: Sprite2D = rig.get_node("Skeleton2D/Hips/Chest/Clothes")
    assert(clothes.texture != null and clothes.texture != body.texture, "独立衣物槽承担服装配色")
    var helmet: Sprite2D = rig.get_node("Skeleton2D/Hips/Chest/Head/Helmet")
    var stock_helmet: Sprite2D = hero.rig.get_node("Visual/Body/Head/Helmet")
    assert(helmet.position.is_equal_approx(stock_helmet.position) and helmet.texture == null, "头盔槽沿用原挂点，默认不装备")
    assert(rig.find_children("*", "Polygon2D", true, false).is_empty(), "英雄骨架不绘制额外的肢体多边形")
    var sword_texture: Texture2D = rig.blade.texture
    var sword_length: float = rig.blade.to_global(Vector2(72, 0)).distance_to(rig.blade.global_position)
    var expected_duration: float = hero.SPIN_DURATION
    for facing_left: bool in [false, true]:
        for index: int in range(102):
            var seconds: float = float(index) * expected_duration / 101.0
            hero._regiment.facing = Vector2.LEFT if facing_left else Vector2.RIGHT
            hero._spin_elapsed = seconds
            hero._update_sweep_visual()
            var length: float = rig.blade.to_global(Vector2(72, 0)).distance_to(rig.blade.global_position)
            assert(is_equal_approx(length, sword_length), "旋风斩不得改变剑长")
            assert(rig.blade.texture == sword_texture, "旋风斩不得更换剑身贴图")
            assert(is_equal_approx(absf(rig.head.scale.x), 1.0) and is_equal_approx(rig.head.scale.y, 1.0), "头部镜像须保持原尺寸")
        rig.pose_at(0.49, facing_left)
        assert(rig.chest.scale == Vector2.ONE, "横扫必须清除旋风斩的躯干翻面")
    hero.reset_at(trial.START)
    for offset: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
        var contact: float = hero.whirlwind_contact_phase(offset)
        assert(contact >= hero.SPIN_WINDUP and contact <= hero.SPIN_WINDUP + hero.SPIN_REVOLUTION, "命中必须落在动作有效段")
    assert(trial._targets.size() == 7, "训练场必须生成六近一远的木桩")
    var distant: TrainingDummy = trial._targets[3]
    assert(distant.position.distance_to(hero.position) > 105.0, "远木桩必须在两招范围外")
    _verify_target_rig(distant)
    for attempt: int in range(2):
        _press_q()
        await process_frame
        await physics_frame
        await process_frame
        assert(hero._spin_elapsed >= 0.0, "Q 必须从正式输入入口启动动作")
        var maximum_hits: int = 0
        for frame: int in range(130):
            await physics_frame
            await process_frame
            maximum_hits = maxi(maximum_hits, trial.last_hits)
            if hero._spin_elapsed < 0.0:
                break
        assert(hero._spin_elapsed < 0.0, "旋风斩必须回到待机并允许再次释放")
        assert(maximum_hits == 6, "范围内六个木桩各命中一次")
        assert(is_equal_approx(trial.last_damage, 6.0 * trial.BLADE_DAMAGE), "面板统计每次造成的实际木桩伤害")
        for target: TrainingDummy in trial._targets:
            var expected_hits: int = 0 if target == distant else attempt + 1
            assert(target.hits == expected_hits, "重复施放只能令每个近木桩累加一次")
            assert(is_equal_approx(target.total_damage, float(expected_hits) * trial.BLADE_DAMAGE), "木桩应累加传入的实际伤害")
        assert(not distant.impact.visible, "远木桩不得播放木屑")
        assert(rig.chest.scale == Vector2.ONE, "待机必须恢复同一套服装的朝向")
    _verify_shared_hit_response(trial)
    trial.set_physics_process(false)
    _press_key(KEY_R)
    await process_frame
    _assert_reset(trial)
    _press_q()
    await process_frame
    trial._physics_process(expected_duration + 0.4)
    assert(trial.last_hits == 6, "单步跨过结束点仍须结清全部目标")
    for target: TrainingDummy in trial._targets:
        if target == trial._targets[3]:
            assert(target.hits == 0 and not target.impact.visible, "远木桩不得累计伤害或播放木屑")
        else:
            assert(target.hits == 1 and target.impact.visible, "补步命中的木桩仍必须显示首帧")
            assert(is_zero_approx(target.hit_elapsed) and target.impact.frame == 0, "大步长不得快进本步产生的新木屑")
    assert(trial._pending_hits.is_empty(), "结束后不得遗留上一技能的命中队列")
    assert(not hero._is_attacking(), "结束帧必须释放输入锁")
    trial._physics_process(1.0 / 60.0)
    assert(hero._spin_elapsed < 0.0, "下一物理步必须清除已结束动作")
    _press_key(KEY_R)
    await process_frame
    _assert_reset(trial)
    await _verify_sweep(trial, Vector2.RIGHT, 3)
    _press_key(KEY_R)
    await process_frame
    _assert_reset(trial)
    await _verify_sweep(trial, Vector2.LEFT, 1)

    _press_key(KEY_R)
    await process_frame
    _press_key(KEY_TAB)
    await process_frame
    _click_toward(trial, Vector2.RIGHT)
    await process_frame
    trial._physics_process(0.45)
    assert(trial.last_hits == 0, "慢放时同样需到达横扫命中相位才播放木屑")
    var first_hit: TrainingDummy
    for frame: int in range(160):
        trial._physics_process(1.0 / 60.0)
        for target: TrainingDummy in trial._targets:
            if target.impact.visible:
                first_hit = target
                break
        if first_hit != null:
            break
    assert(first_hit != null, "首次实际命中时应播放木屑")
    assert(first_hit.impact.frame == 0 and is_zero_approx(first_hit.hit_elapsed), "命中反馈必须从首帧开始")
    var planted: Vector2 = first_hit.position
    var shadow: Sprite2D = first_hit.get_node("Visual/Shadow")
    var shadow_position: Vector2 = shadow.global_position
    var body_pose: Transform2D = first_hit.body.transform
    var head_pose: Transform2D = first_hit.head.transform
    assert(first_hit.animation.current_animation == &"reactions/Hit", "命中必须实际播放新作Hit，不能截取Stun冒充")
    _assert_target_textures(first_hit)
    trial._physics_process(0.12)
    assert(is_equal_approx(first_hit.hit_elapsed, 0.042) and first_hit.impact.frame == 0, "木屑使用同一个慢放时钟")
    assert(is_equal_approx(first_hit.animation.current_animation_position, 0.042), "原受击动作使用同一个慢放时钟")
    assert(not first_hit.body.transform.is_equal_approx(body_pose), "原受击动作须驱动躯干局部变换")
    assert(not first_hit.head.transform.is_equal_approx(head_pose), "原受击动作须驱动头部自己的局部变换")
    trial._physics_process(0.03)
    assert(first_hit.impact.frame == 1, "慢放后仍应进入第二张木屑分帧")
    assert(first_hit.position == planted and shadow.global_position.is_equal_approx(shadow_position), "受击时脚点与阴影保持原位")
    trial._physics_process((0.17 - first_hit.hit_elapsed) / 0.35)
    assert(first_hit.impact.visible and first_hit.impact.frame == 3, "0.18 秒草屑结束前应播放末帧")
    trial._physics_process(0.02 / 0.35)
    assert(not first_hit.impact.visible and first_hit.animation.current_animation == LegionSoldier.HIT_REACTION_CLIP, "草屑消散后短受击尚未结束")
    var authored_hit: Animation = REACTIONS.get_animation(&"Hit")
    assert(authored_hit != NATIVE_ANIMATIONS.get_animation(&"Stun") and authored_hit.loop_mode == Animation.LOOP_NONE, "新Hit为独立非循环Animation，Stun保留原资源")
    var head_angle_track: int = authored_hit.find_track(^"Visual/Body/Head:rotation", Animation.TYPE_VALUE)
    assert(head_angle_track >= 0, "新Hit含独立头部关节轨道")
    var tail: float = first_hit.hit_reaction.length - 0.01
    trial._physics_process((tail - first_hit.hit_elapsed) / 0.35)
    assert(first_hit.animation.current_animation == LegionSoldier.HIT_REACTION_CLIP and is_equal_approx(first_hit.animation.current_animation_position, tail), "共用短受击结束前仍推进原轨道")
    assert(is_equal_approx(first_hit.head.rotation, authored_hit.value_track_interpolate(head_angle_track, tail)), "实际命中须使用项目新Hit曲线")
    trial._physics_process(0.8)
    assert(first_hit.animation.current_animation == &"Idle" and is_equal_approx(first_hit.animation.current_animation_position, 0.27), "跨过短受击窗口的剩余时间应进入原 Idle，不播两秒眩晕")
    assert(not trial._targets[3].impact.visible, "慢放过程中范围外木桩不得产生反馈")
    _press_key(KEY_TAB)
    _press_key(KEY_R)
    await process_frame
    _assert_reset(trial)
    # 完全挥空仍有武器刀光，但不得制造目标命中或木屑。
    hero.reset_at(trial.START + Vector2(0.0, -220.0))
    _click_toward(trial, Vector2.RIGHT)
    await process_frame
    var air_trail_seen: bool = false
    for frame: int in range(90):
        trial._physics_process(1.0 / 60.0)
        air_trail_seen = air_trail_seen or hero.blade_trail.front.mesh != null or hero.blade_trail.rear.mesh != null
    assert(air_trail_seen and trial.last_hits == 0, "挥空应有真实剑刃刀光且零命中")
    _press_key(KEY_Q)
    await process_frame
    for frame: int in range(90):
        trial._physics_process(1.0 / 60.0)
    for target: TrainingDummy in trial._targets:
        assert(target.hits == 0 and not target.impact.visible, "完全挥空时两招均不得制造木桩反馈")
    assert(hero.blade_trail.front.mesh == null and hero.blade_trail.rear.mesh == null, "收招后刀光必须消散")
    _press_key(KEY_R)
    await process_frame
    _assert_reset(trial)
    print("Hero tests passed: single default dummy faces player; shared short-hit and recovery; multi-target fixture, original rig, live sweep/Q/Tab/R input, mirrored poses, repeat damage, distant dummy, synced impact and frame-stall cleanup")
    quit()

func _verify_authored_hit(target: TrainingDummy) -> void:
    var head_texture: Texture2D = target.head.texture
    var sword: Sprite2D = target.get_node("Visual/HandRight/Sword") as Sprite2D
    var sword_texture: Texture2D = sword.texture
    var shadow: Sprite2D = target.get_node("Visual/Shadow") as Sprite2D
    for side: float in [-1.0, 1.0]:
        target.face_toward(target.position + Vector2(side * 100.0, 0))
        target.animation.play(&"RESET")
        target.animation.advance(0.0)
        target.animation.play(LegionSoldier.HIT_REACTION_CLIP)
        var support: Vector2 = target.body.to_global(Vector2(0, 24))
        var shadow_position: Vector2 = shadow.global_position
        var sword_width: float = sword.to_global(Vector2(120, 0)).distance_to(sword.global_position)
        for frame: int in range(19):
            target.animation.seek(float(frame) * target.hit_reaction.length / 18.0, true)
            assert(target.body.to_global(Vector2(0, 24)).distance_to(support) < 0.08, "新Hit下沿支点不得随躯干平移，左右朝向相同")
            assert(shadow.global_position.is_equal_approx(shadow_position), "受力时原阴影固定")
            assert(target.head.texture == head_texture and sword.texture == sword_texture, "Hit不得改形象或换装备贴图")
            assert(is_equal_approx(sword.to_global(Vector2(120, 0)).distance_to(sword.global_position), sword_width), "Hit全程不得改变剑长")
        assert(target.body.position.is_equal_approx(Vector2(0.6000102, -17.59999)) and is_zero_approx(target.head.rotation), "独立Hit末帧必须归还原姿势")
    target.animation.play(&"RESET")
    target.animation.advance(0.0)
    target.animation.play(&"Idle")
    target.animation.advance(0.0)
    target.face_toward(target.position + Vector2.LEFT * 100.0)

func _verify_original_walk(trial: Node2D) -> void:
    var hero: GreatswordHero = trial.hero
    var bone_rig = hero.bone_sweep
    for key: Key in [KEY_D, KEY_A]:
        var movement: InputEventKey = InputEventKey.new()
        movement.device = 99
        movement.physical_keycode = key
        movement.pressed = true
        trial._unhandled_input(movement)
        var start: Vector2 = hero.position
        for sample: int in range(12):
            trial._physics_process(1.0 / 60.0)
            assert(hero.rig.animation.current_animation == &"Walk", "持续移动必须播放原Walk")
            assert((bone_rig.hips.transform * bone_rig.chest.transform).is_equal_approx(hero.source_body.transform), "英雄躯干继承原Walk的完整变换")
            assert(bone_rig.head.transform.is_equal_approx(hero.source_head.transform), "英雄头部继承原Walk的完整变换")
        assert(hero.position.distance_to(start) > 5.0, "正式试斩移动需要实际改变位置")
        movement.pressed = false
        trial._unhandled_input(movement)
    hero.reset_at(trial.START)
    assert(hero.rig.animation.current_animation == &"Idle", "重置后应回原待机")

func _verify_shared_hit_response(trial: Node2D) -> void:
    var target: TrainingDummy = trial._targets[0]
    var native: LegionSoldier = STOCK_UNIT.instantiate()
    trial.actors.add_child(native)
    var regiment: LegionRegiment = LegionRegiment.new()
    regiment.stats = load("res://data/shield_guard.tres")
    regiment.initial_count = 1
    regiment.facing = Vector2.RIGHT
    native.initialize(regiment, target.position + Vector2(0, 150), 0)
    native.receive_hit(1.0, native.position + Vector2.LEFT * 100.0)
    target.receive_hit(1.0, target.position + Vector2.LEFT * 100.0)
    for delta: float in [0.04, 0.06, 0.1]:
        native.step_battle(delta)
        target.step_visual(delta)
        assert(target.animation.current_animation == native.animation.current_animation, "假人与正式兵受击须使用同一动作")
        for path: NodePath in [^"Visual/Body", ^"Visual/Body/Head", ^"Visual/HandRight"]:
            var actual: Node2D = target.get_node(path)
            var expected: Node2D = native.get_node(path)
            assert(actual.transform.is_equal_approx(expected.transform), "同时间点的原部件受击姿势必须一致：%s" % path)
    native.step_battle(0.15)
    target.step_visual(0.15)
    assert(target.animation.current_animation == &"Idle" and native.animation.current_animation == &"Idle", "Hit结束后两者都回待机，不播放Stun")
    target.receive_hit(1.0, target.position + Vector2.LEFT * 100.0)
    target.step_visual(0.07)
    target.receive_hit(1.0, target.position + Vector2.LEFT * 100.0)
    assert(is_zero_approx(target.hit_elapsed) and is_zero_approx(target.animation.current_animation_position) and target.impact.frame == 0, "短受击内重复命中仍从反馈首帧重播")
    target.step_visual(0.75)
    assert(target.animation.current_animation == &"Idle" and not target.impact.visible, "跨帧结束短受击后须回待机并清理草屑")
    native.free()

func _verify_target_rig(target: TrainingDummy) -> void:
    var scene: PackedScene = load(target.scene_file_path)
    var base: SceneState = scene.get_state().get_base_scene_state()
    while base != null and base.get_path() != STOCK_UNIT.resource_path:
        base = base.get_base_scene_state()
    assert(base != null and base.get_path() == STOCK_UNIT.resource_path, "训练假人须继承实际士兵原场景")
    assert(target.animation.get_animation_library(&"") == NATIVE_ANIMATIONS, "训练假人须共享原动作资源")
    assert(target.animation.get_animation_library(&"reactions") == REACTIONS and target.hit_reaction == REACTIONS.get_animation(&"Hit"), "假人与原兵共享一份新Hit资源，时长不另写")
    assert(target.animation.current_animation == &"Idle", "初始状态使用原 Idle")
    var visual: Node2D = target.get_node("Visual")
    assert(Vector2(absf(visual.scale.x), visual.scale.y).is_equal_approx(Vector2(0.6, 0.6)), "面向玩家的镜像不得改变原角色显示比例")
    assert(target.get_child_count() == 3 and visual.find_children("*", "Bone2D", true, false).is_empty(), "继承的原分件只额外添加 Impact")
    _assert_target_textures(target)

func _assert_target_textures(target: TrainingDummy) -> void:
    var wrap: Sprite2D = target.get_node("Visual/Body/Chest")
    assert(target.body.texture.resource_path.ends_with("/mannequin_body_straw_v22.png") and target.body.texture.get_size() == Vector2(44, 48), "稻草躯干使用原身体槽位")
    assert(target.head.texture.resource_path.ends_with("/mannequin_head_straw_v22.png") and target.head.texture.get_size() == Vector2(67, 52), "稻草头部使用原槽位尺寸")
    assert(wrap.texture == null, "稻草身体本身承担外观，保留空的胸衣节点供原动画使用")
    var eye: Sprite2D = target.get_node("Visual/Body/Head/Eye")
    assert(eye.texture != null and eye.texture.resource_path.ends_with("/mannequin_eye_straw_v22.png") and eye.texture.get_size() == Vector2(55, 32), "眼睛沿用原分件画布")
    assert(eye.position.is_equal_approx(Vector2(13.5, 5.5)) and eye.visible, "眼睛沿用原配装挂点并参与待机和受击")
    var shield: Sprite2D = target.get_node("Visual/HandLeft/Shield")
    var sword: Sprite2D = target.get_node("Visual/HandRight/Sword")
    assert(shield.texture != null and shield.texture.resource_path.ends_with("/mannequin_shield_straw_v7.png") and shield.texture.get_size() == Vector2(52, 58), "木板盾沿用原盾牌槽位和画布")
    assert(sword.texture != null and sword.texture.resource_path.ends_with("/mannequin_sword_straw_v8.png") and sword.texture.get_size() == Vector2(120, 61), "木剑分件沿用原剑槽位和画布")
    var shadow: Sprite2D = target.get_node("Visual/Shadow")
    assert(shadow.texture != null and shadow.texture.resource_path.begins_with("res://assets/character_maker/atlas/"), "复用原角色阴影")
    var textured: Array[Sprite2D] = [target.body, target.head, eye, shield, sword, shadow, target.impact]
    for part: Sprite2D in target.find_children("*", "Sprite2D", true, false):
        if part.texture != null:
            assert(textured.has(part), "不用的原件必须清空，受击和重置也不能出现：%s" % part.name)

func _verify_sweep(trial: Node2D, direction: Vector2, expected_hits: int) -> void:
    _click_toward(trial, direction)
    await process_frame
    var lit_targets: Array[TrainingDummy] = []
    for frame: int in range(76):
        trial._physics_process(1.0 / 60.0)
        for target: TrainingDummy in trial._targets:
            if target.impact.visible and not lit_targets.has(target):
                lit_targets.append(target)
    assert(trial.last_hits == expected_hits, "横扫 %s 应命中 %d 个近木桩，实测 %d" % [direction, expected_hits, trial.last_hits])
    assert(lit_targets.size() == expected_hits, "木屑只应出现在本次实际命中目标上")
    assert(trial.last_damage == float(expected_hits) * trial.BLADE_DAMAGE, "横扫面板须列出本次实际伤害")
    var rear: TrainingDummy = trial._targets[4]
    assert(rear.hits == (1 if direction.x < 0.0 else 0), "背后木桩只在朝左横扫时受击")
    assert(trial._targets[3].hits == 0 and not trial._targets[3].impact.visible, "范围外木桩不得受击")
    for target: TrainingDummy in lit_targets:
        assert(target.hits == 1 and target.total_damage == trial.BLADE_DAMAGE, "同一场横扫不得重复击中木桩")

func _assert_reset(trial: Node2D) -> void:
    assert(trial.last_hits == 0 and is_zero_approx(trial.last_damage), "重置应清除本次命中和伤害")
    assert(trial.hero.blade_trail.front.mesh == null and trial.hero.blade_trail.rear.mesh == null, "重置应清空旧刀光")
    for target: TrainingDummy in trial._targets:
        assert(target.hits == 0 and is_zero_approx(target.total_damage), "重置应清除所有木桩累计值")
        assert(not target.impact.visible and target.animation.current_animation == &"Idle", "重置应回到原待机并清除木屑")
        _assert_target_textures(target)

func _click_toward(trial: Node2D, direction: Vector2) -> void:
    var event: InputEventMouseButton = InputEventMouseButton.new()
    event.device = 99
    event.button_index = MOUSE_BUTTON_LEFT
    var canvas_point: Vector2 = trial.get_canvas_transform() * (trial.hero.position + 100.0 * direction)
    event.position = root.get_final_transform() * canvas_point
    event.global_position = event.position
    event.pressed = true
    Input.parse_input_event(event)

func _press_q() -> void:
    _press_key(KEY_Q)

func _press_key(key: Key) -> void:
    var event: InputEventKey = InputEventKey.new()
    event.device = 99
    event.keycode = key
    event.pressed = true
    Input.parse_input_event(event)
