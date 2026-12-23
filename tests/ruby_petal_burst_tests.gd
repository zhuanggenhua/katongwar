extends SceneTree
## 实际角色夹具：完整动作、源事件时窗、可逆位移及退出恢复。

const ACTOR: PackedScene = preload("res://tools/character_preview/fixtures/ruby_rose.tscn")
const WEAPON: PackedScene = preload("res://scenes/units/ruby_weapon_transform.tscn")
const DT: float = 1.0 / 60.0
var _failed: bool = false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    for clip: StringName in [RubyPetalBurst.CLIP, RubyPetalBurst.FLOW]:
        _test_clip(clip)
    _test_dance()
    _test_red_dance()
    _test_reaper()
    if not _failed:
        print("Ruby Petal Burst tests passed: 2 x 293 samples, legacy 220+40px, flow 240+20px, fixed rig, shared spiral and trail, custom rose wake; Petal Dance 2 x 282 samples, Red Reaper 522 samples, seek and exit reset")
    quit(1 if _failed else 0)

func _test_clip(clip: StringName) -> void:
    var trial: Node = ACTOR.instantiate()
    var opened: RubyWeaponTransform = WEAPON.instantiate() as RubyWeaponTransform
    root.add_child(trial)
    root.add_child(opened)
    opened.sample(0.0)
    var hero: GreatswordHero = trial.get_node("Actors/Hero") as GreatswordHero
    var field: LegionBattlefield = trial.get_node("Battlefield") as LegionBattlefield
    var burst: RubyPetalBurst = hero.get_node("RubyPetalBurst") as RubyPetalBurst
    var fx: RubyPetalBurstVFX = hero.get_node("PetalBurstVFX") as RubyPetalBurstVFX
    var skeleton: Skeleton2D = burst.skeleton
    var hips: Node2D = skeleton.get_node("Hips") as Node2D
    var sword: Node2D = skeleton.get_node("Sword") as Node2D
    var shadow: Node2D = skeleton.get_node("Shadow") as Node2D
    var original_root: Transform2D = hero.transform
    var original_skeleton: Transform2D = skeleton.transform
    var original_shadow: Transform2D = shadow.transform
    var original_hips_scale: Vector2 = hips.scale
    var original_sword_scale: Vector2 = sword.scale
    var original_hips_z: int = hips.z_index
    var bone_paths: Array[String] = ["Hips", "Hips/Chest", "Hips/Chest/Head", "Hips/Chest/Cape", "Sword"]
    var original_bones: Array[Transform2D] = []
    for path: String in bone_paths:
        original_bones.append((skeleton.get_node(NodePath(path)) as Node2D).transform)
    var mechanism: Node2D = burst.weapon.get_node("Pose/Mechanism") as Node2D
    var reference: Node2D = opened.get_node("Pose/Mechanism") as Node2D
    var open_parts: Dictionary[String, Transform2D] = {}
    _collect_transforms(reference, reference, open_parts)
    var original_pose: Transform2D = opened.pose.transform
    var open_vertices: Variant = opened.edge_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var items: Dictionary[String, CanvasItem] = {}
    _collect_items(skeleton, skeleton, items)
    burst.begin_preview(clip)
    var animation: Animation = burst.player.get_animation(clip)
    for track: int in animation.get_track_count():
        if String(animation.track_get_path(track)).ends_with(":rotation"):
            for key: int in animation.track_get_key_count(track):
                _check(typeof(animation.track_get_key_value(track, key)) == TYPE_FLOAT,
                    "旋转轨道必须显式浮点，避免原生求值取整")
    _check(is_equal_approx(burst.duration(), 292.0 / 60.0), "必须使用292源tick时长")
    _check(fx.source_timing == burst.player.get_animation(RubyPetalBurst.CLIP), "人物与特效没有共用时序资源")
    _check(is_equal_approx(fx.start_seconds(), 73.0 / 60.0), "红螺旋未从73tick开始")
    _check(is_equal_approx(fx.duration(), 27.0 / 60.0), "红螺旋时窗不是27tick")
    var wind_motion: RubyPetalBurst = burst if clip == RubyPetalBurst.FLOW else null
    var wind := fx.get_node("Wind") as Node2D
    var sample_count: int = 0
    var visible_count: int = 0
    var previous_angles := Vector2.ZERO
    for tick: int in range(293):
        var time: float = float(tick) * DT
        if tick > 0:
            # 与正式导出同序：先通用Idle步进，再求本动作，防呼吸缩放串入。
            hero.step(Vector2.ZERO, DT, field)
        burst.sample(time)
        fx.sample(time, wind_motion)
        if clip == RubyPetalBurst.FLOW:
            var angles := Vector2(hips.rotation, sword.rotation)
            if tick > 0:
                var delta := (angles - previous_angles).abs()
                _check(maxf(delta.x, delta.y) < deg_to_rad(48.0), "翻身相邻帧突跳 @ tick %d" % tick)
            previous_angles = angles
        sample_count += 1
        var expected_distance: float = _expected_distance(tick)
        if clip == RubyPetalBurst.FLOW:
            expected_distance = clampf(tick - 90, 0, 12) * 20.0 + clampf(tick - 102, 0, 32) * 0.625
            _check((burst.chest.transform.determinant() < 0) == (tick >= 100 and tick < 189), "回望时机错误")
            if tick == 96:
                _check(burst.crossing_distance() == 120.0 and burst.contact_ticks().size() == 8, "穿身与八击未对齐")
            if tick >= 112:
                _check(absf(hips.rotation - TAU) < 0.6, "穿身后不应再次翻滚")
        _check(hero.position.is_equal_approx(original_root.origin + Vector2.RIGHT * expected_distance),
            "两段实际位移错误 @ tick %d" % tick)
        _check(hero.transform.x.is_equal_approx(original_root.x) and hero.transform.y.is_equal_approx(original_root.y),
            "回旋修改了角色根比例或朝向 @ tick %d" % tick)
        _check(skeleton.transform.is_equal_approx(original_skeleton), "回旋旋转了整副Skeleton及影子")
        _check(shadow.transform.is_equal_approx(original_shadow), "影子局部变换被动作改变")
        _check(hips.scale.is_equal_approx(original_hips_scale), "身体继承了无关Idle呼吸缩放")
        if tick in [104, 108, 168, 172]:
            _check(absf(wrapf(hips.rotation, -PI, PI)) < 0.5,
                "源43112/13已起身但候选仍侧倒 @ tick %d" % tick)
        _check(sword.scale.is_equal_approx(original_sword_scale), "武器被动作缩放")
        _check(burst.weapon.visible and burst.weapon.pose.transform.is_equal_approx(original_pose), "展开机械姿态被切换")
        for path: String in open_parts:
            var part: Node2D = mechanism.get_node(NodePath(path)) as Node2D
            _check(part.transform.is_equal_approx(open_parts[path]), "动作改变展开机械分件：" + path)
        _check(burst.weapon.edge_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == open_vertices,
            "回旋改变了固定镰刃网格")
        _check_in_front(burst.weapon, items, tick)
        var expected_visible: bool = tick >= 73 and tick < 100
        if tick in [72, 104, 122, 143, 164, 180]:
            _check(wind.visible == (clip == RubyPetalBurst.FLOW), "散瓣或阵风版本错误 @ %d" % tick)
        if tick < 60 or tick >= 195 or clip == RubyPetalBurst.CLIP:
            _check(not wind.visible, "风场超出窗口 @ %d" % tick)
        _check(fx.visible == (expected_visible or wind.visible), "特效父节点可见性错误")
        _check(fx.spiral.visible == expected_visible and fx.trail.visible == expected_visible,
            "红螺旋/尾迹时窗错误 @ tick %d" % tick)
        if fx.spiral.visible:
            visible_count += 1
            if clip == RubyPetalBurst.FLOW:
                var axis := fx.spiral.to_global(fx.spiral.offset + Vector2(0, 150))
                var center := burst.head.global_position.lerp(burst.chest.global_position, 0.5)
                _check(absf(axis.y - center.y) < 0.01, "螺旋偏离身体中线 @ %d" % tick)
            else:
                _check(is_equal_approx(fx.spiral.position.y, -5.0), "旧版螺旋位置变化")
            var age := tick - 73
            var idx := floori(age / 3.0) if age < 9 else floori((age - 9) / 2.0) % 3
            _check(fx.spiral.texture == fx.spiral_frames.get_frame_texture(&"default", idx), "螺旋曝光错误")
            _check(fx.trail.texture == fx.trail_frames.get_frame_texture(&"default", age), "尾迹源帧错误")
    _check(sample_count == 293 and visible_count == 27, "完整动作或特效取样数错误")
    _check(hero.position.is_equal_approx(original_root.origin + Vector2(260.0, 0.0)), "一次性动作末端应留在新位置")
    burst.sample(174.0 * DT)
    fx.sample(174.0 * DT, wind_motion)
    var seek_particles := _particles(wind)
    var seek_root: Transform2D = hero.transform
    var seek_hips: Transform2D = hips.transform
    var seek_sword: Transform2D = sword.transform
    burst.sample(3.0 * DT)
    fx.sample(3.0 * DT, wind_motion)
    burst.sample(174.0 * DT)
    fx.sample(174.0 * DT, wind_motion)
    _check(_particles(wind) == seek_particles, "倒播时花瓣状态不一致")
    _check(hero.transform.is_equal_approx(seek_root) and hips.transform.is_equal_approx(seek_hips)
        and sword.transform.is_equal_approx(seek_sword), "反向seek累积了位移或旋转")
    for tick: int in [99, 100, 73, 72, 73]:
        burst.sample(float(tick) * DT)
        fx.sample(float(tick) * DT)
        _check(not wind.visible, "切回原版后残留阵风")
        _check(fx.visible == (tick >= 73 and tick < 100), "反向seek留下特效残影")
    burst.end_preview()
    burst.end_preview()
    _check(hero.transform.is_equal_approx(original_root), "退出未恢复角色根")
    for index: int in bone_paths.size():
        _check((skeleton.get_node(NodePath(bone_paths[index])) as Node2D).transform.is_equal_approx(original_bones[index]),
            "退出未恢复原骨骼：" + bone_paths[index])
    _check(hips.z_index == original_hips_z, "退出未恢复身体层级")
    burst.direction = Vector2.LEFT
    burst.begin_preview(clip)
    burst.sample(burst.duration())
    _check(hero.position.is_equal_approx(original_root.origin + Vector2(-260.0, 0.0)), "反向冲刺未采用配置方向")
    burst.begin_preview(clip)
    _check(hero.position.is_equal_approx(original_root.origin), "重复进入累计了上轮根位移")
    burst.end_preview()
    _check(hero.transform.is_equal_approx(original_root), "再次退出未恢复角色根")
    trial.free()
    opened.free()

func _particles(wind: Node2D) -> Array:
    var states := []
    for child: Polygon2D in wind.get_children():
        if child.visible:
            states.append([child.transform, child.color, child.z_index, child.polygon])
    return states

func _expected_distance(tick: int) -> float:
    if tick < 90:
        return 0.0
    if tick < 114:
        return float(tick - 90) * 220.0 / 24.0
    if tick < 168:
        return 220.0
    if tick < 180:
        return 220.0 + float(tick - 168) * 40.0 / 12.0
    return 260.0

func _collect_transforms(base: Node2D, node: Node, result: Dictionary[String, Transform2D]) -> void:
    if node is Node2D:
        result[String(base.get_path_to(node))] = (node as Node2D).transform
    for child: Node in node.get_children():
        _collect_transforms(base, child, result)

func _collect_items(base: Node, node: Node, result: Dictionary[String, CanvasItem]) -> void:
    if node is CanvasItem:
        result[String(base.get_path_to(node))] = node as CanvasItem
    for child: Node in node.get_children():
        _collect_items(base, child, result)

func _check_in_front(weapon: RubyWeaponTransform, items: Dictionary[String, CanvasItem], tick: int) -> void:
    var body_front: int = -4096
    var weapon_back: int = 4096
    for item: CanvasItem in items.values():
        if not item.is_visible_in_tree() or not (item is Sprite2D or item is MeshInstance2D):
            continue
        if weapon.is_ancestor_of(item):
            weapon_back = mini(weapon_back, _effective_z(item))
        else:
            body_front = maxi(body_front, _effective_z(item))
    _check(weapon_back < 4096 and body_front > -4096 and weapon_back > body_front,
        "未保持整把武器在人物前方 @ tick %d" % tick)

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

func _test_dance() -> void:
    var trial := ACTOR.instantiate()
    root.add_child(trial)
    var hero := trial.get_node("Actors/Hero") as GreatswordHero
    var field := trial.get_node("Battlefield") as LegionBattlefield
    var motion := hero.get_node("RubyPetalBurst") as RubyPetalBurst
    var fx := hero.get_node("PetalBurstVFX") as RubyPetalBurstVFX
    var wind := fx.get_node("Wind") as Node2D
    var original := hero.transform
    var initial := motion.holding_bone.transform
    motion.begin_preview(RubyPetalBurst.DANCE)
    _check(is_equal_approx(motion.duration(),281*DT),"花瓣之舞时长")
    var held: Transform2D
    var snapshot: Array
    for tick: int in 282:
        if tick > 0:
            hero.step(Vector2.ZERO,DT,field)
        motion.sample(tick*DT)
        fx.sample(tick*DT,motion)
        _check(hero.position.is_equal_approx(original.origin + Vector2.RIGHT*20*clampf((tick-85.8)/18,0,1)), "花瓣之舞位移")
        _check(motion.holding_bone.scale.is_equal_approx(initial.get_scale()),"花瓣之舞镰刀缩放")
        _check(not fx.spiral.visible and not fx.trail.visible,"花瓣之舞串入冲刺螺旋")
        if tick==12:
            held=motion.holding_bone.transform
        if tick>=12 and tick<=61:
            _check(held.is_equal_approx(motion.holding_bone.transform),"举镰停顿漂移")
        if tick in [80,105,149,200]:
            _check(wind.visible,"花瓣之舞缺失花瓣")
        if tick==105:
            snapshot = _particles(wind)
    motion.sample(105*DT)
    fx.sample(105*DT,motion)
    _check(_particles(wind)==snapshot and not snapshot.is_empty(),"花瓣之舞反向定位")
    motion.end_preview()
    _check(hero.transform.is_equal_approx(original) and motion.holding_bone.transform.is_equal_approx(initial),"花瓣之舞退出恢复")
    trial.free()

func _test_red_dance() -> void:
    var trial := ACTOR.instantiate()
    root.add_child(trial)
    var hero := trial.get_node("Actors/Hero") as GreatswordHero
    var motion := hero.get_node("RubyPetalBurst") as RubyPetalBurst
    var fx := hero.get_node("PetalBurstVFX") as RubyPetalBurstVFX
    var wind := fx.get_node("Wind") as Node2D
    var original := hero.transform
    var initial := motion.holding_bone.transform
    motion.begin_preview(RubyPetalBurst.RED_DANCE)
    var edge := motion.weapon.get_node("Pose/Mechanism/MovingScythePart/BigScythPart/FrontScytheParts/BotFronBlade2") as Node2D
    var snapshot: Array
    var count := 0
    for tick: int in 282:
        motion.sample(tick*DT)
        fx.sample(tick*DT,motion)
        _check(motion.holding_bone.scale.is_equal_approx(initial.get_scale()),"旋风终结武器缩放")
        if tick >= 23 and tick <= 159:
            _check(wind.visible,"连续回旋中断")
            var angle := deg_to_rad(147.0 + (tick - 23) * 10.0)
            _check(is_equal_approx(motion.holding_bone.rotation, angle),"回旋角速度异常")
        _check(motion.chest.transform.determinant() > 0,"身体不应镜像")
        if tick in motion.contact_ticks():
            var expected := original.origin + Vector2(104,-19 if count == 0 else -29)
            _check(edge.global_position.distance_to(expected)<9,"镰刃偏离假人 %s" % (edge.global_position-original.origin))
            _check(wind.visible,"命中时缺少刀弧")
            count += 1
        if tick == 222:
            _check(wind.visible,"终结闪光未显示")
            _check(motion.finisher_shots() == PackedFloat32Array([222*DT]),"终结闪光时刻")
        if tick >= 198 and tick <= 221:
            _check(edge.global_position.x > original.origin.x+109,"架镰未越过目标")
        if tick == 227:
            _check(hero.position.x <= original.origin.x + 44.1,"回切位移不足")
        if tick == 230:
            _check(edge.global_position.x < original.origin.x+79,"未完成回切")
        if tick == 224:
            snapshot = _particles(wind)
        if tick in [0,190,281]:
            _check(not wind.visible,"收尾花瓣残留")
    _check(count == 2,"只在进入假人范围后触发受击")
    motion.sample(224*DT)
    fx.sample(224*DT,motion)
    _check(_particles(wind)==snapshot and not snapshot.is_empty(),"终结斩回看漂移")
    motion.end_preview()
    _check(hero.transform.is_equal_approx(original) and motion.holding_bone.transform.is_equal_approx(initial),"旋风终结退出恢复")
    trial.free()

func _test_reaper() -> void:
    var trial := ACTOR.instantiate()
    root.add_child(trial)
    var hero := trial.get_node("Actors/Hero") as GreatswordHero
    var motion := hero.get_node("RubyPetalBurst") as RubyPetalBurst
    var fx := hero.get_node("PetalBurstVFX") as RubyPetalBurstVFX
    var wind := fx.get_node("Wind") as Node2D
    var original := hero.transform
    var initial := motion.holding_bone.transform
    var snapshot: Array
    _check(not motion.hips.has_node("KickLegs"), "飞踢复用原有体型")
    var contact_pose: Transform2D
    var moon_lock: Transform2D
    var vertical: Transform2D
    var hooked: Transform2D
    var blade_tip := motion._blade.get_node("FoldingPart/scyth_end") as Node2D
    var grip := motion.weapon.transform
    motion.begin_preview(RubyPetalBurst.REAPER)
    _check(is_equal_approx(motion.duration(),521*DT),"终极演出时长")
    for tick: int in 522:
        if tick > 0:
            hero.step(Vector2.ZERO,DT,trial.get_node("Battlefield") as LegionBattlefield)
        motion.sample(tick*DT)
        fx.sample(tick*DT,motion)
        var blank := (tick >= 142 and tick < 202) or (tick >= 369 and tick < 393)
        _check(motion.skeleton.visible != blank,"终极演出曝光 %d" % tick)
        _check(motion.holding_bone.scale.is_equal_approx(initial.get_scale()),"终极演出武器缩放")
        if blank or tick in [94,124,160,202,285,319,402,460]:
            _check(wind.visible,"终极演出特效 %d" % tick)
        for child: Polygon2D in wind.get_children():
            if child.visible:
                _check(not Geometry2D.triangulate_polygon(child.polygon).is_empty(),"特效多边形 %d" % tick)
        if tick >= 89 and tick <= 101:
            var handle := motion.holding_bone.to_global(Vector2(-63.5, 0))
            _check(motion.hips.global_position.x > handle.x, "镰柄不能抢在身体前面 %d" % tick)
            _check(motion.hips.global_position.x > motion.head.global_position.x + 10, "俯冲必须髋部领先 %d" % tick)
            if tick == 94:
                contact_pose = motion.hips.global_transform
        _check(motion.weapon.transform.y.is_equal_approx(-grip.y), "弯刃朝向 %d" % tick)
        if tick == 202:
            moon_lock = motion.weapon.global_transform
        if tick >= 202 and tick <= 280:
            _check(motion.weapon.global_transform.is_equal_approx(moon_lock), "月下支点或刃面漂移 %d" % tick)
        if tick == 285:
            _check(not motion.weapon.global_transform.is_equal_approx(moon_lock), "出斩必须释放支点")
        if tick == 110:
            vertical = motion.weapon.global_transform
        if tick >= 110 and tick < 124:
            _check(motion.weapon.global_transform.is_equal_approx(vertical), "竖杆曝光漂移 %d" % tick)
        if tick == 124:
            hooked = motion.weapon.global_transform
            _check(absf(vertical.x.angle_to(hooked.x)) > 0.95, "回身应在相邻帧直接换向")
        if tick == 136:
            _check(absf(hooked.x.angle_to(motion.weapon.global_transform.x)) > 0.55, "上冲应跳切")
        if tick >= 124 and tick < 136:
            _check(hooked.is_equal_approx(motion.weapon.global_transform), "压镰提前移动 %d" % tick)
            var edge := blade_tip.global_position - motion._blade_joint.global_position
            _check(edge.x > 32 and absf(edge.y) < 22, "镰刃未压低 %d" % tick)
            var axis := motion.holding_bone.global_transform.x.normalized()
            _check(axis.x > 0.7 and axis.y > 0.3, "钩挂时镰刃必须在右下方 %d" % tick)
        if tick == 96:
            _check(hero.position.is_equal_approx(original.origin+Vector2(100,0)),"俯冲距离")
        if tick == 285:
            snapshot = _particles(wind)
        if tick == 521:
            _check(not wind.visible,"终极演出残留")
    motion.sample(285*DT)
    fx.sample(285*DT,motion)
    _check(_particles(wind)==snapshot and not snapshot.is_empty(),"终极演出反向定位")
    motion.sample(135.75*DT)
    _check(hooked.is_equal_approx(motion.weapon.global_transform), "起跳前亚帧不插值")
    motion.sample(123.75*DT)
    _check(vertical.is_equal_approx(motion.weapon.global_transform), "回身前亚帧不插值")
    motion.sample(265*DT)
    var inverted := motion.head.global_position
    motion.sample(227*DT)
    _check(motion.weapon.global_transform.is_equal_approx(moon_lock), "反向定位月下支点")
    _check(motion.head.global_position.distance_to(inverted) > 15.0, "只固定镰刀，人物继续翻转")
    motion.sample(94*DT)
    _check(motion.hips.global_transform.is_equal_approx(contact_pose), "倒放定位飞踢")
    motion.end_preview()
    _check(motion.weapon.transform.is_equal_approx(grip), "退出后恢复原刃面")
    _check(motion.holding_bone.transform.is_equal_approx(initial), "飞踢中断未复位")
    motion.begin_preview(RubyPetalBurst.REAPER)
    motion.sample(180*DT)
    motion.end_preview()
    _check(motion.skeleton.visible and hero.transform.is_equal_approx(original) and motion.holding_bone.transform.is_equal_approx(initial),"转场中断未复位")
    trial.free()
