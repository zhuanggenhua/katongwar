extends "res://scripts/creek_village_session.gd"
## 将城门控制接到同一份游览和守卫战场。

const GATE_REACH: float = 244.0
const GATE_APRON: float = 156.0

var _gates: Array[SiegeGate] = []
var _passages: Dictionary[LegionRegiment,SiegeGate] = {}
var _passage_directions: Dictionary[LegionRegiment,float] = {}

func _ready() -> void:
    super._ready()
    var fortifications: Node = field.get_node("Scenery/Fortifications")
    for child: Node in fortifications.get_children():
        if child is SiegeGate:
            var gate: SiegeGate = child as SiegeGate
            gate.bind_field(field)
            _gates.append(gate)

func _spawn_armies() -> void:
    super._spawn_armies()
    for regiment: LegionRegiment in regiments:
        var own_zone: Rect2 = field.layout.deployment_zones[regiment.team]
        var enemy_zone: Rect2 = field.layout.deployment_zones[1-regiment.team]
        var front: Vector2 = own_zone.get_center().direction_to(enemy_zone.get_center())
        regiment.facing = front
        regiment.desired_facing = front
        for soldier: LegionSoldier in regiment.soldiers:
            soldier.position = field.closest_formation_slot(regiment.slot(soldier.slot_index))
            soldier.step_visual(0.0)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
        var gate: SiegeGate = _controlled_gate()
        if gate != null:
            _toggle_gate(gate)
            get_viewport().set_input_as_handled()
        return
    super._unhandled_input(event)

func _controlled_gate() -> SiegeGate:
    if _gates.is_empty():
        return null
    if village_phase == Phase.DEFENSE:
        for gate: SiegeGate in _gates:
            if gate.hit_test(mouse_world):
                return gate
        return _gates[0]
    for gate: SiegeGate in _gates:
        if visitor.position.distance_to(gate.position) <= GATE_REACH:
            return gate
    return null

func _passage_goal(regiment: LegionRegiment, goal: Vector2) -> Vector2:
    var gate: SiegeGate = _passages.get(regiment)
    var along: float = _passage_directions.get(regiment,0.0)
    if gate != null:
        var center: Vector2 = field.to_local(gate.global_position)
        var passed: bool = (regiment.center-center).dot(gate.passage_direction)*along >= GATE_APRON-12.0
        var cancelled: bool = (goal-center).dot(gate.passage_direction)*along <= 0.0
        if passed or cancelled or not gate.is_open:
            _passages.erase(regiment)
            _passage_directions.erase(regiment)
            regiment.repath_time = 0.0
            gate = null
    if gate == null:
        var candidates: Array[SiegeGate] = []
        for candidate: SiegeGate in _gates:
            if not candidate.is_open:
                continue
            var center: Vector2 = field.to_local(candidate.global_position)
            var start_side: float = (regiment.center-center).dot(candidate.passage_direction)
            var goal_side: float = (goal-center).dot(candidate.passage_direction)
            if start_side*goal_side > 0.0 or is_zero_approx(goal_side):
                continue
            candidates.append(candidate)
        if candidates.is_empty():
            return goal
        # 只接管正式寻路确实穿过的门，不按河岸或直线距离猜测绕行。
        var route: PackedVector2Array = field.path_to(regiment.center,goal)
        if route.is_empty():
            return goal
        var best: float = INF
        for candidate: SiegeGate in candidates:
            if not _route_crosses_gate(route,regiment.center,candidate):
                continue
            var center: Vector2 = field.to_local(candidate.global_position)
            var direction: float = signf((goal-center).dot(candidate.passage_direction))
            var travel: Vector2 = candidate.passage_direction*direction
            var entry: Vector2 = center-travel*GATE_APRON
            var exit: Vector2 = center+travel*GATE_APRON
            if not field.terrain_open(entry) or not field.terrain_open(exit):
                continue
            var score: float = regiment.center.distance_to(entry) + goal.distance_to(exit)
            if score < best:
                best = score
                gate = candidate
                along = direction
        if gate == null:
            return goal
        _passages[regiment] = gate
        _passage_directions[regiment] = along
        regiment.repath_time = 0.0
    var center: Vector2 = field.to_local(gate.global_position)
    var travel: Vector2 = gate.passage_direction*along
    var lateral: Vector2 = Vector2(-travel.y,travel.x)
    var near_side: float = (regiment.center-center).dot(travel)
    if near_side < -GATE_APRON+24.0:
        var ahead: int = 0
        for other: LegionRegiment in _passages:
            if other == regiment or other.team != regiment.team or other.routing or other.withdrawn or other.living_count() == 0:
                continue
            if _passages[other] != gate or _passage_directions[other] != along:
                continue
            var advance: float = (other.center-regiment.center).dot(travel)
            if advance > 3.0 or (absf(advance) <= 3.0 and other.id < regiment.id):
                ahead += 1
        if ahead > 0:
            var waiting_distance: float = -GATE_APRON-float(ahead)*128.0
            if near_side >= waiting_distance:
                return regiment.center
            return center+travel*waiting_distance
    var entrance: Vector2 = center-travel*GATE_APRON
    if near_side < -GATE_APRON+25.0 and absf((regiment.center-center).dot(lateral)) > 15.0:
        return entrance
    var far_side: float = minf(GATE_APRON,(goal-center).dot(travel))
    if near_side >= far_side-12.0:
        return goal
    return center+travel*far_side

func _route_crosses_gate(route: PackedVector2Array, start: Vector2, gate: SiegeGate) -> bool:
    var center: Vector2 = field.to_local(gate.global_position)
    var lateral: Vector2 = Vector2(-gate.passage_direction.y,gate.passage_direction.x)
    var previous: Vector2 = start
    for point: Vector2 in route:
        var start_side: float = (previous-center).dot(gate.passage_direction)
        var end_side: float = (point-center).dot(gate.passage_direction)
        if start_side*end_side <= 0.0 and not is_equal_approx(start_side,end_side):
            var crossing: Vector2 = previous.lerp(point,-start_side/(end_side-start_side))
            if absf((crossing-center).dot(lateral)) < gate.passage_width()*0.5:
                return true
        previous = point
    return false

func _passage_files(regiment: LegionRegiment) -> int:
    var gate: SiegeGate = _passages.get(regiment)
    if gate == null:
        return regiment.columns
    var files: int = floori((gate.passage_width()-48.0)/FormationPlanner.FILE_PITCH)
    return clampi(files,1,regiment.columns)

func _toggle_gate(gate: SiegeGate) -> void:
    var occupants: Array[LegionSoldier] = []
    occupants.assign(soldiers)
    occupants.append_array(_residents)
    var changed: bool = gate.toggle(field,occupants,visitor)
    var message: String = "门洞有人，请等队伍通过。"
    if changed:
        message = "城门已打开。" if gate.is_open else "城门已关闭。"
    if village_phase == Phase.DEFENSE:
        _announce(message,2.2)
    else:
        _show_context(message)
        _refresh_visit_hud()

func _begin_defense() -> void:
    super._begin_defense()
    _announce("守卫部署 · 城门可开关 [G]，弓手可驻守城墙",6.0)

func _start_or_restart() -> void:
    var entering: bool = village_phase == Phase.DEFENSE and not started
    super._start_or_restart()
    if entering and started:
        _announce("守住%s · 留意城门通路" % field.layout.objective_name, 5.0)

func _refresh_visit_hud() -> void:
    super._refresh_visit_hud()
    if village_phase == Phase.DEFENSE or _context_time > 0.0 or _shop.visible or _nearby_point() != null:
        return
    var gate: SiegeGate = _controlled_gate()
    if gate != null:
        _visit_context.text = "G  关闭城门" if gate.is_open else "G  打开城门"
        _action.show()
