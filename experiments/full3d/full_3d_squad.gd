class_name Full3dSquad
extends RefCounted
## 一支3D编队的运行状态；内容配置与角色表现由profile和unit消费。

const WORLD_SCALE: float = 0.055

var id: int = 0
var team: int = 0
var profile: Full3dUnitProfile
var units: Array[Full3dUnit] = []
var center: Vector3 = Vector3.ZERO
var destination: Vector3 = Vector3.ZERO
var front: Vector3 = Vector3.RIGHT
var desired_front: Vector3 = Vector3.RIGHT
var columns: int = 3
var travel_columns: int = 0
var layout_count: int = 0
var wide_clear_time: float = 0.0
var selected: bool = false
var morale: float = 100.0
var routing: bool = false
var withdrawn: bool = false
var target: Full3dSquad
var order_text: String = "待命"
var path: PackedVector3Array = PackedVector3Array()
var repath_time: float = 0.0
var navigation_revision: int = -1
var force_move: bool = false

func living_count() -> int:
    var count: int = 0
    for unit: Full3dUnit in units:
        if unit.alive:
            count += 1
    return count

func order(point: Vector3, facing: Vector3 = Vector3.ZERO, files: int = 0, enemy: Full3dSquad = null) -> void:
    if routing or withdrawn:
        return
    destination = point
    if facing.length_squared() > 0.001:
        desired_front = Vector3(facing.x,0.0,facing.z).normalized()
    elif point.distance_squared_to(center) > 0.04:
        desired_front = Vector3(point.x-center.x,0.0,point.z-center.z).normalized()
    if files > 0:
        columns = clampi(files,1,maxi(1,living_count()))
    travel_columns = 0
    wide_clear_time = 0.0
    if enemy == null:
        reform_slots()
    target = enemy
    force_move = enemy == null
    path.clear()
    repath_time = 0.0
    order_text = "攻击" if enemy != null else "行进"

func slot(index: int) -> Vector3:
    var flat_front: Vector2 = Vector2(front.x,front.z)
    var count: int = layout_count if layout_count > 0 else maxi(1,units.size())
    var offset: Vector2 = FormationPlanner.offset(index,actual_columns(),count,flat_front)*WORLD_SCALE
    return center+Vector3(offset.x,0.0,offset.y)

func actual_columns() -> int:
    return travel_columns if travel_columns > 0 else columns

func reform_slots() -> void:
    # 明确的机动/改阵命令才压缩阵亡空位；接敌时保留原索引和阵型中心。
    var index: int = 0
    for unit: Full3dUnit in units:
        if unit.alive:
            unit.slot_index = index
            index += 1
    layout_count = maxi(1,index)

func lose_morale(amount: float) -> void:
    morale = maxf(0.0,morale-amount)
    if morale <= 20.0 and not routing:
        routing = true
        selected = false
        target = null
        force_move = false
        path.clear()
        repath_time = 0.0
        order_text = "溃退"

func update_center_from_members() -> void:
    var total: Vector3 = Vector3.ZERO
    var count: int = 0
    for unit: Full3dUnit in units:
        if unit.alive:
            total += unit.global_position
            count += 1
    if count > 0:
        center = total/float(count)
