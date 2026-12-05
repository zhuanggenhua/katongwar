class_name Full3dVisual
extends Node3D
## 仅驱动原GLB的骨骼和原装备；由会战时钟显式推进。

signal attack_contact()
signal attack_finished()

enum State { LOCOMOTION, ATTACK, HIT, DEAD }

@export var profile: Full3dUnitProfile

var active_clip: StringName
var duration: float = 0.0
var skeleton: Skeleton3D
var animation: AnimationPlayer
var model_root: Node3D
var team: int = 0
var _state: State = State.LOCOMOTION
var _phase: float = 0.0
var _speed: float = 0.0
var _running: bool = false
var _elapsed: float = 0.0
var _contact_sent: bool = false
var _rate: float = 1.0
var _shield_mesh: MeshInstance3D

func _ready() -> void:
    assert(profile != null and profile.model != null,"3D角色缺少作者模型配置")
    assert(profile.model_scale > 0.0 and profile.walk_reference_speed > 0.0 and profile.run_reference_speed > 0.0,"3D角色尺度及原动作脚速必须为正")
    model_root = profile.model.instantiate() as Node3D
    assert(model_root != null,"3D角色资源必须是Node3D")
    model_root.scale *= profile.model_scale
    add_child(model_root)
    var skeletons: Array[Node] = model_root.find_children("*","Skeleton3D",true,false)
    var players: Array[Node] = model_root.find_children("*","AnimationPlayer",true,false)
    assert(skeletons.size() == 1 and players.size() == 1,"3D角色必须有唯一原骨架和动画播放器")
    skeleton = skeletons[0] as Skeleton3D
    animation = players[0] as AnimationPlayer
    animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    _make_instance_animations()
    for mesh_name: String in profile.hidden_meshes:
        var mesh: MeshInstance3D = model_root.find_child(mesh_name,true,false) as MeshInstance3D
        assert(mesh != null,"原模型中不存在要隐藏的装备：%s" % mesh_name)
        mesh.hide()
    if profile.shield_mesh != &"":
        _shield_mesh = model_root.find_child(String(profile.shield_mesh),true,false) as MeshInstance3D
        assert(_shield_mesh != null,"盾牌配置未指向原模型中的独立网格")

func configure(value_team: int, phase: float) -> void:
    team = value_team
    _phase = fposmod(phase,1.0)
    _resume_locomotion()

func set_motion(velocity: Vector3, running: bool) -> void:
    _speed = Vector2(velocity.x,velocity.z).length()
    _running = running
    if _state == State.LOCOMOTION:
        _resume_locomotion()

func face_direction(direction: Vector3, delta: float) -> void:
    if _state == State.DEAD or Vector2(direction.x,direction.z).length_squared() < 0.0001:
        return
    # 作者角色正面为+Z，不能沿用Godot相机的-Z约定。
    rotation.y = rotate_toward(rotation.y,atan2(direction.x,direction.z),maxf(delta,0.0)*8.0)

func advance(delta: float) -> void:
    if delta <= 0.0:
        return
    var step: float = delta*_rate
    animation.advance(step)
    if _state == State.LOCOMOTION:
        return
    _elapsed = minf(duration,_elapsed+step)
    if _state == State.ATTACK:
        if not _contact_sent and _elapsed >= duration*profile.attack_contact_fraction:
            _contact_sent = true
            attack_contact.emit()
        if _state == State.ATTACK and _elapsed >= duration:
            _state = State.LOCOMOTION
            _resume_locomotion()
            attack_finished.emit()
    elif _state == State.HIT and _elapsed >= duration:
        _state = State.LOCOMOTION
        _resume_locomotion()

func play_attack(index: int = 0) -> float:
    if _state == State.DEAD:
        return 0.0
    assert(not profile.attack_clips.is_empty(),"3D角色未配置原攻击动作")
    _state = State.ATTACK
    _contact_sent = false
    _play(profile.attack_clips[posmod(index,profile.attack_clips.size())])
    return duration

func play_death() -> void:
    if _state == State.DEAD:
        return
    _state = State.DEAD
    _play(profile.death_clip)

func play_hit() -> void:
    # 接敌中的攻击不被受击动作打断，避免丢失已约定的命中事件。
    if _state == State.DEAD or _state == State.ATTACK or _state == State.HIT:
        return
    _state = State.HIT
    _play(profile.hit_clip)

func cancel_attack() -> void:
    if _state != State.ATTACK:
        return
    _state = State.LOCOMOTION
    _contact_sent = true
    _resume_locomotion()
    attack_finished.emit()

func set_shield_active(active: bool) -> void:
    if _shield_mesh != null:
        _shield_mesh.visible = active

func _resume_locomotion() -> void:
    var clip: StringName = profile.idle_clip
    _rate = 1.0
    if _speed > 0.05:
        clip = profile.run_clip if _running else profile.walk_clip
        var reference: float = profile.run_reference_speed if _running else profile.walk_reference_speed
        _rate = _speed/(reference*profile.model_scale)
    if active_clip != clip:
        var rate: float = _rate
        _play(clip)
        _rate = rate
        animation.seek(_phase*duration,true)

func _play(clip: StringName) -> void:
    assert(animation.has_animation(clip),"原模型缺少动作：%s" % clip)
    active_clip = clip
    duration = animation.get_animation(clip).length
    assert(duration > 0.0,"不能把静态姿势当作连续动作")
    _elapsed = 0.0
    _rate = 1.0
    animation.play(clip)
    animation.advance(0.0)

func _make_instance_animations() -> void:
    var looping: Array[StringName] = [profile.idle_clip,profile.walk_clip,profile.run_clip]
    var used: Array[StringName] = looping.duplicate()
    used.append_array([profile.death_clip,profile.hit_clip])
    used.append_array(profile.attack_clips)
    for library_name: StringName in animation.get_animation_library_list():
        var source: AnimationLibrary = animation.get_animation_library(library_name)
        var local: AnimationLibrary = AnimationLibrary.new()
        for name_in_library: StringName in source.get_animation_list():
            var full_name: StringName = name_in_library if library_name == &"" else StringName("%s/%s" % [library_name,name_in_library])
            if not used.has(full_name):
                continue
            var clip: Animation = source.get_animation(name_in_library).duplicate() as Animation
            clip.loop_mode = Animation.LOOP_LINEAR if looping.has(full_name) else Animation.LOOP_NONE
            local.add_animation(name_in_library,clip)
        animation.remove_animation_library(library_name)
        animation.add_animation_library(library_name,local)
