extends SceneTree
## 实际原长枪分件：原动画加方向变换，不改枪长、身体或命中时钟。

const SPEARS: TroopStats = preload("res://data/spears.tres")
const GUARDS: TroopStats = preload("res://data/shield_guard.tres")
const DT: float = 1.0 / 60.0
var _failed: bool = false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var soldier: LegionSoldier = _create(SPEARS)
    var reference: LegionSoldier = _create(SPEARS)
    var unbound: TroopStats = GUARDS.duplicate() as TroopStats
    unbound.visual_scene = load("res://scenes/units/character_3.tscn") as PackedScene
    var guard: LegionSoldier = _create(unbound)
    var weapon: Sprite2D = soldier.directional_attack_weapon as Sprite2D
    var raw: Sprite2D = reference.directional_attack_weapon as Sprite2D
    var target: LegionSoldier = LegionSoldier.new()
    var directions: Array[Vector2] = [Vector2.RIGHT, Vector2(1, -1), Vector2.UP,
        Vector2(-1, -1), Vector2.LEFT, Vector2(-1, 1), Vector2.DOWN, Vector2(1, 1), Vector2(0.31, -0.87)]
    var samples: int = 0
    for clip_name: StringName in [&"Attack", &"Jump Attack"]:
        _check(soldier.supports_attack_direction(clip_name), "长枪方向配置缺失")
        var contact: float = _contact_time(reference.animation.get_animation(clip_name))
        for direction: Vector2 in directions:
            for facing: float in [-0.6, 0.6]:
                soldier.restore_attack_direction()
                soldier._play_native(clip_name)
                reference._play_native(clip_name)
                soldier.visual.scale.x = facing
                reference.visual.scale.x = facing
                var animation: Animation = soldier.animation.get_animation(clip_name)
                for tick: int in range(int(roundf(animation.length / DT)) + 1):
                    var time: float = minf(float(tick) * DT, animation.length - 0.00001)
                    soldier.restore_attack_direction()
                    soldier.animation.seek(time, true)
                    reference.animation.seek(time, true)
                    var body: Transform2D = (soldier.get_node("Visual/Body") as Node2D).transform
                    var hand: Transform2D = (weapon.get_parent() as Node2D).transform
                    var native_pose: Transform2D = weapon.transform
                    soldier.apply_attack_direction(direction)
                    var aimed: Transform2D = weapon.transform
                    _check(is_equal_approx(aimed.x.length(), native_pose.x.length())
                        and is_equal_approx(aimed.y.length(), native_pose.y.length()), "瞄准改变枪长/比例")
                    _check(weapon.texture == raw.texture, "方向攻击换了原枪贴图")
                    _check((soldier.get_node("Visual/Body") as Node2D).transform.is_equal_approx(body), "瞄准旋转或移动身体")
                    _check((weapon.get_parent() as Node2D).transform.is_equal_approx(hand), "瞄准改变原手部节点")
                    var anchor: Vector2 = soldier._directional_rest_grip
                    var mount_offset: Vector2 = _expected_mount_offset(soldier, direction)
                    _check(is_equal_approx((aimed.origin - mount_offset).distance_to(anchor), native_pose.origin.distance_to(anchor)),
                        "去除纵向架枪补偿后没有围绕原持握枢轴")
                    # 从真实前后姿态量回稳定Visual坐标，不能跟随HandRight准备动作旋转。
                    var configured_offset: Vector2 = soldier.directional_attack_vertical_offset
                    soldier.directional_attack_vertical_offset = Vector2.ZERO
                    soldier.apply_attack_direction(direction)
                    var offset_parent: Vector2 = aimed.origin - weapon.position
                    var parent_world: Transform2D = (weapon.get_parent() as Node2D).global_transform
                    var measured_offset: Vector2 = soldier.visual.global_transform.affine_inverse().basis_xform(parent_world.basis_xform(offset_parent))
                    # 此循环的Visual仅等比缩放/左右镜像，因此世界方向y²即稳定架枪权重。
                    var expected_offset: Vector2 = configured_offset * direction.normalized().y * direction.normalized().y
                    _check(measured_offset.is_equal_approx(expected_offset),
                        "纵向补偿被原手部动画转动带偏：%s tick%d" % [clip_name, tick])
                    if is_zero_approx(direction.y):
                        # 包括Jump Attack 0.15秒HandRight转动：世界水平全段不得误加纵向补偿。
                        _check(weapon.transform.is_equal_approx(aimed),
                            "水平相位被HandRight动画误加纵向补偿：%s tick%d" % [clip_name, tick])
                    soldier.directional_attack_vertical_offset = configured_offset
                    soldier.apply_attack_direction(direction)
                    soldier.apply_attack_direction(direction)
                    _check(weapon.transform.is_equal_approx(aimed), "同一相位重复瞄准发生累积")
                    soldier.restore_attack_direction()
                    _check(weapon.transform.is_equal_approx(raw.transform), "撤销瞄准没有恢复原曲线")
                    samples += 1
                soldier.animation.seek(contact, true)
                soldier.apply_attack_direction(direction)
                _check(weapon.global_transform.x.normalized().dot(direction.normalized()) > 0.99999,
                    "命中帧枪尖没有对准目标：%s %s" % [clip_name, direction])
                # 任意反向seek回相同源相位仍得到同一真实枪姿。
                var contact_pose: Transform2D = weapon.transform
                soldier.restore_attack_direction()
                soldier.animation.seek(0.0, true)
                soldier.apply_attack_direction(Vector2.DOWN)
                soldier.restore_attack_direction()
                soldier.animation.seek(contact, true)
                soldier.apply_attack_direction(direction)
                _check(weapon.transform.is_equal_approx(contact_pose), "反向seek累积了位移/旋转")
        # 正式begin_attack/step_battle链在命中时钟使用同一瞄准方法。
        soldier.restore_attack_direction()
        soldier.visual.scale = Vector2(0.6, 0.6)
        target.position = soldier.position + Vector2(-71, -119)
        soldier.attack_time = 0.0
        soldier.begin_attack(target, 15.0, false, clip_name == &"Jump Attack")
        soldier.step_battle(contact)
        _check(weapon.global_transform.x.normalized().dot(soldier.position.direction_to(target.position)) > 0.99999,
            "正式战斗未调用同一方向表现")
        soldier.cancel_attack()
        _check(not soldier._directional_applied, "取消攻击残留附加方向")
        soldier.apply_attack_direction(Vector2.UP)
        soldier._play_native(&"Idle")
        reference._play_native(&"Idle")
        _check(weapon.transform.is_equal_approx(raw.transform), "切回原Idle后枪姿未还原")
    _check_vertical_mount(soldier)
    # 未绑定的其它兵种连同武器都保持原动画，不增加共享动作副作用。
    guard._play_native(&"Attack")
    var guard_sword: Node2D = guard.get_node("Visual/HandRight/Sword") as Node2D
    var guard_pose: Transform2D = guard_sword.transform
    guard.apply_attack_direction(Vector2.UP)
    _check(not guard.supports_attack_direction(&"Attack") and guard_sword.transform.is_equal_approx(guard_pose),
        "长枪方向适配影响其它兵种")
    # API接受世界方向，父级旋转/缩放不应让枪轴对错坐标系。
    var transformed_parent: Node2D = Node2D.new()
    root.add_child(transformed_parent)
    transformed_parent.rotation = 0.71
    transformed_parent.scale = Vector2(1.4, 0.8)
    soldier.reparent(transformed_parent, false)
    soldier.restore_attack_direction()
    soldier._play_native(&"Attack")
    soldier.animation.seek(_contact_time(soldier.animation.get_animation(&"Attack")), true)
    soldier.apply_attack_direction(Vector2(-0.39, 0.77))
    _check(weapon.global_transform.x.normalized().dot(Vector2(-0.39, 0.77).normalized()) > 0.99999,
        "父级旋转/非均匀缩放导致世界瞄准方向失真")
    soldier.restore_attack_direction()
    soldier.reparent(root, false)
    transformed_parent.free()
    # 目标独立释放后，下一帧恢复原动画，不访问已释放对象。
    soldier.attack_time = 0.0
    soldier.begin_attack(target, 15.0, false)
    target.free()
    soldier.step_battle(DT)
    _check(not soldier._directional_applied, "失效目标仍保留方向修正")
    soldier.cancel_attack()
    soldier.free()
    reference.free()
    guard.free()
    if not _failed:
        print("Spear direction tests passed: %d source samples, 8 directions plus arbitrary vector, both body facings, contact aim, original grip/length/curves, symmetric vertical mount/continuous diagonal blend/unchanged horizontal, reversible seek, runtime/cancel/Idle, other troop and freed target" % samples)
    quit(1 if _failed else 0)

func _check_vertical_mount(soldier: LegionSoldier) -> void:
    var weapon: Sprite2D = soldier.directional_attack_weapon as Sprite2D
    var configured_offset: Vector2 = soldier.directional_attack_vertical_offset
    _check(not configured_offset.is_zero_approx(), "正式长枪未绑定纵向架枪补偿")
    for clip_name: StringName in [&"Attack", &"Jump Attack"]:
        soldier._play_native(clip_name)
        soldier.visual.scale = Vector2(0.6, 0.6)
        soldier.animation.seek(_contact_time(soldier.animation.get_animation(clip_name)), true)
        var native: Transform2D = weapon.transform
        var up: Transform2D
        var down: Transform2D
        for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
            soldier.directional_attack_vertical_offset = Vector2.ZERO
            soldier.apply_attack_direction(direction)
            var unshifted: Transform2D = weapon.transform
            soldier.directional_attack_vertical_offset = configured_offset
            soldier.apply_attack_direction(direction)
            var shifted: Transform2D = weapon.transform
            if is_zero_approx(direction.y):
                _check(shifted.is_equal_approx(unshifted), "纵向架枪补偿改变了水平原方向结果")
            else:
                _check((shifted.origin - unshifted.origin).is_equal_approx(_expected_mount_offset(soldier, direction)),
                    "上下架枪没有使用相同的作者偏移")
                _check(shifted.x.is_equal_approx(unshifted.x) and shifted.y.is_equal_approx(unshifted.y),
                    "架枪补偿改变了枪长/方向")
            if direction == Vector2.UP:
                up = shifted
            elif direction == Vector2.DOWN:
                down = shifted
        var mount: Vector2 = soldier._directional_rest_grip + configured_offset
        # 原透明图有效轮廓在上下相反旋转后应围绕同一新架枪中心对称。
        var used: Rect2i = weapon.texture.get_image().get_used_rect()
        var rect: Rect2 = Rect2(Vector2(used.position) + weapon.get_rect().position, Vector2(used.size))
        var up_extent: Vector2 = _vertical_extent(up, rect)
        var down_extent: Vector2 = _vertical_extent(down, rect)
        _check(is_equal_approx(up_extent.x + down_extent.y, 2.0 * mount.y)
            and is_equal_approx(up_extent.y + down_extent.x, 2.0 * mount.y), "上下枪轮廓没有围绕新架枪中心对称")
        var previous_offset: Vector2 = Vector2.ZERO
        for degree: int in range(361):
            var direction: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(degree)))
            soldier.directional_attack_vertical_offset = Vector2.ZERO
            soldier.apply_attack_direction(direction)
            var unshifted: Vector2 = weapon.position
            soldier.directional_attack_vertical_offset = configured_offset
            soldier.apply_attack_direction(direction)
            var offset: Vector2 = weapon.position - unshifted
            if degree > 0:
                _check(offset.distance_to(previous_offset) < configured_offset.length() * 0.018,
                    "架枪补偿在相邻角度发生跳变")
            previous_offset = offset
        _check(previous_offset.length() < 0.0001, "完整一周后水平补偿未归零")
        soldier.restore_attack_direction()
        _check(weapon.transform.is_equal_approx(native), "架枪补偿在反复应用/恢复后改变原曲线")
    soldier.directional_attack_vertical_offset = configured_offset

func _expected_mount_offset(soldier: LegionSoldier, direction: Vector2) -> Vector2:
    var stance: Transform2D = soldier.visual.global_transform
    var local_direction: Vector2 = stance.affine_inverse().basis_xform(direction).normalized()
    var world_offset: Vector2 = stance.basis_xform(soldier.directional_attack_vertical_offset) * local_direction.y * local_direction.y
    return (soldier.directional_attack_weapon.get_parent() as Node2D).global_transform.affine_inverse().basis_xform(world_offset)

func _vertical_extent(transform: Transform2D, rectangle: Rect2) -> Vector2:
    var low: float = INF
    var high: float = -INF
    for point: Vector2 in [rectangle.position, Vector2(rectangle.end.x, rectangle.position.y),
            rectangle.end, Vector2(rectangle.position.x, rectangle.end.y)]:
        var y: float = (transform * point).y
        low = minf(low, y)
        high = maxf(high, y)
    return Vector2(low, high)

func _create(stats: TroopStats) -> LegionSoldier:
    var soldier: LegionSoldier = stats.visual_scene.instantiate() as LegionSoldier
    root.add_child(soldier)
    var regiment: LegionRegiment = LegionRegiment.new()
    regiment.stats = stats
    regiment.initial_count = 1
    soldier.initialize(regiment, Vector2.ZERO, 0)
    return soldier

func _contact_time(clip: Animation) -> float:
    for track: int in clip.get_track_count():
        if clip.track_get_type(track) != Animation.TYPE_METHOD:
            continue
        for key: int in clip.track_get_key_count(track):
            var event: Dictionary = clip.track_get_key_value(track, key)
            var args: Array = event.get("args", [])
            if not args.is_empty() and String(args[0]) == "OnAttackHit":
                return clip.track_get_key_time(track, key)
    _check(false, "原动画缺少实际命中相位")
    return 0.0

func _check(condition: bool, message: String) -> void:
    if not condition:
        _failed = true
        push_error(message)
