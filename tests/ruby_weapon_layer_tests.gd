extends SceneTree
## 两个真实机械武器实例对照，防止外部绘制平面破坏内部排序或累计偏移。

const WEAPON: PackedScene = preload("res://scenes/units/ruby_weapon_transform.tscn")
const ACTOR: PackedScene = preload("res://tools/character_preview/fixtures/ruby_rose.tscn")
var _failed: bool = false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var reference: RubyWeaponTransform = WEAPON.instantiate() as RubyWeaponTransform
    var shifted: RubyWeaponTransform = WEAPON.instantiate() as RubyWeaponTransform
    root.add_child(reference)
    root.add_child(shifted)
    var original_items: Dictionary[String, CanvasItem] = {}
    var shifted_items: Dictionary[String, CanvasItem] = {}
    _collect(reference, reference, original_items)
    _collect(shifted, shifted, shifted_items)
    _check(original_items.size() == shifted_items.size(), "实例结构不一致")
    for time: float in [0.0, 0.13, 0.42, 0.8, 0.2, 0.0]:
        reference.sample(time)
        shifted.set_draw_layer(128)
        shifted.sample(time)
        shifted.set_draw_layer(128)
        shifted.sample(time)
        for path: String in original_items:
            var before: CanvasItem = original_items[path]
            var after: CanvasItem = shifted_items[path]
            _check(_effective_z(after) == _effective_z(before) + 128,
                "外部平面漏偏移或累计偏移：%s @ %.2f" % [path, time])
            if before is Node2D and after is Node2D:
                _check((before as Node2D).transform.is_equal_approx((after as Node2D).transform),
                    "换绘制平面改变了机械姿势：" + path)
    shifted.end_preview()
    reference.sample(0.0)
    for path: String in original_items:
        _check(_effective_z(shifted_items[path]) == _effective_z(original_items[path]),
            "结束后没有恢复原内部层级：" + path)
    shifted.set_draw_layer(128)
    shifted.begin_preview()
    for path: String in original_items:
        _check(_effective_z(shifted_items[path]) == _effective_z(original_items[path]),
            "重新开始收镰预览仍残留攻击平面：" + path)
    reference.free()
    shifted.free()
    var actor: Node = ACTOR.instantiate()
    root.add_child(actor)
    var attack: RubyScytheAttack = actor.get_node("Actors/Hero/RubyScytheAttack") as RubyScytheAttack
    var head: Bone2D = attack.skeleton.get_node("Hips/Chest/Head") as Bone2D
    var original_head_z: int = head.z_index
    var original_head_relative: bool = head.z_as_relative
    var original_hips_z: int = attack.hips.z_index
    for clip: StringName in [RubyScytheAttack.CLIP, RubyScytheAttack.DOUBLE_CLIP]:
        attack.begin_preview(clip)
        for frame: int in range(49):
            attack.sample(float(frame) / 60.0)
            _check(head.z_index == original_head_z and head.z_as_relative == original_head_relative,
                "攻击擅自修改头部遮挡")
            _check(attack.hips.z_index == 0, "攻击仍抬高整个身体")
            _check_weapon_in_front(attack, frame)
        attack.end_preview()
        _check(head.z_index == original_head_z and head.z_as_relative == original_head_relative,
            "退出攻击未恢复头部层级")
        _check(attack.hips.z_index == original_hips_z, "退出攻击未恢复身体层级")
    actor.free()
    if not _failed:
        print("Ruby weapon layer tests passed: real mechanism parts, repeated seek/offset, unchanged poses, end/begin reset")
    quit(1 if _failed else 0)

func _check_weapon_in_front(attack: RubyScytheAttack, frame: int) -> void:
    var items: Dictionary[String, CanvasItem] = {}
    _collect(attack.skeleton, attack.skeleton, items)
    var front_of_body: int = -4096
    var back_of_weapon: int = 4096
    for item: CanvasItem in items.values():
        if not item.is_visible_in_tree() or not (item is Sprite2D or item is MeshInstance2D):
            continue
        if attack.weapon.is_ancestor_of(item):
            back_of_weapon = mini(back_of_weapon, _effective_z(item))
        else:
            front_of_body = maxi(front_of_body, _effective_z(item))
    _check(back_of_weapon < 4096 and front_of_body > -4096,
        "没有核对实际角色与武器绘制件")
    _check(back_of_weapon > front_of_body, "武器仍被角色遮挡 @ frame %d" % frame)

func _collect(base: Node, node: Node, result: Dictionary[String, CanvasItem]) -> void:
    if node is CanvasItem:
        result[String(base.get_path_to(node))] = node as CanvasItem
    for child: Node in node.get_children():
        _collect(base, child, result)

func _effective_z(item: CanvasItem) -> int:
    var result: int = item.z_index
    var current: CanvasItem = item
    while current.z_as_relative:
        var parent: Node = current.get_parent()
        while parent != null and not parent is CanvasItem:
            parent = parent.get_parent()
        if parent == null:
            break
        current = parent as CanvasItem
        result += current.z_index
    return result

func _check(condition: bool, message: String) -> void:
    if not condition:
        _failed = true
        push_error(message)
