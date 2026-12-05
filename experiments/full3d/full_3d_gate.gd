class_name Full3dGate
extends Node3D
## 开闭原模型门扇；实际静态碰撞同时供物理与导航烘焙消费。

signal state_changed(open: bool)
signal close_rejected()

@export var navigation_region: NavigationRegion3D
@export var left_leaf: Node3D
@export var right_leaf: Node3D
@export var is_open: bool = true
@export var passage_bounds: AABB = AABB(Vector3(-4.0,-0.2,-3.9),Vector3(9.0,7.0,7.8))
@export_flags_3d_physics var occupant_mask: int = 2
var _rebake_pending: bool = false

func _ready() -> void:
    assert(navigation_region != null and left_leaf != null and right_leaf != null,"城门缺少作者绑定的导航和原门扇")
    _apply_pose()

func toggle() -> bool:
    return request_open(not is_open)

func request_open(value: bool) -> bool:
    if value == is_open:
        return true
    if not value and _occupied():
        close_rejected.emit()
        return false
    is_open = value
    _apply_pose()
    # 同一套真实碰撞烘焙；不另造与城门物理分离的导航捷径。
    if not _rebake_pending:
        _rebake_pending = true
        _rebake_after_physics.call_deferred()
    return true

func _rebake_after_physics() -> void:
    # STATIC_COLLIDERS读取PhysicsServer，须等变换实际同步，不能烘焙前一帧门姿态。
    await get_tree().physics_frame
    await get_tree().physics_frame
    navigation_region.bake_navigation_mesh(false)
    _rebake_pending = false
    state_changed.emit(is_open)

func _apply_pose() -> void:
    # 两片原网格的原点已经是作者铰链，不改位移、不猜新转轴。
    left_leaf.rotation.y = PI*0.5 if is_open else 0.0
    right_leaf.rotation.y = -PI*0.5 if is_open else 0.0

func _occupied() -> bool:
    var shape: BoxShape3D = BoxShape3D.new()
    shape.size = passage_bounds.size
    var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
    query.shape = shape
    query.transform = global_transform*Transform3D(Basis.IDENTITY,passage_bounds.get_center())
    query.collision_mask = occupant_mask
    query.collide_with_areas = false
    return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()
