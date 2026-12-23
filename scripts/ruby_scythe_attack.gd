class_name RubyScytheAttack
extends Node
## 在现有英雄骨架上播放镰刀普攻；不拥有伤害规则，也不修改机械变形。

const CLIP: StringName = &"ScytheAttack"
const DOUBLE_CLIP: StringName = &"ScytheDoubleAttack"
const WEAPON_DRAW_LAYER: int = 128
const WeaponDirection = preload("res://scripts/weapon_direction_2d.gd")

@export var skeleton: Skeleton2D
@export var weapon: RubyWeaponTransform
@export var follow_native_grip: bool = true

var _clip: StringName = CLIP
var _fixed_hips_scale: Vector2
var _preview_active: bool = false
var _original_hips_z: int
var attack_direction: Vector2 = Vector2.ZERO
var _weapon_direction: WeaponDirection = WeaponDirection.new()
@onready var holding_bone: Bone2D = skeleton.get_node("Sword") as Bone2D

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var hips: Bone2D = skeleton.get_node("Hips") as Bone2D

func _ready() -> void:
    assert(skeleton != null and weapon != null, "镰刀普攻必须绑定现有骨架与机械武器")
    player.root_node = player.get_path_to(skeleton)
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func begin_preview(clip: StringName = CLIP) -> void:
    assert(player.has_animation(clip), "未登记的镰刀普攻动画：" + String(clip))
    if _preview_active:
        end_preview()
    _original_hips_z = hips.z_index
    _preview_active = true
    _clip = clip
    if _clip == DOUBLE_CLIP:
        _fixed_hips_scale = hips.scale
    # 沿用同一套展开分件。只在进入时固定机械姿态，不在挥斩中变形。
    weapon.begin_preview()
    # 整把武器始终在角色前方，头脸不参与遮挡；保留机械内部排序。
    hips.z_index = 0
    weapon.set_draw_layer(WEAPON_DRAW_LAYER)
    _sample_native(0.0)
    _weapon_direction.bind(holding_bone, skeleton)
    _weapon_direction.follow_native_grip = follow_native_grip
    # 两段原动作都朝源RIGHT挥斩；保留源持械握点位置，仅绕它定向装备，不杜撰命中帧。
    var source_facing_axis: Vector2 = holding_bone.transform.affine_inverse().basis_xform(Vector2.RIGHT)
    _weapon_direction.register_pose(_clip, source_facing_axis)
    sample(0.0)

func end_preview() -> void:
    if not _preview_active:
        return
    _weapon_direction.restore()
    player.stop(true)
    hips.z_index = _original_hips_z
    weapon.end_preview()
    _preview_active = false

func duration() -> float:
    return player.get_animation(_clip).length

func supports_attack_direction(clip: StringName) -> bool:
    return clip in [CLIP, DOUBLE_CLIP] and player.has_animation(clip)

func sample(seconds: float) -> void:
    _weapon_direction.restore()
    _sample_native(seconds)
    _weapon_direction.apply(attack_direction, _clip)

func _sample_native(seconds: float) -> void:
    player.play(_clip)
    player.seek(clampf(seconds, 0.0, duration()), true)
    player.pause()
    if _clip == DOUBLE_CLIP:
        # 英雄原Idle会在采样前传入呼吸缩放；新攻击保持进入时的原绑定比例。
        hips.scale = _fixed_hips_scale
