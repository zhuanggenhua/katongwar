class_name RubyPetalBurst
extends Node
## 原骨架的一次性回旋冲刺表现。位移与事件仅由原生动画的源时钟元数据驱动。

const CLIP: StringName = &"PetalBurst"
const FLOW: StringName = &"PetalBurstFlow"
const DANCE: StringName = &"PetalDance"
const RED_DANCE: StringName = &"PetalDanceRed"
const REAPER: StringName = &"RedReaper"
var _pose_clip: StringName = CLIP
const WEAPON_DRAW_LAYER: int = 128

@export var actor: Node2D
@export var skeleton: Skeleton2D
@export var weapon: RubyWeaponTransform
@export var direction: Vector2 = Vector2.RIGHT

var _preview_active: bool = false
var _actor_start: Vector2
var _motion_direction: Vector2
var _fixed_hips_scale: Vector2
var _fixed_weapon_scale: Vector2
var _original_hips_z: int
var _skeleton_visible: bool
var _pose_nodes: Array[Node2D] = []
var _saved_transforms: Array[Transform2D] = []

@onready var _blade_mount: Node2D = weapon.get_node("Pose/Mechanism/MovingScythePart")
@onready var _blade: Node2D = _blade_mount.get_node("BigScythPart")
@onready var _heel: Node2D = _blade_mount.get_node("BackScythePart")
@onready var _blade_joint: Node2D = _blade.get_node("scythe_top_2")
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var hips: Bone2D = skeleton.get_node("Hips") as Bone2D
@onready var chest: Bone2D = skeleton.get_node("Hips/Chest") as Bone2D
@onready var head: Bone2D = skeleton.get_node("Hips/Chest/Head") as Bone2D
@onready var cape: Bone2D = skeleton.get_node("Hips/Chest/Cape") as Bone2D
@onready var holding_bone: Bone2D = skeleton.get_node("Sword") as Bone2D

func _ready() -> void:
    assert(actor != null and skeleton != null and weapon != null,
        "花瓣爆发必须显式绑定角色、原骨架和机械武器")
    _pose_nodes = [hips, chest, head, cape, holding_bone, weapon, _blade, _heel]
    player.root_node = player.get_path_to(skeleton)
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func begin_preview(clip: StringName = CLIP) -> void:
    if _preview_active:
        end_preview()
    assert(clip in [CLIP, FLOW, DANCE, RED_DANCE, REAPER])
    _pose_clip = clip
    assert(not direction.is_zero_approx(), "冲刺方向不能为零")
    _saved_transforms.clear()
    for node: Node2D in _pose_nodes:
        _saved_transforms.append(node.transform)
    _actor_start = actor.position
    _motion_direction = direction.normalized()
    _fixed_hips_scale = hips.scale
    _fixed_weapon_scale = holding_bone.scale
    _original_hips_z = hips.z_index
    _skeleton_visible = skeleton.visible
    _preview_active = true
    weapon.begin_preview()
    if is_reaper():
        # 该动作的弯刃在握杆局部负 Y 侧，保留原持握骨方向和长度。
        var grip := weapon.transform
        grip.y = -grip.y
        weapon.transform = grip
    hips.z_index = 0
    weapon.set_draw_layer(WEAPON_DRAW_LAYER)
    sample(0.0)

func end_preview() -> void:
    if not _preview_active:
        return
    player.stop(true)
    for index: int in _pose_nodes.size():
        _pose_nodes[index].transform = _saved_transforms[index]
    hips.z_index = _original_hips_z
    skeleton.visible = _skeleton_visible
    actor.position = _actor_start
    weapon.end_preview()
    _preview_active = false

func is_flow() -> bool:
    return _pose_clip == FLOW

func crossing_distance() -> float:
    return offset_at_tick(contact_ticks()[0]).length()

func is_dance() -> bool:
    return _pose_clip == DANCE

func is_reaper() -> bool:
    return _pose_clip == REAPER

func is_red_dance() -> bool:
    return _pose_clip == RED_DANCE

func finisher_shots() -> PackedFloat32Array:
    var times := PackedFloat32Array()
    for event: Dictionary in event_times():
        if event.name == "开火":
            times.append(event.time)
    return times

func contact_ticks() -> PackedInt32Array:
    return _timing().get_meta(&"contact_ticks", PackedInt32Array())

func _timing() -> Animation:
    return player.get_animation(_pose_clip)

func duration() -> float:
    var animation: Animation = _timing()
    # 使用整数源tick，避免Animation.length的float32舍入增加采样帧。
    return float(animation.get_meta(&"source_total_ticks")) / float(animation.get_meta(&"source_fps"))

func sample(seconds: float) -> void:
    assert(_preview_active, "花瓣爆发采样前必须进入动作")
    var time: float = clampf(seconds, 0.0, duration())
    if is_flow():
        chest.transform = _saved_transforms[_pose_nodes.find(chest)]
    player.play(_pose_clip)
    player.seek(time, true)
    player.pause()
    if is_flow() and time >= 100.0 / 60.0 and time < 189.0 / 60.0:
        # Turn toward the delayed hits during the roll. The scythe keeps its own track.
        var pose := chest.transform
        pose.x = -pose.x
        chest.transform = pose
    # 外层通用Idle每帧会更新呼吸缩放；保持进入本动作时的认可比例。
    hips.scale = _fixed_hips_scale
    holding_bone.scale = _fixed_weapon_scale
    actor.position = _actor_start + _motion_direction * _displacement(time)
    if is_reaper():
        var tick := floori(time * 60.0 + 0.0001)
        _sample_turn_weapon(tick)
        skeleton.visible = _skeleton_visible and not ((tick >= 142 and tick < 202) or (tick >= 369 and tick < 393))

func _sample_turn_weapon(tick: int) -> void:
    # 这段只对持镰轨道使用逐帧曝光，身体与披风继续按源时间采样。
    if tick >= 102 and tick < 142:
        var clip := player.get_animation(REAPER)
        for property: String in ["position", "rotation"]:
            var track := clip.find_track(NodePath("Sword:" + property), Animation.TYPE_VALUE)
            var key := clip.track_find_key(track, tick / 60.0, Animation.FIND_MODE_APPROX)
            holding_bone.set(property, clip.track_get_key_value(track, key))
    for part: Node2D in [_blade, _heel]:
        part.transform = _saved_transforms[_pose_nodes.find(part)]
    if tick >= 124 and tick < 136:
        # 回身时以现有镰头连接点为轴压平刃面，不拉伸镰杆。
        var pivot := _blade.transform * _blade_joint.position
        var turn := Transform2D(deg_to_rad(-58.0), Vector2.ZERO)
        turn.origin = pivot - turn * pivot
        for part: Node2D in [_blade, _heel]:
            part.transform = turn * part.transform

func event_times() -> Array[Dictionary]:
    var animation: Animation = _timing()
    var fps: float = float(animation.get_meta(&"source_fps"))
    var source_events: Array = animation.get_meta(&"events")
    var result: Array[Dictionary] = []
    for event: Dictionary in source_events:
        result.append({"name": String(event["name"]), "time": float(event["tick"]) / fps})
    return result

func offset_at_tick(tick: float) -> Vector2:
    var timing := _timing()
    return _motion_direction * _displacement(tick / float(timing.get_meta(&"source_fps")))

func _displacement(seconds: float) -> float:
    var animation: Animation = _timing()
    var tick: float = seconds * float(animation.get_meta(&"source_fps"))
    var pixels_per_unit: float = float(animation.get_meta(&"world_pixels_per_unit"))
    var motions: Array = animation.get_meta(&"motions")
    var distance: float = 0.0
    for motion: Dictionary in motions:
        var progress: float = clampf((tick - float(motion["start_tick"])) /
            float(motion["duration_ticks"]), 0.0, 1.0)
        distance += float(motion["forward_units"]) * pixels_per_unit * progress
    return distance
