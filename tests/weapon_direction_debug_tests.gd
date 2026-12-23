extends "res://tools/character_preview/export.gd"
## 真实组件锚点的只读接口与导出；诊断数据不参与角色绘制或相机包围盒。

const DEBUG_PROBES: Array[float] = [13.7, 61.2, 89.5, 90.0, 92.7, 137.3, 221.4, 269.1, 270.0, 317.8]
var _checked_debug_frames: int = 0
var _debug_error: float = 0.0
var _debug_fixtures: Array[Dictionary] = []

func _run() -> void:
    _output = OS.get_environment("TEMP").path_join("forest-weapon-direction-debug-tests")
    DirAccess.make_dir_recursive_absolute(_output.path_join("textures"))
    _manifest = {"textures": {}}
    _test_snapshot()
    _test_native_debug()
    _test_hero_debug()
    _write_json(_output.path_join("fixtures.json"), {"fixtures": _debug_fixtures})
    if not _failed:
        print("Weapon direction debug tests passed: %d real source/continuous anchor frames; read-only snapshots, transformed parents, nonzero grips, both pivot modes, mounted stance offsets, native mirrors and hero non-cardinal targets; max error=%f" % [_checked_debug_frames, _debug_error])
    quit(1 if _failed else 0)

func _capture(_node: Node2D, _reference: Node2D, _include_outfit: bool = false, _target: TrainingDummy = null) -> Array[Dictionary]:
    # 这里只测独立锚点；原绘制模型已有continuous_direction_model_tests覆盖。
    _capture_depths.clear()
    _model_draws.clear()
    return []

func _test_snapshot() -> void:
    _assert_debug(is_zero_approx(0.000009) and not is_zero_approx(0.000011), "Godot实际is_zero_approx边界与dummy方向阈值不一致")
    var reference: Node2D = Node2D.new()
    var frame: Node2D = Node2D.new()
    var parent: Node2D = Node2D.new()
    var weapon: Node2D = Node2D.new()
    reference.name = "Reference"
    frame.name = "Frame"
    parent.name = "Parent"
    weapon.name = "Weapon"
    root.add_child(reference)
    reference.add_child(frame)
    frame.add_child(parent)
    parent.add_child(weapon)
    reference.position = Vector2(230.0, 77.0)
    reference.rotation = 0.27
    frame.position = Vector2(11.0, -8.0)
    frame.rotation = -0.18
    parent.position = Vector2(5.0, 7.0)
    parent.rotation = 0.21
    var local_grip: Vector2 = Vector2(-4.0, 7.0)
    var helper: WeaponDirection2D = WeaponDirection2D.new()
    _assert_debug(helper.debug_snapshot(reference).is_empty(), "未绑定组件伪造锚点")
    for reflection: float in [-1.0, 1.0]:
        parent.scale = Vector2(reflection * 0.7, 0.7)
        weapon.transform = Transform2D(0.13, Vector2(-30.0, -5.0))
        helper.bind(weapon, frame, local_grip)
        helper.register_pose(&"attack")
        helper.vertical_offset = Vector2(2.0, -8.0)
        for follow: bool in [false, true]:
            helper.follow_native_grip = follow
            for degrees: float in DEBUG_PROBES:
                var native: Transform2D = Transform2D(0.38, Vector2(-14.0, -12.0))
                weapon.transform = native
                var source: Dictionary = helper.debug_snapshot(reference)
                _assert_debug(source.binding.weapon == "Frame/Parent/Weapon" and source.binding.parent == "Frame/Parent" and source.binding.frame == "Frame", "锚点路径未以实际绘制reference为基准")
                _assert_debug(source.binding.localGrip == [local_grip.x, local_grip.y] and source.binding.verticalOffset == [2.0, -8.0], "绑定配置不是实际组件值")
                _assert_point(source.frame.nativeGrip, reference.to_local(parent.to_global(native * local_grip)), "source握点")
                var heading: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
                helper.apply(heading, &"attack")
                var expected_pivot: Vector2 = native * local_grip if follow else helper.rest_grip
                var stance_y: float = frame.global_transform.affine_inverse().basis_xform(heading).normalized().y
                var offset_world: Vector2 = frame.global_transform.basis_xform(helper.vertical_offset) * stance_y * stance_y
                var before: Transform2D = weapon.transform
                var before_applied: bool = helper.applied
                var snapshot: Dictionary = helper.debug_snapshot(reference)
                _assert_debug(snapshot == helper.debug_snapshot(reference) and weapon.transform == before and helper.applied == before_applied, "debug getter修改了变换或求值状态")
                _assert_point(snapshot.frame.parent, reference.to_local(parent.global_position), "parent坐标")
                _assert_point(snapshot.frame.pivot, reference.to_local(parent.to_global(expected_pivot)), "实际旋转中心")
                _assert_point(snapshot.frame.mountedPivot, reference.to_local(parent.to_global(expected_pivot) + offset_world), "stance补偿后转轴")
                _assert_point(snapshot.frame.nativeGrip, reference.to_local(parent.to_global(native * local_grip)), "原生握点")
                _assert_point(snapshot.frame.grip, reference.to_local(weapon.to_global(local_grip)), "最终握点")
                _assert_point(snapshot.frame.weaponOrigin, reference.to_local(weapon.global_position), "武器根")
                helper.restore()
                _assert_debug(weapon.transform.is_equal_approx(native), "debug破坏了restore")
                var restored: Dictionary = helper.debug_snapshot(reference)
                _assert_debug(restored.frame.grip == restored.frame.nativeGrip and restored.frame.pivot == restored.frame.mountedPivot, "restore后锚点仍残留方向/stance")
    reference.free()

func _test_native_debug() -> void:
    for identity: String in ["shield_guard", "spears", "archers", "raiders", "training_dummy"]:
        var stats: TroopStats = null if identity == "training_dummy" else load("res://data/%s.tres" % identity) as TroopStats
        var packed: PackedScene = load("res://scenes/units/training_dummy.tscn") as PackedScene if stats == null else stats.visual_scene
        var actor: Node2D = packed.instantiate() as Node2D
        root.add_child(actor)
        _disable_automatic(actor)
        if actor is LegionSoldier:
            var regiment: LegionRegiment = LegionRegiment.new()
            regiment.stats = stats
            regiment.initial_count = 1
            (actor as LegionSoldier).initialize(regiment, Vector2.ZERO, 0)
        var native_player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer
        for clip: StringName in native_player.get_animation_list():
            if not actor.call("supports_attack_direction", clip):
                continue
            var source: Dictionary = _native_debug_frames(actor, clip, Vector2.ZERO)
            var player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer
            var animation: Animation = player.get_animation(clip)
            _reset_bounds()
            var before_bounds: Rect2 = _bounds
            var directions: Dictionary = _sample_aimed_attacks(actor, clip, animation.length, false)
            _assert_debug(_bounds == before_bounds and not _has_bounds, "锚点采集改变镜头bounds")
            var debug: Dictionary = _build_direction_debug(source, directions)
            if debug.has("error"):
                _fail(identity + " " + String(clip) + " " + String(debug.error))
                continue
            var fixture: Dictionary = {"id": identity + "/" + String(clip), "debug": debug, "tests": []}
            var threshold: float = 0.13 if actor is LegionSoldier else 0.00001
            _assert_debug(is_equal_approx(debug.continuous.facingThreshold, threshold), "方向锚点镜像阈值未匹配真实入口：" + identity)
            for degrees: float in DEBUG_PROBES:
                for previous: int in [-1, 1]:
                    var heading: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
                    var actual: Dictionary = _native_debug_frames(actor, clip, heading, previous)
                    var turns: bool = absf(heading.x) > threshold if actor is LegionSoldier else not is_zero_approx(heading.x)
                    var facing: int = int(signf(heading.x)) if turns else previous
                    _compare_debug(debug, actual, degrees, facing, fixture, previous)
            _test_export_payload(source, identity)
            _debug_fixtures.append(fixture)
        actor.free()

func _native_debug_frames(actor: Node2D, clip: StringName, direction: Vector2, previous: int = 1) -> Dictionary:
    actor.call("restore_attack_direction")
    var player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer
    var soldier: LegionSoldier = actor as LegionSoldier
    if soldier != null:
        soldier._play_native(clip)
    else:
        player.play(&"RESET")
        player.advance(0.0)
        player.play(clip)
        player.advance(0.0)
    var visual: Node2D = actor.get_node("Visual") as Node2D
    var target: LegionSoldier = LegionSoldier.new()
    if soldier != null:
        soldier.attack_target = target
        soldier.attack_time = 1.0
    target.position = actor.position + direction.normalized() * 100.0
    var result: Dictionary = {}
    for index: int in _samples(player.current_animation_length, false):
        actor.call("restore_attack_direction")
        visual.scale = Vector2(previous * 0.6, 0.6)
        player.seek(minf(index * DT, player.current_animation_length - 0.00001), true)
        if not direction.is_zero_approx():
            if soldier != null:
                soldier.step_visual(0.0)
            else:
                if not is_zero_approx(direction.x):
                    visual.scale.x = absf(visual.scale.x) * signf(direction.x)
                actor.call("apply_attack_direction", direction)
        _append_direction_debug(result, actor.get("_weapon_direction") as WeaponDirection2D, actor)
    actor.call("restore_attack_direction")
    if soldier != null:
        soldier.attack_target = null
        soldier.attack_time = 0.0
    target.free()
    return result

func _test_hero_debug() -> void:
    var ruby: PackedScene = load("res://tools/character_preview/fixtures/ruby_rose.tscn") as PackedScene
    for action: String in ["sweep", "attack_old", "attack_new", "ex_shot", "rifle_shot"]:
        var packed: PackedScene = TRIAL if action == "sweep" else ruby
        var source: Dictionary = _sample_hero_pose(action, packed).directionDebug
        var variants: Dictionary = {}
        for key: String in ATTACK_DIRECTIONS:
            variants[key] = _sample_hero_pose(action, packed, ATTACK_DIRECTIONS[key]).directionDebug
        var directions: Dictionary = {"mode": "sampled", "_debugVariants": variants,
            "mirrorWithTarget": action == "sweep", "facingThreshold": 1.0 / 120.0 if action == "sweep" else 0.0}
        var debug: Dictionary = _build_direction_debug(source, directions)
        if debug.has("error"):
            _fail(action + " " + String(debug.error))
            continue
        var corrupt: Dictionary = directions.duplicate(true)
        corrupt._debugVariants.down_left.frames[0].grip[0] += 1.0
        _assert_debug(_build_direction_debug(source, corrupt).has("error"), "未参与拟合的八向锚点缺少实际比对")
        var missing: Dictionary = source.duplicate(true)
        missing.frames[0].erase("nativeGrip")
        _assert_debug(_build_direction_debug(missing, directions).has("error"), "缺少真实握点的源数据被接受")
        var fixture: Dictionary = {"id": action, "debug": debug, "tests": []}
        for degrees: float in DEBUG_PROBES:
            var heading: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
            var actual: Dictionary = _sample_hero_pose(action, packed, heading).directionDebug
            var facing: int = -1 if action == "sweep" and heading.x < -1.0 / 120.0 else 1
            _compare_debug(debug, actual, degrees, facing, fixture, 1)
        _debug_fixtures.append(fixture)
    var unsupported: Dictionary = _sample_hero_pose("whirlwind", TRIAL)
    _assert_debug(unsupported.directionDebug.is_empty(), "未接入的动作伪造方向锚点")

func _compare_debug(debug: Dictionary, actual: Dictionary, degrees: float, facing: int, fixture: Dictionary, previous: int) -> void:
    _assert_debug(actual.frames.size() == debug.frames.size(), "锚点帧数与源动作不符")
    for index: int in actual.frames.size():
        var predicted: Dictionary = _evaluate_direction_debug(debug.continuous, index, deg_to_rad(degrees), facing)
        var error: float = _direction_debug_error(actual.frames[index], predicted)
        _debug_error = maxf(_debug_error, error)
        _assert_debug(error <= DirectionModel.TOLERANCE, "非45度锚点与真实组件不符：%s %.1f 帧%d %f" % [fixture.id, degrees, index, error])
        _checked_debug_frames += 1
        if index in [0, 9, 24, 27, 28, 49, 60, 98, 130]:
            fixture.tests.append({"degrees": degrees, "index": index, "previousFacing": previous,
                "expectedFacing": facing, "expected": actual.frames[index]})

func _test_export_payload(source: Dictionary, identity: String) -> void:
    var frames: Array[Dictionary] = []
    for frame: Dictionary in source.frames:
        frames.append({"draws": [{"type": "source-test", "transform": [1, 0, 0, 1, 3, 4]}]})
    _bounds = Rect2(-3.0, -4.0, 6.0, 8.0)
    _has_bounds = true
    var before: Array[Dictionary] = frames.duplicate(true)
    var metadata: Dictionary = _save_clip(identity, "debug-test", "test", 1.0, false, frames, "test", [], {}, source)
    var file_name: String = metadata.url.get_file().uri_decode()
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_output.path_join("clips").path_join(identity).path_join(file_name)))
    var serialized_frames: Array = JSON.parse_string(JSON.stringify(before))
    var serialized_points: Array = JSON.parse_string(JSON.stringify(source.frames))
    var serialized_bounds: Array = JSON.parse_string("[-3,-4,3,4]")
    _assert_debug(data.frames == serialized_frames and frames == before and data.bounds == serialized_bounds, "调试数据改变原draws/frames/bounds")
    _assert_debug(data.directionDebug.frames == serialized_points and not data.directionDebug.has("continuous"), "source动作调试锚点未如实保存")

func _assert_point(actual: Array, expected: Vector2, message: String) -> void:
    _assert_debug(Vector2(actual[0], actual[1]).distance_to(expected) < 0.0001, message)

func _assert_debug(condition: bool, message: String) -> void:
    if not condition and not _failed:
        _fail(message)
