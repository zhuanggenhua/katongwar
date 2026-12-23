extends SceneTree
## 以实际兵种/换皮假人验证共用方向组件，不把网页摆图当成运行时能力。

var _failed: bool = false
var _samples: int = 0

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    for identity: String in ["shield_guard", "spears", "raiders", "archers"]:
        var stats: TroopStats = load("res://data/%s.tres" % identity) as TroopStats
        var actor: LegionSoldier = stats.visual_scene.instantiate() as LegionSoldier
        root.add_child(actor)
        var regiment: LegionRegiment = LegionRegiment.new()
        regiment.stats = stats
        actor.initialize(regiment, Vector2.ZERO, 0)
        if identity == "shield_guard":
            var sword: Sprite2D = actor.directional_attack_weapon as Sprite2D
            var image: Image = sword.texture.get_image()
            var pixel: Vector2i = Vector2i((actor.directional_attack_grip - sword.get_rect().position).floor())
            var color: Color = image.get_pixelv(pixel)
            _check(color.a > 0.8 and color.r > color.g * 1.1 and color.g > color.b * 1.1,
                "实际剑握点必须在原贴图棕色柄内，不能误取剑身中心")
        elif identity == "archers":
            var bow: Sprite2D = actor.directional_attack_weapon.get_node("Bow") as Sprite2D
            var image: Image = bow.texture.get_image()
            var local_grip: Vector2 = bow.transform.affine_inverse() * actor.directional_attack_grip
            var color: Color = image.get_pixelv(Vector2i((local_grip - bow.get_rect().position).floor()))
            _check(color.a > 0.8 and color.g > color.r and color.b > color.r,
                "实际弓握点必须在原贴图青色缠柄内，不能误取透明中心")
        _exercise(actor, actor.animation, actor.directional_attack_weapon, actor.directional_attack_event)
        _check_vertical_readability(actor)
        actor.free()
    var dummy: TrainingDummy = (load("res://scenes/units/training_dummy.tscn") as PackedScene).instantiate() as TrainingDummy
    root.add_child(dummy)
    _check(not dummy.directional_attack_grip.is_zero_approx(), "换皮假人丢失继承的原剑握点")
    _check(not dummy.directional_attack_vertical_offset.is_zero_approx(), "换皮假人丢失继承的原剑持械补偿")
    _exercise(dummy, dummy.animation, dummy.directional_attack_weapon, dummy.directional_attack_event)
    dummy.free()
    _check_component_lifetime()
    if not _failed:
        print("Common weapon direction tests passed: %d sampled poses across sword/spear/axe/composite bow and reskinned dummy; original body/children/curves, 8 directions, reversible seek and freed root" % _samples)
    quit(1 if _failed else 0)

func _exercise(actor: Node2D, player: AnimationPlayer, weapon: Node2D, event: StringName) -> void:
    for clip: StringName in [&"Attack", &"Jump Attack", &"Double Attack"]:
        var contact: float = WeaponDirection2D.contact_time(player.get_animation(clip), event, &"OnAttackHit")
        if contact < 0.0:
            _check(not actor.supports_attack_direction(clip), "没有源事件却声称有定向攻击")
            continue
        _check(actor.supports_attack_direction(clip), "正式角色未接入共同方向能力")
        var grip: Vector2 = actor.get("directional_attack_grip")
        for vector: Vector2 in [Vector2.RIGHT, Vector2(1,-1), Vector2.UP, Vector2(-1,-1),
                Vector2.LEFT, Vector2(-1,1), Vector2.DOWN, Vector2(1,1)]:
            actor.restore_attack_direction()
            if actor is LegionSoldier:
                (actor as LegionSoldier)._play_native(clip)
            else:
                player.play(clip)
                player.advance(0.0)
            for tick: int in range(int(roundf(player.get_animation(clip).length * 60.0)) + 1):
                actor.restore_attack_direction()
                player.seek(minf(tick / 60.0, player.get_animation(clip).length - 0.00001), true)
                var original: Transform2D = weapon.transform
                var original_grip: Vector2 = weapon.to_global(grip)
                var body: Transform2D = (actor.get_node("Visual/Body") as Node2D).transform
                var children: Array[Transform2D] = []
                for child: Node in weapon.get_children():
                    if child is Node2D:
                        children.append((child as Node2D).transform)
                actor.apply_attack_direction(vector)
                var aimed: Transform2D = weapon.transform
                if tick == 0 and not grip.is_zero_approx():
                    # 起手只允许声明的方向持械补偿，不能再绕错误中心将手柄转到脚下。
                    var local_direction: Vector2 = (actor.get_node("Visual") as Node2D).global_transform.affine_inverse().basis_xform(vector).normalized()
                    var offset_world: Vector2 = (actor.get_node("Visual") as Node2D).global_transform.basis_xform(actor.get("directional_attack_vertical_offset")) * local_direction.y * local_direction.y
                    _check(weapon.to_global(grip).is_equal_approx(original_grip + offset_world), "定向起手除声明的持械补偿外移离原握点")
                _check(is_equal_approx(aimed.x.length(), original.x.length()) and is_equal_approx(aimed.y.length(), original.y.length()), "瞄准改变装备比例")
                _check(body.is_equal_approx((actor.get_node("Visual/Body") as Node2D).transform), "瞄准改变角色身体")
                var index: int = 0
                for child: Node in weapon.get_children():
                    if child is Node2D:
                        _check(children[index].is_equal_approx((child as Node2D).transform), "组合武器内部结构被方向操作拆散")
                        index += 1
                actor.apply_attack_direction(vector)
                _check(weapon.transform.is_equal_approx(aimed), "重复定向累积误差")
                actor.restore_attack_direction()
                _check(weapon.transform.is_equal_approx(original), "撤销没有恢复原源动画")
                _samples += 1
            player.seek(contact, true)
            actor.apply_attack_direction(vector)
            var axis: Node2D = actor.get("directional_attack_axis") as Node2D
            var actual_axis: Vector2 = weapon.global_transform.x if axis == null else axis.global_transform.x
            _check(actual_axis.normalized().dot(vector.normalized()) > 0.99999, "实际接触/发射轴没有对准世界目标")
        actor.restore_attack_direction()

func _check_vertical_readability(actor: LegionSoldier) -> void:
    var configured: Vector2 = actor.directional_attack_vertical_offset
    _check(not configured.is_zero_approx(), "正式装备缺少已验收的纵向持械配置")
    for clip: StringName in [&"Attack", &"Jump Attack"]:
        var contact: float = WeaponDirection2D.contact_time(actor.animation.get_animation(clip), actor.directional_attack_event, &"OnAttackHit")
        var differences: Array[float] = []
        for offset: Vector2 in [Vector2.ZERO, configured]:
            var extensions: Array[float] = []
            for direction: Vector2 in [Vector2.UP, Vector2.DOWN]:
                actor._play_native(clip)
                actor.animation.seek(contact, true)
                actor.directional_attack_vertical_offset = offset
                actor.apply_attack_direction(direction)
                var body_bounds: Rect2 = _visible_sprite_bounds(actor.get_node("Visual/Body") as Node2D)
                var weapon_bounds: Rect2 = _visible_sprite_bounds(actor.directional_attack_weapon)
                extensions.append(body_bounds.position.y - weapon_bounds.position.y if direction.y < 0.0 else weapon_bounds.end.y - body_bounds.end.y)
            differences.append(absf(extensions[0] - extensions[1]))
        _check(differences[1] < 8.0, "纵向攻击仍明显失衡：%s/%s 差距%.3f" % [actor.name, clip, differences[1]])
        _check(differences[1] < differences[0] * 0.25, "纵向配置未改善真实贴图的上下伸出差距")
    actor.restore_attack_direction()
    actor.directional_attack_vertical_offset = configured

func _visible_sprite_bounds(node: Node2D) -> Rect2:
    var sprites: Array[Node] = node.find_children("*", "Sprite2D", true, false)
    if node is Sprite2D:
        sprites.append(node)
    var result: Rect2
    var has_result: bool = false
    for child: Node in sprites:
        var sprite: Sprite2D = child as Sprite2D
        if not sprite.is_visible_in_tree() or sprite.texture == null:
            continue
        var opacity: float = sprite.self_modulate.a
        var ancestor: Node = sprite
        while ancestor != null:
            if ancestor is CanvasItem:
                opacity *= (ancestor as CanvasItem).modulate.a
            ancestor = ancestor.get_parent()
        if opacity <= 0.001:
            continue
        var used: Rect2i = sprite.texture.get_image().get_used_rect()
        var local: Rect2 = Rect2(Vector2(used.position) + sprite.get_rect().position, Vector2(used.size))
        for point: Vector2 in [local.position, local.end, Vector2(local.end.x, local.position.y), Vector2(local.position.x, local.end.y)]:
            var world: Vector2 = sprite.to_global(point)
            result = result.expand(world) if has_result else Rect2(world, Vector2.ZERO)
            has_result = true
    _check(has_result, "真实持械/身体缺少可见贴图，不能通过包围范围验收")
    return result

func _check_component_lifetime() -> void:
    var frame: Node2D = Node2D.new()
    var weapon: Node2D = Node2D.new()
    root.add_child(frame)
    frame.add_child(weapon)
    var component: WeaponDirection2D = WeaponDirection2D.new()
    component.bind(weapon, frame)
    component.register_pose(&"unrelated_animation_name")
    _check(component.uses_uniform_direction_space(), "原等比坐标未被解析模型识别")
    frame.scale = Vector2(-0.6, 0.6)
    _check(component.uses_uniform_direction_space(), "左右镜像被误拒为非等比坐标")
    frame.scale = Vector2(1.4, 0.8)
    _check(not component.uses_uniform_direction_space(), "非均匀坐标被误声明为解析模型兼容")
    component.apply(Vector2.UP, &"unrelated_animation_name")
    _check(weapon.global_transform.x.normalized().dot(Vector2.UP) > 0.99999, "预览模型边界误限制了正式运行时非均匀瞄准")
    component.restore()
    frame.scale = Vector2.ONE
    component.apply(Vector2.UP, &"unrelated_animation_name")
    weapon.free()
    component.restore()
    component.apply(Vector2.DOWN, &"unrelated_animation_name")
    _check(not component.applied and not component.supports(&"unrelated_animation_name"), "已释放武器仍被访问")
    frame.free()

func _check(condition: bool, message: String) -> void:
    if not condition:
        _failed = true
        push_error(message)
