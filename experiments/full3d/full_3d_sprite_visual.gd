class_name Full3dSpriteVisual
extends Full3dVisual
## 原LayerLab CanvasItem姿势映射到朝相机平面；只负责表现，不运行LegionSoldier。
## 几何转换沿用 experiments/hybrid/actors.gd，原动作和贴图来自 native_scene。

const ATLAS: Texture2D = preload("res://assets/character_maker/atlas/parts.png")
const TRIANGLES: Array[int] = [0,1,2,0,2,3]
const CORNERS: Array[Vector2] = [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
## 原Character Maker、Visual=.6：Shadow透明轮廓中心x=.060007；
## Body不透明脚部在Idle/Walk/Run各121个原相位中的最大y=4.7434883。
## 固定接地锚覆盖原脚掌轮廓；不是逐帧bbox补高，原呼吸、步态和跳跃位移均保留。
const SOURCE_FOOT_ANCHOR: Vector2 = Vector2(0.060007,4.75)

var native_root: Node2D
var native_visual: Node2D
var parts: Array[Sprite2D] = []
var _native_shield: Sprite2D
var _native_shadow: Sprite2D
var _shield_active: bool = true
var _body_mesh: MeshInstance3D
var _shadow_mesh: MeshInstance3D
var _body_geometry: ArrayMesh = ArrayMesh.new()
var _shadow_geometry: ArrayMesh = ArrayMesh.new()
var _native_contacts: Dictionary[StringName,float] = {}
var _contact_time: float = INF
var _screen_facing: float = 1.0
var _heading: Vector3 = Vector3.RIGHT
var _view_basis: Basis = Basis.IDENTITY
var _pose_dirty: bool = true
var pose_rebuild_count: int = 0

func _ready() -> void:
    assert(profile != null and profile.native_scene != null,"2D原骨骼适配缺少角色场景")
    native_root = profile.native_scene.instantiate() as Node2D
    assert(native_root != null,"原角色场景必须是Node2D")
    # 必须在进入树前剥离业务；保留作者原Visual、AtlasTexture及AnimationPlayer层级。
    native_root.set_script(null)
    native_root.hide()
    add_child(native_root)
    native_visual = native_root.get_node("Visual") as Node2D
    animation = native_root.get_node("AnimationPlayer") as AnimationPlayer
    animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    _native_shield = native_root.get_node("Visual/HandLeft/Shield") as Sprite2D
    _native_shadow = native_root.get_node("Visual/Shadow") as Sprite2D
    for node: Node in native_visual.find_children("*","Sprite2D",true,false):
        var part: Sprite2D = node as Sprite2D
        if part != _native_shadow:
            parts.append(part)
    _make_instance_animations()
    _body_mesh = _make_cutout("NativeCharacter",_body_geometry)
    _shadow_mesh = _make_cutout("NativeGroundShadow",_shadow_geometry)
    (_shadow_mesh.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

func _process(_delta: float) -> void:
    # 暂停会战仍允许移动镜头；只更新朝相机几何，不偷偷推进原动画时钟。
    var camera: Camera3D = get_viewport().get_camera_3d()
    if _pose_dirty or (camera != null and not camera.global_basis.is_equal_approx(_view_basis)):
        _update_geometry()

func _make_cutout(node_name: String,geometry: ArrayMesh) -> MeshInstance3D:
    var result: MeshInstance3D = MeshInstance3D.new()
    result.name = node_name
    result.mesh = geometry
    result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var material: StandardMaterial3D = StandardMaterial3D.new()
    material.albedo_texture = ATLAS
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    material.alpha_scissor_threshold = 0.05
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
    result.material_override = material
    add_child(result)
    return result

func configure(value_team: int,phase: float) -> void:
    team = value_team
    _phase = fposmod(phase,1.0)
    _resume_locomotion()
    _update_geometry()

func face_direction(direction: Vector3,_delta: float) -> void:
    if _state != State.DEAD and Vector2(direction.x,direction.z).length_squared() > 0.0001:
        _heading = direction.normalized()
        _pose_dirty = true

func advance(delta: float) -> void:
    if delta <= 0.0:
        return
    var step: float = delta*_rate
    if _state != State.LOCOMOTION:
        step = minf(step,maxf(0.0,duration-_elapsed))
    animation.advance(step)
    if not _shield_active:
        _native_shield.hide()
    if _state != State.LOCOMOTION:
        _elapsed = minf(duration,_elapsed+step)
        if _state == State.ATTACK:
            if not _contact_sent and _elapsed >= _contact_time:
                _contact_sent = true
                attack_contact.emit()
            if _state == State.ATTACK and _elapsed >= duration:
                _state = State.LOCOMOTION
                _resume_locomotion()
                attack_finished.emit()
        elif _state == State.HIT and _elapsed >= duration:
            _state = State.LOCOMOTION
            _resume_locomotion()
    _pose_dirty = true

func play_attack(index: int = 0) -> float:
    if _state == State.DEAD:
        return 0.0
    var clip: StringName = profile.attack_clips[posmod(index,profile.attack_clips.size())]
    assert(_native_contacts.has(clip),"原攻击动作缺少实际命中/发射事件：%s" % clip)
    _state = State.ATTACK
    _contact_sent = false
    _play(clip)
    _contact_time = _native_contacts[clip]
    return duration

func play_hit() -> void:
    if _state == State.DEAD or _state == State.ATTACK or _state == State.HIT:
        return
    _state = State.HIT
    _play(profile.hit_clip)
    # 原2D采用原Stun前.22s短受击，不把素材2秒动画误作规则眩晕。
    duration = minf(duration,LegionSoldier.HIT_REACTION_DURATION)

func set_shield_active(active: bool) -> void:
    _shield_active = active
    if _native_shield != null:
        _native_shield.visible = active and _native_shield.texture != null
        _pose_dirty = true

func _resume_locomotion() -> void:
    var clip: StringName = profile.idle_clip
    _rate = lerpf(0.92,1.08,_phase)
    if _speed > 0.05:
        clip = profile.run_clip if _running else profile.walk_clip
        var reference: float = profile.stats.speed*(1.24 if _running else 0.81)*Full3dSquad.WORLD_SCALE
        _rate = clampf(_speed/reference*lerpf(0.91,1.09,_phase),0.69,1.30)
    if active_clip != clip:
        var rate: float = _rate
        _play(clip)
        _rate = rate
        animation.seek(_phase*duration,true)

func _play(clip: StringName) -> void:
    assert(animation.has_animation(clip),"LayerLab原场景缺少动作：%s" % clip)
    animation.play(&"RESET")
    animation.advance(0.0)
    _apply_native_appearance()
    active_clip = clip
    duration = animation.get_animation(clip).length
    _elapsed = 0.0
    _rate = 1.0
    animation.play(clip)
    animation.advance(0.0)
    _pose_dirty = true

func _apply_native_appearance() -> void:
    # 与原LegionSoldier._apply_appearance同一组作者部件及队色，不增加肢体/装备。
    for node: Node in native_visual.find_children("*","Sprite2D",true,false):
        var part: Sprite2D = node as Sprite2D
        part.visible = part.texture != null
    _native_shield.visible = _shield_active and _native_shield.texture != null
    native_root.get_node("Visual/Mount").hide()
    native_root.get_node("Visual/Tool_Fishing_Point").hide()
    (native_root.get_node("Visual/Body") as CanvasItem).self_modulate = Color(1,0.81,0.61,1)
    (native_root.get_node("Visual/Body/Head") as CanvasItem).self_modulate = Color(1,0.81,0.61,1)
    (native_root.get_node("Visual/Body/Head/Hair") as CanvasItem).self_modulate = Color(0.46,0.24,0.09,1)
    (native_root.get_node("Visual/Body/Chest") as CanvasItem).modulate = Color("a9dfff") if team == 0 else Color("ffa590")

func _make_instance_animations() -> void:
    var looping: Array[StringName] = [profile.idle_clip,profile.walk_clip,profile.run_clip]
    var used: Array[StringName] = looping.duplicate()
    used.append_array([&"RESET",profile.death_clip,profile.hit_clip])
    used.append_array(profile.attack_clips)
    var ranged: bool = profile.stats.role == TroopStats.Role.ARCHER
    for library_name: StringName in animation.get_animation_library_list():
        var source: AnimationLibrary = animation.get_animation_library(library_name)
        var local: AnimationLibrary = AnimationLibrary.new()
        for name_in_library: StringName in source.get_animation_list():
            if not used.has(name_in_library):
                continue
            var clip: Animation = source.get_animation(name_in_library).duplicate() as Animation
            var hit_time: float = INF
            var release_time: float = INF
            for track: int in range(clip.get_track_count()-1,-1,-1):
                if clip.track_get_type(track) != Animation.TYPE_METHOD:
                    continue
                for key: int in clip.track_get_key_count(track):
                    var event: Dictionary = clip.track_get_key_value(track,key)
                    var args: Array = event.get("args",[])
                    if event.get("method",&"") == &"on_native_event" and not args.is_empty():
                        if args[0] == "OnAttackHit":
                            hit_time = minf(hit_time,clip.track_get_key_time(track,key))
                        elif args[0] == "OnProjectileRelease":
                            release_time = minf(release_time,clip.track_get_key_time(track,key))
                # 本地副本移除方法轨，原资产只读；表现层只发送一次接触信号。
                clip.remove_track(track)
            var contact: float = release_time if ranged and release_time < INF else hit_time
            if contact < INF:
                _native_contacts[name_in_library] = contact
            clip.loop_mode = Animation.LOOP_LINEAR if looping.has(name_in_library) else Animation.LOOP_NONE
            local.add_animation(name_in_library,clip)
        animation.remove_animation_library(library_name)
        animation.add_animation_library(library_name,local)

func _update_geometry() -> void:
    if _body_mesh == null:
        return
    _pose_dirty = false
    pose_rebuild_count += 1
    var camera: Camera3D = get_viewport().get_camera_3d()
    var view_basis: Basis = camera.global_basis if camera != null else Basis.IDENTITY
    _view_basis = view_basis
    var screen_x: float = view_basis.x.dot(_heading)
    if absf(screen_x) > 0.06:
        _screen_facing = -1.0 if screen_x < 0.0 else 1.0
    native_visual.scale.x = absf(native_visual.scale.x)*_screen_facing
    var basis: Basis = global_basis.inverse()*view_basis
    _rebuild_mesh(_body_geometry,parts,basis,false)
    var shadow_parts: Array[Sprite2D] = [_native_shadow]
    _rebuild_mesh(_shadow_geometry,shadow_parts,basis,true)

func _rebuild_mesh(geometry: ArrayMesh,sprites: Array[Sprite2D],basis: Basis,ground: bool) -> void:
    var vertices: PackedVector3Array = PackedVector3Array()
    var uvs: PackedVector2Array = PackedVector2Array()
    var colors: PackedColorArray = PackedColorArray()
    var atlas_size: Vector2 = ATLAS.get_size()
    var factor: float = profile.canvas_to_world_scale*profile.model_scale
    var ground_right: Vector3 = Vector3(basis.x.x,0.0,basis.x.z).normalized()
    var ground_forward: Vector3 = Vector3(-ground_right.z,0.0,ground_right.x)
    for index: int in sprites.size():
        var part: Sprite2D = sprites[index]
        var texture: AtlasTexture = part.texture as AtlasTexture
        if texture == null or not part.visible:
            continue
        var color: Color = part.self_modulate*part.modulate
        var ancestor: CanvasItem = part.get_parent() as CanvasItem
        while ancestor != native_root:
            if not ancestor.visible:
                color.a = 0.0
                break
            color *= ancestor.modulate
            ancestor = ancestor.get_parent() as CanvasItem
        if color.a <= 0.01:
            continue
        var rect: Rect2 = part.get_rect()
        var pose: Transform2D = native_root.global_transform.affine_inverse()*part.global_transform
        for corner_index: int in TRIANGLES:
            var corner: Vector2 = CORNERS[corner_index]
            var pixel: Vector2 = pose*(rect.position+corner*rect.size)-Vector2(SOURCE_FOOT_ANCHOR.x*_screen_facing,SOURCE_FOOT_ANCHOR.y)
            var vertex: Vector3 = (ground_right*pixel.x+ground_forward*pixel.y)*factor+Vector3.UP*0.02 if ground else (basis.x*pixel.x-basis.y*pixel.y)*factor+basis.z*float(index)*0.0006
            vertices.append(vertex)
            var sample: Vector2 = Vector2(1.0-corner.x if part.flip_h else corner.x,1.0-corner.y if part.flip_v else corner.y)
            uvs.append((texture.region.position+Vector2(0.5,0.5)+sample*(texture.region.size-Vector2.ONE))/atlas_size)
            colors.append(color)
    geometry.clear_surfaces()
    if vertices.is_empty():
        return
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
