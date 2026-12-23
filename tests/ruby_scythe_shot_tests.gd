extends SceneTree
## 实际试装场景：四次源事件、枪口空间、反向采样与退出恢复。

const ACTOR: PackedScene = preload("res://tools/character_preview/fixtures/ruby_rose.tscn")
var _failed: bool = false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var actor: Node = ACTOR.instantiate()
    root.add_child(actor)
    var hero: Node2D = actor.get_node("Actors/Hero") as Node2D
    var shot: RubyScytheShot = hero.get_node("RubyScytheShot") as RubyScytheShot
    var flash: RubyMuzzleFlash = hero.get_node("MuzzleFlash") as RubyMuzzleFlash
    var original_root: Transform2D = hero.transform
    var original_hips: Transform2D = (shot.skeleton.get_node("Hips") as Node2D).transform
    var original_head: Transform2D = (shot.skeleton.get_node("Hips/Chest/Head") as Node2D).transform
    var original_sword: Transform2D = (shot.skeleton.get_node("Sword") as Node2D).transform
    var mechanism: Dictionary[String, Transform2D] = {}
    _collect_transforms(shot.weapon, shot.weapon, mechanism)
    shot.begin_preview()
    _check(is_equal_approx(shot.duration(), 130.0 / 60.0), "动作时长未使用130源tick")
    var times: PackedFloat32Array = shot.shot_times()
    _check(times.size() == 4, "必须四次开火")
    for index: int in mini(times.size(), 4):
        _check(is_equal_approx(times[index], float([28, 49, 70, 91][index]) / 60.0), "开火时序错误")
    var visible_ticks: int = 0
    for tick: int in range(131):
        var time: float = float(tick) / 60.0
        shot.sample(time)
        var muzzle: Transform2D = shot.muzzle_transform()
        flash.sample(time, times, muzzle)
        _check(hero.transform.is_equal_approx(original_root), "角色根被射击动作拖动")
        _check(is_equal_approx(muzzle.x.length(), 1.0) and is_equal_approx(muzzle.y.length(), 1.0), "枪口携带了武器缩放")
        var expected: bool = false
        for start: int in [28, 49, 70, 91]:
            expected = expected or (tick >= start and tick < start + 8)
        _check(flash.visible == expected, "闪光与开火tick不一致 @ %d" % tick)
        if flash.visible:
            visible_ticks += 1
            _check(flash.global_position.is_equal_approx(muzzle.origin), "闪光未贴合实际枪管出口")
            _check(muzzle.x.x > 0.95, "开火朝向偏离前方")
        for path: String in mechanism:
            var part: Node2D = shot.weapon.get_node(NodePath(path)) as Node2D
            _check(part.transform.is_equal_approx(mechanism[path]), "射击擅自修改机械分件：" + path)
    _check(visible_ticks == 32, "四次闪光应各8tick")
    shot.sample(49.0 / 60.0)
    var expected_transform: Transform2D = (shot.skeleton.get_node("Sword") as Node2D).transform
    shot.sample(0.1)
    shot.sample(49.0 / 60.0)
    _check((shot.skeleton.get_node("Sword") as Node2D).transform.is_equal_approx(expected_transform), "反向seek出现漂移")
    flash.sample(0.0, times, shot.muzzle_transform())
    _check(not flash.visible, "回到起点仍有残留闪光")
    shot.end_preview()
    _check((shot.skeleton.get_node("Hips") as Node2D).transform.is_equal_approx(original_hips), "退出没有恢复原身体")
    _check((shot.skeleton.get_node("Hips/Chest/Head") as Node2D).transform.is_equal_approx(original_head), "退出没有恢复原头部")
    _check((shot.skeleton.get_node("Sword") as Node2D).transform.is_equal_approx(original_sword), "退出没有恢复原武器姿态")
    actor.free()
    if not _failed:
        print("Ruby EX shot tests passed: 130 source ticks, four events, 32 flash ticks, actual muzzle, rigid mechanism, repeated seek, exit reset")
    quit(1 if _failed else 0)

func _collect_transforms(base: Node2D, node: Node, result: Dictionary[String, Transform2D]) -> void:
    if node is Node2D:
        result[String(base.get_path_to(node))] = (node as Node2D).transform
    for child: Node in node.get_children():
        _collect_transforms(base, child, result)

func _check(condition: bool, message: String) -> void:
    if not condition:
        _failed = true
        push_error(message)
