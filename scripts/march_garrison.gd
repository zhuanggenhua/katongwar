extends Node3D
## 大地图的驻军表现。SMM 配置提供动作名与步速，stats.visual_scene 指向当前兵种的正式角色。
## 只向原 AnimationPlayer 查询姿态，既不运行战斗脚本，也不修改共享资源。

@export var guard: Full3dUnitProfile
@export var archer: Full3dUnitProfile
@export var spear: Full3dUnitProfile
@export var raider: Full3dUnitProfile
@export_range(1.0, 100.0) var run_distance: float = 10.0

# 现有 Character Maker 的 Visual 缩放为 0.6，脚掌轮廓最下沿在 4.7435。
# 固定锚点保留原动画的起伏，不用每帧包围盒重新贴地。
const FOOT := Vector2(0.060007, 4.75)
const SAMPLE_HZ := 60.0
# 城门镜头中统一缩放人物与脚下投影，保持各兵种的身高比例。
const GARRISON_SCALE := 0.87
# 按原图集不透明轮廓校准站姿约 1.7 米。各动作共用兵种的固定等比缩放。
const HEIGHT_SCALE: Dictionary[TroopStats.Role, float] = {
    TroopStats.Role.GUARD: 1.17,
    TroopStats.Role.ARCHER: 1.20,
    TroopStats.Role.SPEAR: 1.28,
    TroopStats.Role.RAIDER: 1.37,
}
const CORNERS: Array[Vector2] = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const TRIANGLES: Array[int] = [0, 1, 2, 0, 2, 3]

class Poses:
    var frames: Array[ArrayMesh] = []
    var shadow: ArrayMesh
    var duration: float
    var grip:=PackedVector2Array()

class Soldier extends Node3D:
    var body: MeshInstance3D
    var poses: Poses
    var start: Vector3
    var patrol: Vector3
    var facing: float
    var phase: float
    var travel_time: float
    var elapsed: float = 0.0
    var frame: int = -1

    func update_pose(delta: float, camera: Transform3D) -> void:
        var view := camera.basis
        elapsed += delta
        if travel_time > 0.0:
            var leg: float = fposmod(elapsed / travel_time, 2.0)
            position = start + patrol * (1.0 - absf(leg - 1.0))
            if not is_zero_approx(patrol.x):
                facing = signf(patrol.x) * (1.0 if leg < 1.0 else -1.0)
        # 只镜像屏幕横轴，层叠深度、脚点和地面投影保持不变。
        var orientation := facing * (-1.0 if view.x.x < 0.0 else 1.0)
        if travel_time > 0.0 and is_zero_approx(patrol.x):
            orientation = signf(patrol.dot(view.x)) * (1.0 if fposmod(elapsed / travel_time, 2.0) < 1.0 else -1.0)
        var up := view.y
        if start.y > 0.0 and camera.origin.y > position.y + 1.0:
            # 沿脚点到镜头的射线补足世界高度，避免俯视时头部倒进垛口。
            # 射线经过各自的脚点，画面边缘的头盔也不会向外倾倒。
            var ray := camera.origin - position
            up += ray * ((1.0 - up.y) / ray.y)
        body.basis = Basis(view.x * (-1.0 if orientation < 0 else 1.0), up, view.z)
        var t: float = fposmod(phase + elapsed / poses.duration, 1.0)
        var next: int = mini(floori(t * poses.frames.size()), poses.frames.size() - 1)
        if frame != next:
            frame = next
            body.mesh = poses.frames[frame]

var _clips: Dictionary[String, Poses] = {}
var _soldiers: Array[Soldier] = []

func _ready() -> void:
    process_priority = 100 # 在主镜头平移、俯仰之后更新
    process_mode = Node.PROCESS_MODE_ALWAYS

func spawn(kind: String, foot: Vector3, facing: float, patrol: Vector3 = Vector3.ZERO, stowed := false) -> Node3D:
    var profile: Full3dUnitProfile
    match kind:
        "guard": profile = guard
        "archer": profile = archer
        "spear": profile = spear
        "raider": profile = raider
    if profile == null or profile.stats == null or profile.stats.visual_scene == null:
        push_error("驻军兵种未绑定对应配置或角色场景：" + kind)
        return null
    var length: float = patrol.length()
    var run: bool = length >= run_distance
    var clip: StringName = profile.idle_clip
    if length > 0.0:
        clip = profile.run_clip if run else profile.walk_clip
    var key: String = kind + "/" + String(clip) + ("/stowed" if stowed else "")
    if not _clips.has(key):
        var poses: Poses = _sample(profile, clip, stowed)
        if poses == null:
            return null
        _clips[key] = poses
    var speed := profile.run_reference_speed if run else profile.walk_reference_speed
    return _place(kind,foot,facing,_clips[key],patrol,length/speed if length>0 else 0.)

func _place(kind: String, foot: Vector3, facing: float, poses: Poses, patrol:=Vector3.ZERO, travel_time:=0.) -> Soldier:
    var unit := Soldier.new()
    unit.name = kind + str(_soldiers.size())
    unit.start = foot
    unit.position = foot
    unit.patrol = patrol
    unit.facing = -1.0 if facing < 0.0 else 1.0
    unit.poses = poses
    unit.phase = fposmod(_soldiers.size() * 0.618034, 1.0)
    unit.travel_time = travel_time
    unit.body = _mesh_node("Body")
    unit.add_child(unit.body)
    var shadow: MeshInstance3D = _mesh_node("Shadow")
    shadow.mesh = unit.poses.shadow
    unit.add_child(shadow)
    add_child(unit)
    unit.update_pose(0.0, _camera_transform())
    _soldiers.append(unit)
    return unit

func _mesh_node(label: String) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name = label
    mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return mesh

func _camera_transform() -> Transform3D:
    var camera: Camera3D = get_viewport().get_camera_3d()
    return global_transform.affine_inverse() * camera.global_transform.orthonormalized() if camera else Transform3D.IDENTITY

func _process(delta: float) -> void:
    var view := _camera_transform()
    var dt: float = 0.0 if get_tree().paused else delta
    for i: int in range(_soldiers.size() - 1, -1, -1):
        if not is_instance_valid(_soldiers[i]):
            _soldiers.remove_at(i)
        else:
            _soldiers[i].update_pose(dt, view)

func _sample(profile: Full3dUnitProfile, clip: StringName, stowed := false, costume:=Callable()) -> Poses:
    var source := profile.stats.visual_scene.instantiate() as Node2D
    source.set_script(null)
    source.hide()
    add_child(source)
    var player := source.get_node("AnimationPlayer") as AnimationPlayer
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    if not player.has_animation(clip) or not player.has_animation(&"RESET"):
        push_error("角色缺少动作或默认姿势：" + String(clip))
        source.free()
        return null
    player.play(&"RESET")
    player.seek(0.0, true, true)
    var visual := source.get_node("Visual") as Node2D
    var shadow := visual.get_node("Shadow") as Sprite2D
    var right := visual.get_node("HandRight")
    var left := visual.get_node("HandLeft")
    var parts: Array[Sprite2D] = []
    for node: Node in visual.find_children("*", "Sprite2D", true, false):
        var part := node as Sprite2D
        part.visible = part.texture != null
        if stowed and (right.is_ancestor_of(part) or left.is_ancestor_of(part)):
            continue
        if part != shadow:
            parts.append(part)
    # 与 LegionSoldier 的原始装备槽、肤色和阵营色保持一致。
    var shield := visual.get_node("HandLeft/Shield") as Sprite2D
    shield.visible = profile.stats.shield > 0.0 and shield.texture != null
    visual.get_node("Mount").visible = profile.stats.is_mounted()
    visual.get_node("Tool_Fishing_Point").hide()
    visual.get_node("Body").self_modulate = Color(1, 0.81, 0.61)
    visual.get_node("Body/Head").self_modulate = Color(1, 0.81, 0.61)
    visual.get_node("Body/Head/Hair").self_modulate = Color(0.46, 0.24, 0.09)
    var enemy: bool = profile.stats.role == TroopStats.Role.RAIDER
    visual.get_node("Body/Chest").modulate = Color("ffa590" if enemy else "a9dfff")
    var atlas: Texture2D = (shadow.texture as AtlasTexture).atlas
    var grip: Node2D
    var after_seek:=Callable()
    var sheet:=atlas
    if costume.is_valid():
        after_seek=costume.call(visual,parts)
        grip=left.get_node("Sub_Item")
        sheet=(parts[0].texture as AtlasTexture).atlas
    var material: StandardMaterial3D = _material(sheet, false)
    var result := Poses.new()
    player.play(clip)
    result.duration = player.current_animation_length
    var count: int = maxi(1, roundi(result.duration * SAMPLE_HZ))
    var factor: float = profile.canvas_to_world_scale * profile.model_scale * HEIGHT_SCALE[profile.stats.role] * GARRISON_SCALE
    for i: int in count:
        player.seek(result.duration * i / count, true, true)
        if after_seek.is_valid(): after_seek.call(float(i)/count)
        if grip:
            var socket: Vector2=source.to_local(grip.global_position)-FOOT
            result.grip.append(Vector2(socket.x,-socket.y)*factor)
        result.frames.append(_mesh(source, parts, factor, material, false))
    result.shadow = _mesh(source, [shadow], factor, _material(atlas, true), true)
    source.free()
    return result

func _material(atlas: Texture2D, ground: bool) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_texture = atlas
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.disable_fog = true
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if ground else BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    mat.alpha_scissor_threshold = 0.4
    return mat

func _mesh(source: Node2D, parts: Array[Sprite2D], factor: float, mat: StandardMaterial3D, ground: bool) -> ArrayMesh:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_material(mat)
    var size: Vector2 = mat.albedo_texture.get_size()
    var layer: int = 0
    for part: Sprite2D in parts:
        var tex := part.texture as AtlasTexture
        if tex == null or not part.visible:
            continue
        var color: Color = part.self_modulate * part.modulate
        var parent := part.get_parent() as CanvasItem
        while parent != source:
            if not parent.visible:
                color.a = 0.0
                break
            color *= parent.modulate
            parent = parent.get_parent() as CanvasItem
        if color.a <= 0.01:
            continue
        var pose: Transform2D = source.global_transform.affine_inverse() * part.global_transform
        var rect: Rect2 = part.get_rect()
        for index: int in TRIANGLES:
            var corner: Vector2 = CORNERS[index]
            var uv := Vector2(1.0 - corner.x if part.flip_h else corner.x, 1.0 - corner.y if part.flip_v else corner.y)
            surface.set_uv((tex.region.position + Vector2(0.5, 0.5) + uv * (tex.region.size - Vector2.ONE)) / size)
            surface.set_color(color)
            var p: Vector2 = (pose * (rect.position + rect.size * corner) - FOOT) * factor
            surface.add_vertex(Vector3(p.x, 0.022, p.y) if ground else Vector3(p.x, -p.y, 0.001 * layer))
        layer += 1
    return surface.commit()
