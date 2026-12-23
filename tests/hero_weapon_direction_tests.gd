extends SceneTree
## 共用方向组件在可见英雄武器根上的接线；不旋转身体或改单个机械零件。

const TRIAL: PackedScene = preload("res://scenes/greatsword_trial.tscn")
const RUBY: PackedScene = preload("res://tools/character_preview/fixtures/ruby_rose.tscn")
const DIRECTIONS: Array[Vector2] = [Vector2.RIGHT, Vector2(1,-1), Vector2.UP,
    Vector2(-1,-1), Vector2.LEFT, Vector2(-1,1), Vector2.DOWN, Vector2(1,1)]
const DT: float = 1.0 / 60.0
var _failed: bool = false
var _samples: int = 0

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _test_current_grip()
    _test_greatsword()
    _test_ruby_attacks()
    _test_ruby_shots()
    _test_trial_direction_order()
    if not _failed:
        print("Hero weapon direction tests passed: %d source samples; current native grips preserved, shared Node2D weapon roots, eight directions and mirrored skeletons, unchanged ZERO/RIGHT sweep curves and bodies, reversible seek, native full-turn spin, actual muzzle/flash and rigid mechanism" % _samples)
    quit(1 if _failed else 0)

func _new_actor(packed: PackedScene) -> Node2D:
    var actor: Node2D = packed.instantiate() as Node2D
    root.add_child(actor)
    _disable_automatic(actor)
    return actor

func _disable_automatic(node: Node) -> void:
    node.set_process(false)
    node.set_physics_process(false)
    if node is AnimationPlayer:
        (node as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for child: Node in node.get_children():
        _disable_automatic(child)

func _test_current_grip() -> void:
    var frame: Node2D = Node2D.new()
    var weapon: Node2D = Node2D.new()
    root.add_child(frame)
    frame.add_child(weapon)
    var helper: WeaponDirection2D = WeaponDirection2D.new()
    _check(not helper.follow_native_grip, "共用组件默认改变了普通兵刺出轨迹")
    var grip: Vector2 = Vector2(-13.5, 4.25)
    helper.bind(weapon, frame, grip)
    helper.register_pose(&"attack")
    helper.follow_native_grip = true
    for reflection: float in [-1.0, 1.0]:
        frame.scale = Vector2(reflection * 0.6, 0.6)
        for tick: int in range(31):
            var native: Transform2D = Transform2D(tick * 0.017, Vector2(tick * 0.8, -tick * 0.13))
            for degrees: float in [0.0, 13.7, 61.2, 90.0, 137.3, 180.0, 221.4, 270.0, 317.8]:
                weapon.transform = native
                var native_grip: Vector2 = weapon.to_global(grip)
                helper.apply(Vector2.from_angle(deg_to_rad(degrees)), &"attack")
                _check(weapon.to_global(grip).distance_to(native_grip) < 0.00002, "非零局部握点没有保留当前源位置")
                helper.restore()
                _check(weapon.transform.is_equal_approx(native), "当前握点定向未可逆恢复原姿态")
                helper.apply(Vector2.ZERO, &"attack")
                _check(weapon.transform.is_equal_approx(native), "当前握点模式改变ZERO源姿态")
    frame.free()

func _test_greatsword() -> void:
    var actor: Node2D = _new_actor(TRIAL)
    var reference: Node2D = _new_actor(TRIAL)
    var hero: GreatswordHero = actor.get_node("Actors/Hero") as GreatswordHero
    var raw: GreatswordHero = reference.get_node("Actors/Hero") as GreatswordHero
    var field: LegionBattlefield = actor.get_node("Battlefield") as LegionBattlefield
    _check(hero.supports_attack_direction(&"sweep"), "大剑未绑定共用定向")
    _check(not hero.supports_attack_direction(&"whirlwind"), "旋风被错误声明为单方向攻击")
    hero.swing_toward(Vector2.RIGHT * 100.0)
    hero.attack_direction = Vector2.UP
    hero.rig.animation.seek(0.44, true)
    hero._update_sweep_visual()
    var repeated_pose: Transform2D = hero.bone_sweep.sword.transform
    for repeat: int in range(1000):
        hero._update_sweep_visual()
    _check(hero.bone_sweep.sword.transform.is_equal_approx(repeated_pose), "大剑同相位1000次重复定向累计漂移")
    for direction: Vector2 in DIRECTIONS:
        for facing: Vector2 in [Vector2.RIGHT, Vector2.LEFT]:
            hero.reset_at(Vector2.ZERO)
            raw.reset_at(Vector2.ZERO)
            hero.attack_direction = direction
            raw.attack_direction = Vector2.ZERO
            hero.swing_toward(facing * 100.0)
            raw.swing_toward(facing * 100.0)
            hero.attack_direction = direction
            raw.attack_direction = Vector2.ZERO
            for tick: int in range(int(roundf(hero.sweep_animation.length / DT)) + 1):
                var time: float = minf(tick * DT, hero.sweep_animation.length - 0.00001)
                hero.rig.animation.seek(time, true)
                raw.rig.animation.seek(time, true)
                hero._update_sweep_visual()
                raw._update_sweep_visual()
                _check_body(hero.bone_sweep.skeleton, raw.bone_sweep.skeleton)
                var pose: Transform2D = hero.bone_sweep.sword.transform
                _check(pose.origin.is_equal_approx(raw.bone_sweep.sword.position), "大剑定向偏离原身体当前握点")
                _check_scales(pose, raw.bone_sweep.sword.transform)
                hero._update_sweep_visual()
                _check(hero.bone_sweep.sword.transform.is_equal_approx(pose), "大剑重复求值累积方向")
                if (facing == Vector2.RIGHT and direction == Vector2.RIGHT) or (facing == Vector2.LEFT and direction == Vector2.LEFT):
                    _check(pose.is_equal_approx(raw.bone_sweep.sword.transform), "源正面方向改变大剑原轨迹")
                _samples += 1
            hero.attack_direction = Vector2.ZERO
            hero.rig.animation.seek(0.44, true)
            raw.rig.animation.seek(0.44, true)
            hero._update_sweep_visual()
            raw._update_sweep_visual()
            _check(hero.bone_sweep.sword.transform.is_equal_approx(raw.bone_sweep.sword.transform), "大剑ZERO没有恢复原轨迹")
    # 正式step在采集刀光前完成武器定向，刀光的刃点来自当前实际武器。
    hero.reset_at(Vector2.ZERO)
    hero.swing_toward(Vector2.UP * 100.0)
    _check(hero.attack_direction.is_equal_approx(Vector2.UP), "正式横扫入口没有使用完整目标方向")
    hero.step(Vector2.ZERO, 0.44, field)
    var edge: PackedVector2Array = hero.bone_sweep.blade_edge_world()
    _check(not hero.blade_trail._inside.is_empty(), "定向横扫未采集刀光")
    if not hero.blade_trail._inside.is_empty():
        _check(hero.blade_trail._inside[-1].is_equal_approx(edge[0]) and hero.blade_trail._outside[-1].is_equal_approx(edge[1]), "刀光没有跟随定向后的实际剑刃")
    var emitted_direction: Array[Vector2] = []
    hero.sweep_contact.connect(func(_origin: Vector2, facing: Vector2) -> void: emitted_direction.append(facing))
    hero._on_strike_ready(null)
    _check(emitted_direction.size() == 1 and emitted_direction[0].is_equal_approx(Vector2.UP), "横扫画面方向与接触筛选方向不一致")
    hero.reset_at(Vector2.ZERO)
    _check(hero.attack_direction.is_zero_approx(), "重置没有清除上轮方向")
    raw.reset_at(Vector2.ZERO)
    hero.attack_direction = Vector2.UP
    hero.begin_whirlwind()
    raw.begin_whirlwind()
    for tick: int in range(75):
        hero.step(Vector2.ZERO, DT, field)
        raw.step(Vector2.ZERO, DT, field)
        _check(hero.bone_sweep.sword.transform.is_equal_approx(raw.bone_sweep.sword.transform), "方向选项锁死旋风原全周转动")
    actor.free()
    reference.free()

func _test_ruby_attacks() -> void:
    var actor: Node2D = _new_actor(RUBY)
    var reference: Node2D = _new_actor(RUBY)
    var attack: RubyScytheAttack = actor.get_node("Actors/Hero/RubyScytheAttack") as RubyScytheAttack
    var raw: RubyScytheAttack = reference.get_node("Actors/Hero/RubyScytheAttack") as RubyScytheAttack
    for clip: StringName in [RubyScytheAttack.CLIP, RubyScytheAttack.DOUBLE_CLIP]:
        for facing: float in [-0.6, 0.6]:
            attack.skeleton.scale = Vector2(facing, 0.6)
            raw.skeleton.scale = attack.skeleton.scale
            for direction: Vector2 in DIRECTIONS:
                attack.attack_direction = direction
                raw.attack_direction = Vector2.ZERO
                attack.begin_preview(clip)
                raw.begin_preview(clip)
                for tick: int in range(int(roundf(attack.duration() / DT)) + 1):
                    var time: float = tick * DT
                    attack.sample(time)
                    raw.sample(time)
                    _check_body(attack.skeleton, raw.skeleton)
                    var pose: Transform2D = attack.holding_bone.transform
                    _check(pose.origin.is_equal_approx(raw.holding_bone.position), "露比普攻定向偏离原身体当前握点")
                    _check_scales(pose, raw.holding_bone.transform)
                    attack.sample(0.0)
                    attack.sample(time)
                    _check(attack.holding_bone.transform.is_equal_approx(pose), "露比普攻反向seek发生漂移")
                    if (facing > 0.0 and direction == Vector2.RIGHT) or (facing < 0.0 and direction == Vector2.LEFT):
                        _check(pose.is_equal_approx(raw.holding_bone.transform), "源正面方向改变露比普攻原轨迹")
                    attack.attack_direction = Vector2.ZERO
                    attack.sample(time)
                    _check(attack.holding_bone.transform.is_equal_approx(raw.holding_bone.transform), "露比普攻ZERO没有恢复原曲线")
                    attack.attack_direction = direction
                    _samples += 1
                attack.end_preview()
                raw.end_preview()
                _check(not attack._weapon_direction.applied, "露比普攻退出残留方向")
    actor.free()
    reference.free()

func _test_ruby_shots() -> void:
    var actor: Node2D = _new_actor(RUBY)
    var reference: Node2D = _new_actor(RUBY)
    for shot_name: String in ["RubyScytheShot", "RubyRifleShot"]:
        var shot: RubyScytheShot = actor.get_node("Actors/Hero/" + shot_name) as RubyScytheShot
        var raw: RubyScytheShot = reference.get_node("Actors/Hero/" + shot_name) as RubyScytheShot
        var flash: RubyMuzzleFlash = actor.get_node("Actors/Hero/MuzzleFlash") as RubyMuzzleFlash
        for facing: float in [-0.6, 0.6]:
            shot.skeleton.scale = Vector2(facing, 0.6)
            raw.skeleton.scale = shot.skeleton.scale
            for direction: Vector2 in DIRECTIONS:
                shot.attack_direction = direction
                raw.attack_direction = Vector2.ZERO
                shot.begin_preview()
                raw.begin_preview()
                var times: PackedFloat32Array = shot.shot_times()
                for tick: int in range(int(roundf(shot.duration() / DT)) + 1):
                    var time: float = tick * DT
                    shot.sample(time)
                    raw.sample(time)
                    _check_body(shot.skeleton, raw.skeleton)
                    _check_mechanism(shot.weapon, raw.weapon)
                    var pose: Transform2D = shot.holding_bone.transform
                    _check(pose.origin.is_equal_approx(raw.holding_bone.position), "露比射击定向偏离原身体当前握点")
                    var muzzle: Transform2D = shot.muzzle_transform()
                    flash.sample(time, times, muzzle)
                    if flash.visible:
                        _check(flash.global_position.is_equal_approx(muzzle.origin), "定向闪光脱离真实枪口")
                    shot.sample(0.0)
                    shot.sample(time)
                    _check(shot.holding_bone.transform.is_equal_approx(pose), "露比射击反向seek漂移")
                    _check(shot.muzzle_transform().is_equal_approx(muzzle), "反向seek枪口漂移")
                    shot.attack_direction = Vector2.ZERO
                    shot.sample(time)
                    _check(shot.holding_bone.transform.is_equal_approx(raw.holding_bone.transform), "露比射击ZERO未恢复原曲线")
                    shot.attack_direction = direction
                    _samples += 1
                shot.sample(times[0])
                _check(shot.muzzle_transform().x.dot(direction.normalized()) > 0.99999, "首发枪管未对准目标方向")
                shot.end_preview()
                raw.end_preview()
                _check(not shot._weapon_direction.applied, "露比射击退出残留方向")
    actor.free()
    reference.free()

func _test_trial_direction_order() -> void:
    var trial: Node2D = _new_actor(TRIAL)
    var hero: GreatswordHero = trial.get_node("Actors/Hero") as GreatswordHero
    trial.call("_add_target", Vector2(35, 0))
    var targets: Array[TrainingDummy] = trial.get("_targets")
    for direction: Vector2 in DIRECTIONS:
        var heading: Vector2 = direction.normalized()
        hero.reset_at(Vector2(383,111))
        hero.swing_toward(hero.global_position + heading * 100.0)
        hero.rig.animation.seek(0.44, true)
        hero._update_sweep_visual()
        var handedness: float = signf(hero.bone_sweep.skeleton.global_transform.determinant())
        var depth: Vector2 = Vector2(-heading.y, heading.x) * handedness
        targets[0].position = hero.position + heading * 40.0 + depth * 6.0
        targets[1].position = hero.position + heading * 40.0 - depth * 6.0
        trial.call("_resolve_sweep", hero.position, heading)
        var pending: Dictionary = trial.get("_pending_hits")
        _check(pending.size() == 2, "定向横扫没有使用实际目标方向筛选")
        if pending.size() == 2:
            _check(float(pending[targets[0]]) < float(pending[targets[1]]), "定向横扫近远接触顺序未随武器轨迹转动")
    trial.free()

func _check_body(skeleton: Skeleton2D, reference: Skeleton2D) -> void:
    for path: String in ["Hips", "Hips/Chest", "Hips/Chest/Head", "Hips/Chest/Cape"]:
        var body: Node2D = skeleton.get_node(path) as Node2D
        var raw: Node2D = reference.get_node(path) as Node2D
        _check(body.transform.is_equal_approx(raw.transform), "武器定向擅自改身体：" + path)

func _check_mechanism(weapon: Node2D, reference: Node2D) -> void:
    _check(weapon.transform.is_equal_approx(reference.transform), "方向旋转了机械子件而非持械骨")
    for child: Node in weapon.get_children():
        if child is Node2D:
            _check_mechanism(child as Node2D, reference.get_node(NodePath(String(child.name))) as Node2D)

func _check_scales(pose: Transform2D, reference: Transform2D) -> void:
    _check(is_equal_approx(pose.x.length(), reference.x.length()) and is_equal_approx(pose.y.length(), reference.y.length()), "方向改变武器长度或比例")

func _check(condition: bool, message: String) -> void:
    if not condition:
        if _failed:
            return
        _failed = true
        push_error(message)
