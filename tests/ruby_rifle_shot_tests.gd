extends SceneTree
## 收镰枪态独立连发：全段保持真实折叠机构，三个开火时刻与原段对齐。

const ACTOR: PackedScene = preload("res://tools/character_preview/fixtures/ruby_rose.tscn")
const WEAPON: PackedScene = preload("res://scenes/units/ruby_weapon_transform.tscn")
var _failed: bool = false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var actor: Node = ACTOR.instantiate()
    var folded: RubyWeaponTransform = WEAPON.instantiate() as RubyWeaponTransform
    root.add_child(actor)
    root.add_child(folded)
    folded.sample(folded.duration())
    var hero: Node2D = actor.get_node("Actors/Hero") as Node2D
    var shot: RubyScytheShot = hero.get_node("RubyRifleShot") as RubyScytheShot
    var flash: RubyMuzzleFlash = hero.get_node("MuzzleFlash") as RubyMuzzleFlash
    var original_root: Transform2D = hero.transform
    var hips: Node2D = shot.skeleton.get_node("Hips") as Node2D
    var sword: Node2D = shot.skeleton.get_node("Sword") as Node2D
    var original_hips: Transform2D = hips.transform
    var original_sword: Transform2D = sword.transform
    var parts: Dictionary[String, Transform2D] = {}
    var expected_mechanism: Node2D = folded.get_node("Pose/Mechanism") as Node2D
    _collect(expected_mechanism, expected_mechanism, parts)
    shot.begin_preview()
    _check(is_equal_approx(shot.duration(), 36.0 / 60.0), "闭合射击段必须36tick")
    var times: PackedFloat32Array = shot.shot_times()
    _check(times.size() == 3, "步枪应三连发")
    for i: int in mini(times.size(), 3):
        _check(is_equal_approx(times[i], float([4, 12, 20][i]) / 60.0), "三连发相对时序错误")
    var mechanism: Node2D = shot.weapon.get_node("Pose/Mechanism") as Node2D
    var flash_count: int = 0
    for tick: int in range(37):
        var time: float = float(tick) / 60.0
        shot.sample(time)
        var muzzle: Transform2D = shot.muzzle_transform()
        flash.sample(time, times, muzzle)
        _check(hero.transform.is_equal_approx(original_root), "步枪连发移动了角色根")
        for path: String in parts:
            var part: Node2D = mechanism.get_node(NodePath(path)) as Node2D
            _check(part.transform.is_equal_approx(parts[path]), "射击中改变折叠机构：" + path)
        _check(shot.weapon.edge_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == folded.edge_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
            "枪托形变未保持原收镰末态")
        var expected: bool = tick >= 4 and tick < 28
        _check(flash.visible == expected, "闪光时序错误 @ %d" % tick)
        if flash.visible:
            flash_count += 1
            _check(muzzle.x.x > 0.95, "枪口未朝前")
            _check(flash.global_position.is_equal_approx(muzzle.origin), "枪口闪光脱离出口")
    _check(flash_count == 24, "三次闪光应各8tick")
    shot.sample(12.0 / 60.0)
    var first_seek: Transform2D = sword.transform
    var first_muzzle: Transform2D = shot.muzzle_transform()
    shot.sample(0.0)
    shot.sample(12.0 / 60.0)
    _check(sword.transform.is_equal_approx(first_seek) and shot.muzzle_transform().is_equal_approx(first_muzzle), "反向采样累积旋转/位移")
    shot.end_preview()
    _check(hips.transform.is_equal_approx(original_hips) and sword.transform.is_equal_approx(original_sword), "退出枪态未恢复原骨骼")
    actor.free()
    folded.free()
    if not _failed:
        print("Ruby rifle tests passed: 36-tick closed segment, three shots, 24 flash ticks, original folded mechanism/stock mesh, actual muzzle, repeated seek, exit reset")
    quit(1 if _failed else 0)

func _collect(base: Node2D, node: Node, result: Dictionary[String, Transform2D]) -> void:
    if node is Node2D:
        result[String(base.get_path_to(node))] = (node as Node2D).transform
    for child: Node in node.get_children():
        _collect(base, child, result)

func _check(condition: bool, message: String) -> void:
    if not condition:
        _failed = true
        push_error(message)
