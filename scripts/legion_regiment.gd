class_name LegionRegiment
extends RefCounted

var id: int = 0
var team: int = 0
var faction_id: int = 0
var controller_id: int = 0
var stats: TroopStats
var soldiers: Array[LegionSoldier] = []
var center: Vector2 = Vector2.ZERO
var destination: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2.RIGHT
var desired_facing: Vector2 = Vector2.RIGHT
var columns: int = 4
var initial_count: int = 0
var selected: bool = false
var morale: float = 100.0
var routing: bool = false
var rout_time: float = 0.0
var withdrawn: bool = false
var target: LegionRegiment
var order_text: String = "坚守"
var charge_distance: float = 0.0
var charge_spent: bool = false
var charge_cooldown: float = 0.0
var path: PackedVector2Array = PackedVector2Array()
var repath_time: float = 0.0
var last_casualties: int = 0
var commands: Array[LegionCommand] = []
var running: bool = false
var stamina: float = 100.0
var travel_columns: int = 4
var slot_signature: Vector2i = Vector2i(-1, -1)
var settled: bool = true
var engaged_count: int = 0
var layout_count: int = 0
var crossing_phase: int = 0
var crossing_id: int = -1
var terrain_revision: int = -1
var crossing_x: float = 0.0
var crossing_y: float = 0.0
var crossing_direction: float = 1.0
var crossing_files: int = 4
var crossing_front: Vector2 = Vector2.RIGHT
var ai_flanking: bool = false
var ai_stage: int = 0

func last_order_point() -> Vector2:
    return commands.back().point if not commands.is_empty() else destination

func submit(command: LegionCommand, append: bool = false) -> void:
    if routing or withdrawn:return
    if append and (center.distance_to(destination) > 18.0 or target != null or not commands.is_empty()):
        if commands.size() < 12:commands.append(command)
    else:
        commands.clear()
        activate(command)

func activate(command: LegionCommand) -> void:
    order(command.point, command.front, command.columns)
    target = command.target
    running = command.running

func stop() -> void:
    commands.clear()
    order(center, facing)
    running = false
    order_text = "坚守"

func next_command() -> bool:
    if commands.is_empty():return false
    activate(commands.pop_front())
    return true

func assign_slots() -> void:
    var live: Array[LegionSoldier] = []
    for s: LegionSoldier in soldiers:
        if s.alive:live.append(s)
    if layout_count==0:layout_count=live.size()
    var files: int = actual_columns()
    var signature: Vector2i = Vector2i(files,live.size())
    if signature == slot_signature:return
    var previous_files: int = slot_signature.x
    slot_signature = signature
    if previous_files==files:
        # A death opens a hole in its own file; the other files keep their identity.
        for file: int in range(files):
            var members: Array[LegionSoldier] = []
            for member: LegionSoldier in live:
                if member.slot_index%files==file:members.append(member)
            members.sort_custom(func(a:LegionSoldier,b:LegionSoldier)->bool:return a.slot_index<b.slot_index)
            for rank: int in members.size():members[rank].slot_index=file+rank*files
        return
    # Small regiments: a greedy nearest-pair assignment keeps neighbours together.
    var free: Array[int] = []
    for i: int in live.size():free.append(i)
    while not live.is_empty():
        var best: float = INF
        var member: int = 0
        var slot_id: int = 0
        for i: int in live.size():
            for j: int in free.size():
                var distance: float = live[i].position.distance_squared_to(slot(free[j]))
                if distance < best:
                    best = distance
                    member = i
                    slot_id = j
        live[member].slot_index = free[slot_id]
        live.remove_at(member)
        free.remove_at(slot_id)


func living_count() -> int:
    var count: int = 0
    for soldier: LegionSoldier in soldiers:
        if soldier.alive:
            count += 1
    return count

func actual_columns() -> int:
    return crossing_files if crossing_phase>0 else mini(columns,travel_columns)

func slot(index: int) -> Vector2:
    return center + FormationPlanner.offset(index, actual_columns(), maxi(layout_count,living_count()), facing)

func order(point: Vector2, front: Vector2, width: int = 0) -> void:
    if routing or withdrawn:
        return
    for s: LegionSoldier in soldiers:
        s.set_melee_focus(null)
        if s.alive and s.attack_time>0.0:s.cancel_attack()
    if crossing_phase!=2:
        layout_count=living_count()
        crossing_phase=0
        crossing_id=-1
    destination = point
    desired_facing = front.normalized()
    if width > 0:
        columns = clampi(width, 1, maxi(living_count(), 1))
    target = null
    path.clear()
    repath_time = 0.0
    settled = false
    order_text = "行军"
    charge_distance = 0.0
    charge_spent = false

func lose_morale(amount: float) -> void:
    if withdrawn:
        return
    morale = maxf(0.0, morale - amount)
    if morale <= 20.0 and not routing:
        routing = true
        rout_time = 0.0
        selected = false
        target = null
        commands.clear()
        order_text = "溃逃"

func rally() -> bool:
    if routing and not withdrawn and rout_time >= 5.0 and morale >= 30.0:
        routing = false
        morale = 50.0
        stop()
        order_text = "重整"
        return true
    return false
