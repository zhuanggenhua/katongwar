extends "res://tools/character_preview/export.gd"
## 模型与正式角色/武器消费者在非45度角的独立求值比较；所有产物写TEMP。

const PROBES: Array[float] = [13.7, 61.2, 89.5, 92.7, 137.3, 179.7, 221.4, 269.1, 317.8]
var _verified_frames: int = 0
var _worst_error: float = 0.0
var _selected_capture: bool = false
var _capture_tick: int = 0
var _vertex_models: int = 0

func _run() -> void:
    _output = OS.get_environment("TEMP").path_join("forest-continuous-direction-tests")
    DirAccess.make_dir_recursive_absolute(_output.path_join("textures"))
    _manifest = {"textures": {}}
    _load_outfit_templates()
    _test_native()
    _test_heroes()
    if not _failed:
        print("Continuous direction model tests passed: %d actual captured frames; non-cardinal angles, native both facings, real grips/rotated hand, hero and Ruby weapon roots, actual trail vertices and muzzle flash; max numeric error=%f, vertex models=%d" % [_verified_frames, _worst_error, _vertex_models])
    quit(1 if _failed else 0)

func _capture(node: Node2D, reference: Node2D, include_outfit: bool = false, target: TrainingDummy = null) -> Array[Dictionary]:
    if _selected_capture:
        var selected: bool = _capture_tick in [0, 9, 24, 27, 28, 32, 49, 60, 98, 130]
        _capture_tick += 1
        if not selected:
            _capture_depths.clear()
            _model_draws.clear()
            return []
    return super._capture(node, reference, include_outfit, target)

func _test_native() -> void:
    for identity: String in ["shield_guard", "spears", "archers", "raiders"]:
        var stats: TroopStats = load("res://data/%s.tres" % identity) as TroopStats
        var actor: LegionSoldier = stats.visual_scene.instantiate() as LegionSoldier
        root.add_child(actor)
        _disable_automatic(actor)
        var regiment: LegionRegiment = LegionRegiment.new()
        regiment.stats = stats
        actor.initialize(regiment, Vector2.ZERO, 0)
        var target: LegionSoldier = LegionSoldier.new()
        for clip: StringName in [&"Attack", &"Jump Attack"]:
            if not actor.supports_attack_direction(clip):
                continue
            var ticks: Array[int] = [0, 9, 24, 49, 60]
            var variants: Dictionary = {}
            for key: String in DirectionModel.KEYS:
                variants[key] = {"frames": _native_frames(actor, target, clip, ticks, ATTACK_DIRECTIONS[key], 1)}
            var model: Dictionary = DirectionModel.build(variants, true)
            if model.has("error"):
                _fail(identity + ": " + String(model.error))
                continue
            model["facingThreshold"] = 0.13
            var fixture_tests: Array[Dictionary] = []
            for degrees: float in PROBES:
                var direction: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
                for initial: int in [1, -1]:
                    var actual: Array[Dictionary] = _native_frames(actor, target, clip, ticks, direction, initial)
                    var facing: int = int(signf(direction.x)) if absf(direction.x) > 0.13 else initial
                    _compare_sequence(variants.right.frames, model, actual, deg_to_rad(degrees), facing, "%s/%s %.1f initial%d" % [identity, clip, degrees, initial])
                    for index: int in actual.size():
                        fixture_tests.append({"degrees": degrees, "index": index, "previousFacing": initial, "expectedFrame": actual[index], "expectedFacing": facing})
            for key: String in ATTACK_DIRECTIONS:
                if not variants.has(key):
                    variants[key] = {"frames": _native_frames(actor, target, clip, ticks, ATTACK_DIRECTIONS[key], 1)}
            _write_fixture(identity + "-" + String(clip).replace(" ", "_"), variants, model, fixture_tests)
        actor.restore_attack_direction()
        actor.free()
        target.free()

func _native_frames(actor: LegionSoldier, target: LegionSoldier, clip: StringName,
        ticks: Array[int], direction: Vector2, initial: int) -> Array[Dictionary]:
    var frames: Array[Dictionary] = []
    actor.restore_attack_direction()
    actor._play_native(clip)
    actor.attack_time = 1.0
    actor.attack_target = target
    target.position = actor.position + direction.normalized() * 100.0
    for tick: int in ticks:
        actor.restore_attack_direction()
        actor.visual.scale = Vector2(0.6 * initial, 0.6)
        actor.animation.seek(minf(tick / 60.0, actor.animation.current_animation_length - 0.00001), true)
        actor.step_visual(0.0)
        _capture_model = true
        _capture(actor, actor)
        frames.append({"draws": _model_draws.duplicate()})
        _capture_model = false
    actor.restore_attack_direction()
    return frames

func _test_heroes() -> void:
    var ruby: PackedScene = load("res://tools/character_preview/fixtures/ruby_rose.tscn") as PackedScene
    _selected_capture = true
    for action: String in ["sweep", "attack_old", "attack_new", "ex_shot", "rifle_shot"]:
        var packed: PackedScene = TRIAL if action == "sweep" else ruby
        var variants: Dictionary = {}
        var legacy: Dictionary = {}
        for key: String in DirectionModel.KEYS:
            _capture_tick = 0
            variants[key] = _sample_hero_pose(action, packed, ATTACK_DIRECTIONS[key])
            legacy[key] = {"frames": variants[key].frames, "bounds": _bounds_array(variants[key].bounds)}
            variants[key].frames = variants[key].modelFrames
        var mirror: bool = action == "sweep"
        var model: Dictionary = DirectionModel.build(variants, mirror)
        if model.has("error"):
            _fail(action + ": " + String(model.error))
            continue
        model["facingThreshold"] = 1.0 / 120.0 if mirror else 0.0
        var fixture_tests: Array[Dictionary] = []
        for frame: Dictionary in model.frames:
            for change: Dictionary in frame.overrides:
                if change.has("vertices"):
                    _vertex_models += 1
            for group: Dictionary in frame.get("dynamicMeshes", []):
                _vertex_models += group.segments.size()
        for degrees: float in PROBES:
            _capture_tick = 0
            var direction: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
            var actual: Dictionary = _sample_hero_pose(action, packed, direction)
            var facing: int = -1 if mirror and direction.x < -1.0 / 120.0 else 1
            _compare_sequence(variants.right.frames, model, actual.modelFrames, deg_to_rad(degrees), facing, "%s %.1f" % [action, degrees])
            _append_fixture_tests(fixture_tests, degrees, actual.modelFrames, facing)
        if action == "sweep":
            var crossing: float = _split_crossing(model)
            if not is_finite(crossing):
                _fail("测试未找到实际刀光跨层角度")
            else:
                for degrees: float in [crossing - 0.01, crossing + 0.01]:
                    _capture_tick = 0
                    var direction: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
                    var actual: Dictionary = _sample_hero_pose(action, packed, direction)
                    var facing: int = -1 if direction.x < -1.0 / 120.0 else 1
                    _compare_sequence(variants.right.frames, model, actual.modelFrames, deg_to_rad(degrees), facing, "sweep crossing %.5f" % degrees)
                    _append_fixture_tests(fixture_tests, degrees, actual.modelFrames, facing)
                print("Trail crossing actual probes: %.6f +/-0.01 degrees" % crossing)
        for key: String in ATTACK_DIRECTIONS:
            if not legacy.has(key):
                _capture_tick = 0
                var posed: Dictionary = _sample_hero_pose(action, packed, ATTACK_DIRECTIONS[key])
                legacy[key] = {"frames": posed.frames, "bounds": _bounds_array(posed.bounds)}
        _write_fixture(action, legacy, model, fixture_tests)
    _selected_capture = false
    if _vertex_models == 0:
        _fail("连续模型未覆盖真实刀光顶点变化")

func _append_fixture_tests(tests: Array[Dictionary], degrees: float, actual: Array, facing: int) -> void:
    for index: int in actual.size():
        if not actual[index].draws.is_empty():
            tests.append({"degrees": degrees, "index": index, "previousFacing": 1, "expectedFrame": actual[index], "expectedFacing": facing})

func _write_fixture(label: String, variants: Dictionary, model: Dictionary, tests: Array[Dictionary]) -> void:
    for variant: Dictionary in variants.values():
        if not variant.has("bounds"):
            variant["bounds"] = model.bounds
        var packed: Dictionary = _share_mesh_geometries(variant.frames)
        variant.frames = packed.frames
        if not packed.meshGeometries.is_empty():
            variant["meshGeometries"] = packed.meshGeometries
    var expected_frames: Array[Dictionary] = []
    for item: Dictionary in tests:
        expected_frames.append(item.expectedFrame)
    var expected: Dictionary = _share_mesh_geometries(expected_frames)
    for index: int in tests.size():
        tests[index].expectedFrame = expected.frames[index]
    var clip: Dictionary = {"id": label, "fps": 60, "duration": 1.0, "loop": false, "bounds": model.bounds,
        "frames": variants.right.frames, "attackDirections": {"mode": "sampled", "bounds": model.bounds,
            "variants": variants, "continuous": model}}
    _write_json(_output.path_join(label + "-js-fixture.json"), {"clip": clip, "tests": tests,
        "expectedMeshGeometries": expected.meshGeometries})

func _split_crossing(model: Dictionary) -> float:
    for frame: Dictionary in model.frames:
        for group: Dictionary in frame.get("dynamicMeshes", []):
            for segment: Dictionary in group.segments:
                var previous: float = _split_value(segment, group.cutoff, 0.0)
                for degree: int in range(1, 91):
                    var current: float = _split_value(segment, group.cutoff, deg_to_rad(float(degree)))
                    if previous * current < 0.0:
                        var low: float = deg_to_rad(float(degree - 1))
                        var high: float = deg_to_rad(float(degree))
                        var low_value: float = previous
                        for iteration: int in 32:
                            var middle: float = (low + high) * 0.5
                            var middle_value: float = _split_value(segment, group.cutoff, middle)
                            if low_value * middle_value <= 0.0:
                                high = middle
                            else:
                                low = middle
                                low_value = middle_value
                        return rad_to_deg((low + high) * 0.5)
                    previous = current
    return NAN

func _split_value(segment: Dictionary, cutoff: float, radians: float) -> float:
    var vertices: Array = DirectionModel.evaluate_array(segment.vertices, radians)
    return (vertices[5] + vertices[7]) * 0.5 - cutoff

func _compare_sequence(base: Array, model: Dictionary, actual: Array, radians: float, facing: int, label: String) -> void:
    for index: int in base.size():
        if base[index].draws.is_empty():
            continue
        var predicted: Dictionary = DirectionModel.evaluate_frame(base[index], model, index, radians, facing)
        var error: float = DirectionModel.compare_frames(actual[index], predicted)
        _worst_error = maxf(_worst_error, error)
        if error > DirectionModel.TOLERANCE:
            if not FileAccess.file_exists(_output.path_join("first-mismatch.json")):
                _write_json(_output.path_join("first-mismatch.json"), {"label": label, "frame": index, "actual": actual[index], "predicted": predicted})
            _fail("连续模型与真实求值不符：%s frame%d error=%f" % [label, index, error])
            return
        _verified_frames += 1
