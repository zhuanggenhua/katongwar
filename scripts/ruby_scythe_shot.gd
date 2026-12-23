class_name RubyScytheShot
extends Node
## 共用原骨架的射击表现；默认沿用展开EX，其他射击由场景选择原生动作与固定机械姿态。

const CLIP: StringName = &"ScytheShot"
const WEAPON_DRAW_LAYER: int = 128
const WeaponDirection = preload("res://scripts/weapon_direction_2d.gd")

@export var skeleton: Skeleton2D
@export var weapon: RubyWeaponTransform
@export var barrel: Node2D
@export var muzzle_local_offset: Vector2
@export var animation_name: StringName = CLIP
@export var weapon_pose_seconds: float = 0.0
@export var follow_native_grip: bool = true

var _preview_active: bool = false
var _fixed_hips_scale: Vector2
var _original_hips_z: int
var _pose_nodes: Array[Node2D] = []
var _saved_transforms: Array[Transform2D] = []
var attack_direction: Vector2 = Vector2.ZERO
var _weapon_direction: WeaponDirection = WeaponDirection.new()

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var hips: Bone2D = skeleton.get_node("Hips") as Bone2D
@onready var chest: Bone2D = skeleton.get_node("Hips/Chest") as Bone2D
@onready var head: Bone2D = skeleton.get_node("Hips/Chest/Head") as Bone2D
@onready var cape: Bone2D = skeleton.get_node("Hips/Chest/Cape") as Bone2D
@onready var holding_bone: Bone2D = skeleton.get_node("Sword") as Bone2D

func _ready() -> void:
    assert(skeleton != null and weapon != null and barrel != null,
        "展开镰刀射击必须绑定原骨架、机械武器及镰头枪管")
    _pose_nodes = [hips, chest, head, cape, holding_bone]
    player.root_node = player.get_path_to(skeleton)
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func begin_preview() -> void:
    if _preview_active:
        end_preview()
    _saved_transforms.clear()
    for node: Node2D in _pose_nodes:
        _saved_transforms.append(node.transform)
    _fixed_hips_scale = hips.scale
    _original_hips_z = hips.z_index
    _preview_active = true
    weapon.begin_preview()
    if weapon_pose_seconds > 0.0:
        weapon.sample(weapon_pose_seconds)
    hips.z_index = 0
    weapon.set_draw_layer(WEAPON_DRAW_LAYER)
    _sample_native(0.0)
    _weapon_direction.bind(holding_bone, skeleton)
    _weapon_direction.follow_native_grip = follow_native_grip
    # 枪轴由该枪态真实首发Barrel读取，分别校准；持械握点继续跟随当前原生pose。
    var firing_times: PackedFloat32Array = shot_times()
    assert(not firing_times.is_empty(), "射击方向校准缺少源开火时刻")
    _sample_native(firing_times[0])
    var barrel_axis: Vector2 = holding_bone.global_transform.affine_inverse().basis_xform(barrel.global_transform.x)
    _weapon_direction.register_pose(animation_name, barrel_axis)
    sample(0.0)

func end_preview() -> void:
    if not _preview_active:
        return
    _weapon_direction.restore()
    player.stop(true)
    for index: int in _pose_nodes.size():
        _pose_nodes[index].transform = _saved_transforms[index]
    hips.z_index = _original_hips_z
    weapon.end_preview()
    _preview_active = false

func duration() -> float:
    # 原生Animation.length可能以float32保存；源tick时钟避免ceil多采一帧。
    var animation: Animation = player.get_animation(animation_name)
    return float(animation.get_meta(&"source_total_ticks")) / float(animation.get_meta(&"source_fps"))

func supports_attack_direction(clip: StringName) -> bool:
    return clip == animation_name and player.has_animation(clip)

func sample(seconds: float) -> void:
    assert(_preview_active, "射击采样前必须先进入动作")
    _weapon_direction.restore()
    _sample_native(seconds)
    _weapon_direction.apply(attack_direction, animation_name)

func _sample_native(seconds: float) -> void:
    player.play(animation_name)
    player.seek(clampf(seconds, 0.0, duration()), true)
    player.pause()
    # 隔离外层Idle传入的呼吸缩放；只保持进入动作时现成身体的比例。
    hips.scale = _fixed_hips_scale
    if weapon_pose_seconds > 0.0:
        # 固定枪态不再执行收镰时的持械角抵消，后坐抬枪由本动作原关节驱动。
        weapon.pose.rotation = weapon.pose_angle

func shot_times() -> PackedFloat32Array:
    var animation: Animation = player.get_animation(animation_name)
    var ticks: PackedInt32Array = animation.get_meta(&"shot_ticks")
    var fps: float = float(animation.get_meta(&"source_fps"))
    var result: PackedFloat32Array = PackedFloat32Array()
    for tick: int in ticks:
        result.append(float(tick) / fps)
    return result

func muzzle_transform() -> Transform2D:
    var direction: Vector2 = barrel.global_transform.x.normalized()
    var handedness: float = -1.0 if barrel.global_transform.determinant() < 0.0 else 1.0
    var vertical: Vector2 = Vector2(-direction.y, direction.x) * handedness
    # 保留实际前口位置与镜像方向；独立特效不继承武器0.6的显示缩放。
    return Transform2D(direction, vertical, barrel.to_global(muzzle_local_offset))
