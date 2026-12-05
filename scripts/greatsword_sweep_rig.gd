extends Node2D
## 英雄的骨骼表现。接触事件由英雄的战斗动画播放器提供。

const SWEEP: StringName = &"WaistSweep"
const RIG_SCALE: float = 0.6
const FRONT_BOOT: Vector2 = Vector2(14.0, -3.0)
const REAR_BOOT: Vector2 = Vector2(-13.0, -3.0)
const REAR_TOE: Vector2 = Vector2(8.0, 3.0)
const CUT_START: float = 0.413
const CUT_END: float = 0.565
const EDGE_SAMPLE_COUNT: int = 20
const EDGE_LIFETIME: float = 0.072
const EDGE_INSIDE: Vector2 = Vector2(49.0, 10.0)
const EDGE_OUTSIDE: Vector2 = Vector2(66.0, 4.5)

@export var chest_turn: float = 0.0
@export var blade_lead: float = 0.80045376
@export var grip_offset: Vector2 = Vector2(-27.892592, 6.588375)
@export var lead_step: Vector2 = Vector2.ZERO
@export var legacy_cut_trail: bool = true

var _cut_inside: PackedVector2Array = PackedVector2Array()
var _cut_outside: PackedVector2Array = PackedVector2Array()
var _pose_time: float = 0.0
var _facing_left: bool = false
var _ready_blade_angle: float = 0.0

@onready var skeleton: Skeleton2D = $Skeleton2D
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var hips: Bone2D = $Skeleton2D/Hips
@onready var chest: Bone2D = $Skeleton2D/Hips/Chest
@onready var head: Bone2D = $Skeleton2D/Hips/Chest/Head
@onready var cape: Bone2D = $Skeleton2D/Hips/Chest/Cape
@onready var sword: Bone2D = $Skeleton2D/Sword
@onready var blade: Sprite2D = $Skeleton2D/Sword/Projection/SlabSword
@onready var front_leg: Bone2D = $Skeleton2D/Hips/FrontLeg
@onready var lead_boot: Bone2D = $Skeleton2D/Hips/FrontLeg/Lower/Contact
@onready var rear_leg: Bone2D = $Skeleton2D/Hips/RearLeg

func _ready() -> void:
    player.play(SWEEP)
    _sample_cut_edge()
    pose_at(0.0, false)
    _ready_blade_angle = sword.rotation

func ready_blade_angle() -> float:
    return _ready_blade_angle

func blade_edge_world() -> PackedVector2Array:
    return PackedVector2Array([blade.to_global(EDGE_INSIDE), blade.to_global(EDGE_OUTSIDE)])

func pose_at(seconds: float, facing_left: bool) -> void:
    _seek_pose(seconds, facing_left)
    head.position.x = head.rest.origin.x + sin(chest_turn) * 6.0
    _pose_sword(_pose_time)

    var rear_heel_lift: float = smoothstep(0.35, 1.1, chest_turn) * 0.27
    var rear_step: Vector2 = REAR_TOE - REAR_TOE.rotated(rear_heel_lift)
    _pose_legs(lead_step, rear_step, rear_heel_lift)

func pose_whirlwind(turn: float, stance: float, facing_left: bool) -> void:
    _seek_pose(0.0, facing_left)
    var rotation_progress: float = turn * TAU
    var angle: float = _ready_blade_angle + rotation_progress
    var direction: Vector2 = Vector2.from_angle(angle)

    # 重心先落在近侧脚，换脚时跨过身体，再回到待机站姿。
    var weight_on_rear: float = smoothstep(0.17, 0.42, turn) * (1.0 - smoothstep(0.62, 0.91, turn))
    hips.position += Vector2(lerpf(6.0, -7.0, weight_on_rear), 4.0 + 2.0 * weight_on_rear) * stance
    hips.rotation = (sin(rotation_progress + 0.48) * 0.22 - 0.10) * stance
    chest.rotation = (sin(rotation_progress - 0.30) * 0.15 - 0.06) * stance
    head.rotation = -(hips.rotation + chest.rotation) * 0.55
    head.scale.x = -1.0 if direction.x < 0.0 else 1.0
    cape.rotation = sin(rotation_progress - 0.68) * 0.23 * stance

    var grip: Vector2 = Vector2(9.0 * direction.x, 5.0 * direction.y + 6.0)
    sword.position = _on_rig(chest, grip_offset.lerp(grip, stance))
    sword.rotation = angle
    sword.z_index = -3 if direction.y < 0.0 else 0

    # 后脚落地后，前脚才离地。回收时保留一只脚作为支点。
    var rear_step_out: float = smoothstep(0.04, 0.33, turn)
    var rear_step_back: float = smoothstep(0.71, 0.98, turn)
    var front_step_out: float = smoothstep(0.35, 0.68, turn) * stance
    var rear_step: Vector2 = Vector2(-7.0 * (rear_step_out - rear_step_back), -5.0 * (sin(PI * rear_step_out) + sin(PI * rear_step_back)))
    var front_step: Vector2 = Vector2(6.0 * front_step_out, -5.0 * sin(PI * front_step_out))
    _pose_legs(front_step, rear_step, 0.0)

func pose_locomotion(facing_left: bool, body_pose: Transform2D, head_pose: Transform2D, walk_phase: float) -> void:
    _seek_pose(0.0, facing_left)
    hips.position = body_pose.origin - chest.rest.origin
    hips.rotation = body_pose.get_rotation()
    head.position = head_pose.origin
    head.rotation = head_pose.get_rotation()
    _pose_sword(0.0)

    var front_step: Vector2 = Vector2.ZERO
    var rear_step: Vector2 = Vector2.ZERO
    if walk_phase >= 0.0:
        var angle: float = walk_phase * TAU
        var reach: float = sin(angle) * 6.0
        var lift: float = cos(angle) * 3.0
        front_step = Vector2(reach, -maxf(lift, 0.0))
        rear_step = Vector2(-reach, minf(lift, 0.0))
    _pose_legs(front_step, rear_step, 0.0)

func _seek_pose(seconds: float, facing_left: bool) -> void:
    _pose_time = clampf(seconds, 0.0, player.current_animation_length)
    _facing_left = facing_left
    skeleton.scale = Vector2(-RIG_SCALE if facing_left else RIG_SCALE, RIG_SCALE)
    head.scale.x = 1.0
    sword.z_index = 0
    player.seek(_pose_time, true, true)
    queue_redraw()

func _pose_legs(front_step: Vector2, rear_step: Vector2, rear_heel_lift: float) -> void:
    _pose_limb(rear_leg, _on_rig(hips, Vector2(-6.0, 0.0)), REAR_BOOT + rear_step, 10.0, 8.0, -1.0, rear_heel_lift)
    _pose_limb(front_leg, _on_rig(hips, Vector2(7.0, 0.0)), FRONT_BOOT + front_step, 10.0, 8.0, -1.0, -front_step.y * 0.10)
    lead_boot.z_index = 2 if front_step.x > 3.0 else 0

func _pose_sword(time: float) -> void:
    sword.position = _on_rig(chest, grip_offset)
    var heading: float = chest_turn + blade_lead
    var across: float = cos(heading)
    var depth: float = 1.0 - absf(across)
    var cut_plane: float = smoothstep(0.32, 0.41, time) * (1.0 - smoothstep(0.61, 0.82, time))
    var pitch: float = lerpf(0.26 + 0.10 * depth * depth, 0.48, cut_plane)
    var axis: Vector2 = Vector2(across, pitch * sin(heading))
    sword.rotation = axis.angle()

func _sample_cut_edge() -> void:
    for index: int in range(EDGE_SAMPLE_COUNT):
        var time: float = lerpf(CUT_START, CUT_END, float(index) / float(EDGE_SAMPLE_COUNT - 1))
        player.seek(time, true, true)
        _pose_sword(time)
        _cut_inside.append(to_local(blade.to_global(EDGE_INSIDE)))
        _cut_outside.append(to_local(blade.to_global(EDGE_OUTSIDE)))

func _draw() -> void:
    if not legacy_cut_trail or _pose_time < CUT_START or _pose_time > CUT_END + EDGE_LIFETIME:
        return
    var mirror: Vector2 = Vector2(-1.0 if _facing_left else 1.0, 1.0)
    var interval: float = (CUT_END - CUT_START) / float(EDGE_SAMPLE_COUNT - 1)
    for index: int in range(1, EDGE_SAMPLE_COUNT):
        var sample_time: float = CUT_START + float(index) * interval
        var age: float = _pose_time - sample_time
        if age < 0.0 or age >= EDGE_LIFETIME:
            continue
        var alpha: float = 0.52 * (1.0 - age / EDGE_LIFETIME)
        draw_colored_polygon(PackedVector2Array([
            _cut_inside[index - 1] * mirror, _cut_outside[index - 1] * mirror,
            _cut_outside[index] * mirror, _cut_inside[index] * mirror,
        ]), Color(0.88, 0.93, 0.98, alpha))

func _on_rig(node: Node2D, point: Vector2 = Vector2.ZERO) -> Vector2:
    return skeleton.to_local(node.to_global(point))

func _pose_limb(upper: Bone2D, start: Vector2, end: Vector2, upper_length: float, lower_length: float, bend: float, end_angle: float) -> void:
    var lower: Bone2D = upper.get_node(^"Lower")
    var contact: Bone2D = lower.get_node(^"Contact")
    var line: Vector2 = end - start
    var span: float = maxf(line.length(), 0.01)
    var normal: Vector2 = line / span
    # 两节骨骼闭合至目标。超出原跨度时只拉直，不释放足底或握点。
    var solve_span: float = clampf(span, absf(upper_length - lower_length) + 0.01, upper_length + lower_length)
    var along: float = (upper_length * upper_length - lower_length * lower_length + solve_span * solve_span) / (2.0 * solve_span)
    var offset: float = sqrt(maxf(0.0, upper_length * upper_length - along * along))
    var joint: Vector2 = start + normal * (along * span / solve_span) + normal.orthogonal() * offset * bend
    _set_bone(upper, start, (joint - start).angle())
    _set_bone(lower, joint, (end - joint).angle())
    _set_bone(contact, end, end_angle)
    upper.get_node(^"Panel").scale.x = start.distance_to(joint) / upper_length
    lower.get_node(^"Panel").scale.x = joint.distance_to(end) / lower_length

func _set_bone(bone: Bone2D, point: Vector2, angle: float) -> void:
    var parent: Node2D = bone.get_parent() as Node2D
    bone.transform = parent.global_transform.affine_inverse() * skeleton.global_transform * Transform2D(angle, point)
