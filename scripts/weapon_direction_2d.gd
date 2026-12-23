class_name WeaponDirection2D
extends RefCounted
## 对原动画求值后的武器根追加可逆方向变换；不拥有角色、动作或战斗规则。

var vertical_offset: Vector2 = Vector2.ZERO
## 英雄持械骨已随原身体动作移动时，仅转动当前握点周围的装备；默认保留刺击轨迹定向。
var follow_native_grip: bool = false
var rest_grip: Vector2
var applied: bool = false
var _weapon: Node2D
var _frame: Node2D
var _local_grip: Vector2
var _native_pose: Transform2D
var _native_rotation: float
var _native_scale: Vector2
var _native_skew: float
var _reference_axes: Dictionary[StringName, float] = {}

func bind(weapon: Node2D, frame: Node2D, grip: Vector2 = Vector2.ZERO) -> void:
    restore()
    assert(weapon != null and frame != null, "武器定向必须绑定实际武器根及稳定角色坐标")
    _weapon = weapon
    _frame = frame
    _local_grip = grip
    rest_grip = weapon.transform * grip
    _reference_axes.clear()

## 在原动作参考相位求值后登记；axis是该装备的功能轴，不是角色身体朝向。
func register_pose(key: StringName, axis: Vector2 = Vector2.RIGHT) -> void:
    assert(is_instance_valid(_weapon) and not axis.is_zero_approx(), "武器定向缺少有效挂点或功能轴")
    _reference_axes[key] = _weapon.transform.basis_xform(axis).angle()

func supports(key: StringName) -> bool:
    return is_instance_valid(_weapon) and is_instance_valid(_frame) and _reference_axes.has(key)

## 只读相位快照；所有点与绘制使用同一reference局部坐标，不求值或还原动画。
func debug_snapshot(reference: Node2D) -> Dictionary:
    if not is_instance_valid(_weapon) or not is_instance_valid(_frame) or not is_instance_valid(reference):
        return {}
    var parent: Node2D = _weapon.get_parent() as Node2D
    if parent == null:
        return {}
    var native: Transform2D = _native_pose if applied else _weapon.transform
    var pivot: Vector2 = native * _local_grip if follow_native_grip else rest_grip
    var mounted_pivot: Vector2 = _weapon.transform * (native.affine_inverse() * pivot) if applied else pivot
    var to_reference: Transform2D = reference.global_transform.affine_inverse() * parent.global_transform
    var points: Dictionary = {
        "parent": to_reference * Vector2.ZERO,
        "pivot": to_reference * pivot,
        "mountedPivot": to_reference * mounted_pivot,
        "nativeGrip": to_reference * (native * _local_grip),
        "grip": to_reference * (_weapon.transform * _local_grip),
        "weaponOrigin": to_reference * _weapon.position,
    }
    var frame: Dictionary = {}
    for key: String in points:
        var point: Vector2 = points[key]
        frame[key] = [point.x, point.y]
    return {"binding": {"weapon": String(reference.get_path_to(_weapon)),
        "parent": String(reference.get_path_to(parent)), "frame": String(reference.get_path_to(_frame)),
        "mode": "native_grip" if follow_native_grip else "rest_grip",
        "localGrip": [_local_grip.x, _local_grip.y],
        "verticalOffset": [vertical_offset.x, vertical_offset.y]}, "frame": frame}

## 解析绘制模型的适用条件；普通apply本身仍支持可逆的非均匀父变换。
func uses_uniform_direction_space() -> bool:
    if not is_instance_valid(_weapon) or not is_instance_valid(_frame):
        return false
    var parent: Node2D = _weapon.get_parent() as Node2D
    return parent != null and _uniform_basis(parent.global_transform) and _uniform_basis(_frame.global_transform)

static func _uniform_basis(transform: Transform2D) -> bool:
    var x_length: float = transform.x.length()
    var y_length: float = transform.y.length()
    return x_length > 0.00001 and y_length > 0.00001 and is_equal_approx(x_length, y_length) \
        and absf(transform.x.dot(transform.y) / (x_length * y_length)) < 0.00001

func restore() -> void:
    if applied:
        if is_instance_valid(_weapon):
            # Bone2D源曲线常只写rotation/position。恢复原缓存分量，避免矩阵反复
            # 分解后把舍入后的scale带进下一帧并累计缩放误差。
            _weapon.position = _native_pose.origin
            _weapon.rotation = _native_rotation
            _weapon.scale = _native_scale
            _weapon.skew = _native_skew
        applied = false

func apply(world_direction: Vector2, key: StringName) -> void:
    restore()
    if world_direction.is_zero_approx() or not supports(key):
        return
    var parent: Node2D = _weapon.get_parent() as Node2D
    var inverse_parent: Transform2D = parent.global_transform.affine_inverse()
    var local_direction: Vector2 = inverse_parent.basis_xform(world_direction).normalized()
    var rotation_delta: float = local_direction.angle() - _reference_axes[key]
    var stance_direction: Vector2 = _frame.global_transform.affine_inverse().basis_xform(world_direction).normalized()
    var offset_world: Vector2 = _frame.global_transform.basis_xform(vertical_offset) * stance_direction.y * stance_direction.y
    if is_zero_approx(rotation_delta) and offset_world.is_zero_approx():
        return # 原正面就是目标方向时，不重写原矩阵及其分量缓存。
    var rotation_only: Transform2D = Transform2D(rotation_delta, Vector2.ZERO)
    var pivot: Vector2 = _weapon.transform * _local_grip if follow_native_grip else rest_grip
    var correction: Transform2D = Transform2D(rotation_delta, pivot - rotation_only * pivot)
    _native_pose = _weapon.transform
    _native_rotation = _weapon.rotation
    _native_scale = _weapon.scale
    _native_skew = _weapon.skew
    _weapon.transform = correction * _native_pose
    _weapon.position += inverse_parent.basis_xform(offset_world)
    applied = true

static func contact_time(clip: Animation, event_name: StringName, fallback: StringName = &"") -> float:
    for track: int in clip.get_track_count():
        if clip.track_get_type(track) != Animation.TYPE_METHOD:
            continue
        for key: int in clip.track_get_key_count(track):
            var event: Dictionary = clip.track_get_key_value(track, key)
            var args: Array = event.get("args", [])
            if not args.is_empty() and StringName(args[0]) == event_name:
                return clip.track_get_key_time(track, key)
    return contact_time(clip, fallback) if fallback != &"" else -1.0
