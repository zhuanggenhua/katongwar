class_name Full3dWorld
extends Node3D
## 一场3D会战的生命周期、编队导航、敌方决策与战斗结算。

signal battle_finished(winner: int)
signal changed()

class FlyingBolt:
    var model: Node3D
    var start: Vector3
    var end: Vector3
    var previous: Vector3
    var elapsed: float = 0.0
    var duration: float
    var target: Full3dUnit
    var damage: float
    var source: Vector3

@export var navigation_region: NavigationRegion3D
@export var units_root: Node3D
@export var blue_profiles: Array[Full3dUnitProfile] = []
@export var red_profiles: Array[Full3dUnitProfile] = []
@export var blue_spawn: PackedVector3Array
@export var red_spawn: PackedVector3Array
@export var units_per_squad: int = 9
@export var bounds: Rect2 = Rect2(-60,-40,120,80)
@export var blue_deployment: Rect2 = Rect2(-30,-18,24,36)
@export var projectile_scene: PackedScene
@export var melee_search_radius: float = 6.0

var squads: Array[Full3dSquad] = []
var started: bool = false
var tactical_pause: bool = false
var victor: int = -1
var navigation_revision: int = -1
var attack_sequence: int = 0
var melee_contacts: int = 0
var ranged_releases: int = 0
var ranged_hits: int = 0
var _units: Array[Full3dUnit] = []
var _bolts: Array[FlyingBolt] = []
var _navigation_ready: bool = false
var _ai_timer: float = 0.0
var _ui_timer: float = 0.0

func _ready() -> void:
    assert(navigation_region != null and units_root != null,"3D会战缺少作者绑定的导航区域或单位容器")
    assert(not blue_profiles.is_empty() and blue_profiles.size() == blue_spawn.size(),"蓝方配置与出生点数量不一致")
    assert(not red_profiles.is_empty() and red_profiles.size() == red_spawn.size(),"红方配置与出生点数量不一致")
    assert(units_per_squad > 0 and bounds.has_area(),"3D会战人数与范围必须有效")
    _spawn_team(0,blue_profiles,blue_spawn)
    _spawn_team(1,red_profiles,red_spawn)
    if _units.any(func(unit: Full3dUnit) -> bool: return unit.profile.stats.role == TroopStats.Role.ARCHER):
        assert(projectile_scene != null,"远程单位需要作者原箭模型，不能以无表现的结算代替")
    select_squad(0)

func _spawn_team(team: int,profiles: Array[Full3dUnitProfile],points: PackedVector3Array) -> void:
    for index: int in profiles.size():
        var profile: Full3dUnitProfile = profiles[index]
        assert(profile != null and profile.stats != null,"3D单位配置缺少兵种数据")
        var squad: Full3dSquad = Full3dSquad.new()
        squad.id = squads.size()
        squad.team = team
        squad.profile = profile
        squad.center = points[index]
        squad.destination = points[index]
        squad.front = Vector3.RIGHT if team == 0 else Vector3.LEFT
        squad.desired_front = squad.front
        squads.append(squad)
        # 先填足成员数，阵型几何才不会随生成顺序改变。
        for member: int in units_per_squad:
            var unit: Full3dUnit = Full3dUnit.new()
            unit.name = "Unit_%d_%d" % [squad.id,member]
            unit.squad = squad
            unit.profile = profile
            unit.world = self
            unit.slot_index = member
            unit.phase = fposmod(float(member+1)*0.618034+float(squad.id+1)*0.414214,1.0)
            squad.units.append(unit)
        squad.layout_count = units_per_squad
        for unit: Full3dUnit in squad.units:
            unit.position = squad.slot(unit.slot_index)
            units_root.add_child(unit)
            _units.append(unit)

func _physics_process(delta: float) -> void:
    if tactical_pause:
        return
    _refresh_navigation()
    var active: bool = started and victor < 0
    if active and _navigation_ready:
        _ai_timer -= delta
        if _ai_timer <= 0.0:
            _enemy_orders()
            _ai_timer = 0.65
        for squad: Full3dSquad in squads:
            _advance_squad(squad,delta)
    for unit: Full3dUnit in _units:
        unit.step(delta,_navigation_ready,active)
    if active:
        _advance_bolts(delta)
        _check_victory()
    _ui_timer -= delta
    if _ui_timer <= 0.0:
        changed.emit()
        _ui_timer = 0.12

func _refresh_navigation() -> void:
    var nav_map: RID = navigation_region.get_navigation_map()
    var iteration: int = NavigationServer3D.map_get_iteration_id(nav_map)
    _navigation_ready = iteration > 0 and not navigation_region.is_baking()
    if not _navigation_ready or iteration == navigation_revision:
        return
    navigation_revision = iteration
    for squad: Full3dSquad in squads:
        squad.path.clear()
        squad.repath_time = 0.0

func start_battle() -> void:
    if started or victor >= 0:
        return
    started = true
    _ai_timer = 0.0
    changed.emit()

func clear_selection() -> void:
    for squad: Full3dSquad in squads:
        squad.selected = false
    changed.emit()

func select_squad(index: int,additive: bool = false) -> void:
    if not additive:
        clear_selection()
    if index >= 0 and index < squads.size() and squads[index].team == 0 and not squads[index].routing and not squads[index].withdrawn:
        squads[index].selected = true
    changed.emit()

func order_selected(point: Vector3,front: Vector3 = Vector3.ZERO,columns: int = 0,target: Full3dSquad = null) -> void:
    if victor >= 0 or not _navigation_ready:
        return
    var selected: Array[Full3dSquad] = []
    var centroid: Vector3 = Vector3.ZERO
    for squad: Full3dSquad in squads:
        if squad.team == 0 and squad.selected and not squad.routing and not squad.withdrawn and squad.living_count() > 0:
            selected.append(squad)
            centroid += squad.center
    if selected.is_empty():
        return
    centroid /= float(selected.size())
    var side: Vector3 = Vector3(-front.z,0.0,front.x).normalized() if front.length_squared() > 0.001 else Vector3.FORWARD
    if columns > 0:
        selected.sort_custom(func(a: Full3dSquad,b: Full3dSquad) -> bool: return a.center.dot(side) < b.center.dot(side))
    var files_by_squad: PackedInt32Array = PackedInt32Array()
    var total_living: int = 0
    for squad: Full3dSquad in selected:
        files_by_squad.append(1 if columns > 0 else squad.columns)
        total_living += squad.living_count()
    if columns > 0:
        var remaining: int = clampi(columns,selected.size(),total_living)-selected.size()
        while remaining > 0:
            var best: int = -1
            var ratio: float = INF
            for index: int in selected.size():
                var capacity: int = selected[index].living_count()
                var share: float = float(files_by_squad[index])/float(capacity)
                if files_by_squad[index] < capacity and share < ratio:
                    best = index
                    ratio = share
            files_by_squad[best] += 1
            remaining -= 1
    var gap: float = Full3dUnit.BODY_RADIUS*2.0
    var line_width: float = gap*float(maxi(0,selected.size()-1))
    for files: int in files_by_squad:
        line_width += float(files-1)*FormationPlanner.FILE_PITCH*Full3dSquad.WORLD_SCALE+gap
    var cursor: float = -line_width*0.5
    var goals: PackedVector3Array = PackedVector3Array()
    var facings: PackedVector3Array = PackedVector3Array()
    var deployment_slots: Array[PackedVector3Array] = []
    for index: int in selected.size():
        var squad: Full3dSquad = selected[index]
        var goal: Vector3 = point+(squad.center-centroid if selected.size() > 1 else Vector3.ZERO)
        if columns > 0:
            var width: float = float(files_by_squad[index]-1)*FormationPlanner.FILE_PITCH*Full3dSquad.WORLD_SCALE+gap
            goal = point+side*(cursor+width*0.5)
            cursor += width+gap
        var facing: Vector3 = Vector3(front.x,0.0,front.z).normalized() if front.length_squared() > 0.001 else squad.front
        if front.length_squared() <= 0.001 and _flat_distance(goal,squad.center) > 0.2:
            facing = Vector3(goal.x-squad.center.x,0.0,goal.z-squad.center.z).normalized()
        if not started:
            var slots: PackedVector3Array = _validated_deployment(squad,goal,facing,files_by_squad[index])
            if slots.is_empty():
                return # 所有选中编队先验证；拒绝部署不留下半条命令或隐形状态。
            deployment_slots.append(slots)
        else:
            goal.x = clampf(goal.x,bounds.position.x+1.0,bounds.end.x-1.0)
            goal.z = clampf(goal.z,bounds.position.y+1.0,bounds.end.y-1.0)
            var surface: Vector3 = NavigationServer3D.map_get_closest_point(navigation_region.get_navigation_map(),goal)
            goal.x = surface.x
            goal.z = surface.z
            goal.y = squad.center.y
        goals.append(goal)
        facings.append(facing)
    for index: int in selected.size():
        var squad: Full3dSquad = selected[index]
        squad.order(goals[index],facings[index],files_by_squad[index],target if started else null)
        if not started:
            _deploy_squad(squad,goals[index],facings[index],deployment_slots[index])
        elif target == null:
            for unit: Full3dUnit in squad.units:
                if unit.alive:
                    unit.invalidate_move()
    changed.emit()

func _validated_deployment(squad: Full3dSquad,goal: Vector3,facing: Vector3,files: int) -> PackedVector3Array:
    var slots: PackedVector3Array = PackedVector3Array()
    var inset: Rect2 = blue_deployment.grow(-Full3dUnit.BODY_RADIUS)
    if absf(goal.y-squad.center.y) > 0.35:
        return slots
    var nav_map: RID = navigation_region.get_navigation_map()
    for index: int in squad.living_count():
        var offset: Vector2 = FormationPlanner.offset(index,files,squad.living_count(),Vector2(facing.x,facing.z))*Full3dSquad.WORLD_SCALE
        var requested: Vector3 = goal+Vector3(offset.x,0.0,offset.y)
        if not inset.has_point(Vector2(requested.x,requested.z)) or not bounds.has_point(Vector2(requested.x,requested.z)):
            return PackedVector3Array()
        var ground_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(requested+Vector3.UP*2.0,requested-Vector3.UP*2.0,1)
        var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ground_query)
        if hit.is_empty() or absf((hit.position as Vector3).y-squad.center.y) > 0.35 or (hit.normal as Vector3).y < 0.9:
            return PackedVector3Array()
        var ground: Vector3 = hit.position
        var reachable: Vector3 = NavigationServer3D.map_get_closest_point(nav_map,ground)
        if _flat_distance(reachable,ground) > 0.22 or absf(reachable.y-ground.y) > navigation_region.navigation_mesh.cell_height*2.1:
            return PackedVector3Array()
        slots.append(ground)
    return slots

func _deploy_squad(squad: Full3dSquad,goal: Vector3,facing: Vector3,slots: PackedVector3Array) -> void:
    squad.center = goal
    squad.destination = goal
    squad.front = facing
    squad.desired_front = facing
    var index: int = 0
    for unit: Full3dUnit in squad.units:
        if not unit.alive:
            continue
        unit.global_position = slots[index]+Vector3.UP*0.04
        unit.velocity = Vector3.ZERO
        unit.facing = facing
        unit.visual.face_direction(facing,TAU)
        unit.invalidate_move()
        index += 1
    squad.order_text = "已部署"
    squad.target = null
    squad.force_move = false

func living_total(team: int) -> int:
    var count: int = 0
    for squad: Full3dSquad in squads:
        if squad.team == team and not squad.withdrawn:
            count += squad.living_count()
    return count

func _enemy_orders() -> void:
    for squad: Full3dSquad in squads:
        if squad.team != 1 or squad.routing or squad.withdrawn or squad.living_count() == 0:
            continue
        var nearest: Full3dSquad = null
        var distance: float = INF
        for enemy: Full3dSquad in squads:
            if enemy.team == squad.team or enemy.withdrawn or enemy.routing or enemy.living_count() == 0:
                continue
            var candidate: float = _flat_distance(squad.center,enemy.center)
            if candidate < distance:
                nearest = enemy
                distance = candidate
        if nearest != null:
            squad.target = nearest

func _advance_squad(squad: Full3dSquad,delta: float) -> void:
    if squad.withdrawn or squad.living_count() == 0:
        return
    var goal: Vector3 = squad.destination
    if squad.routing:
        goal = Vector3(bounds.position.x+0.8 if squad.team == 0 else bounds.end.x-0.8,squad.center.y,squad.center.z)
        if absf(squad.center.x-goal.x) < 1.3:
            squad.withdrawn = true
            return
    elif squad.target != null:
        if squad.target.withdrawn or squad.target.routing or squad.target.living_count() == 0:
            squad.target = null
            squad.destination = squad.center
        else:
            var heading: Vector3 = squad.target.center-squad.center
            heading.y = 0.0
            var separation: float = heading.length()
            if separation > 0.01:
                heading /= separation
                squad.desired_front = heading
                var stand_off: float = squad.profile.stats.reach*Full3dSquad.WORLD_SCALE*0.72 if squad.profile.stats.role == TroopStats.Role.ARCHER else 3.1
                goal = squad.target.center-heading*stand_off
                if separation < stand_off+0.3:
                    goal = squad.center
                squad.order_text = "射击阵位" if squad.profile.stats.role == TroopStats.Role.ARCHER else "接敌"
    var direction_to_goal: Vector3 = goal-squad.center
    direction_to_goal.y = 0.0
    if direction_to_goal.length() < 0.18:
        squad.front = _turn_front(squad.front,squad.desired_front,delta*2.8)
        if squad.target == null and not squad.routing:
            _fit_march_columns(squad,squad.desired_front,delta)
            squad.order_text = "坚守"
            squad.force_move = false
        return
    squad.repath_time -= delta
    var nav_map: RID = navigation_region.get_navigation_map()
    if squad.repath_time <= 0.0 or squad.navigation_revision != navigation_revision:
        var nearest: Vector3 = NavigationServer3D.map_get_closest_point(nav_map,goal)
        squad.path = NavigationServer3D.map_get_path(nav_map,squad.center,nearest,true)
        squad.navigation_revision = navigation_revision
        squad.repath_time = 0.7
    while not squad.path.is_empty() and _flat_distance(squad.center,squad.path[0]) < (0.25 if squad.path.size() > 1 else 0.10):
        squad.path.remove_at(0)
    if squad.path.is_empty():
        squad.order_text = "通路受阻" if not squad.routing else "溃退"
        return
    var next: Vector3 = squad.path[0]
    next.y = squad.center.y # 编队锚点留在物理地面，导航体素顶面不抬升脚底。
    var move_heading: Vector3 = next-squad.center
    move_heading.y = 0.0
    if move_heading.length_squared() < 0.001:
        squad.path.remove_at(0)
        return
    move_heading = move_heading.normalized()
    _fit_march_columns(squad,move_heading,delta)
    var desired_face: Vector3 = move_heading if direction_to_goal.length() > 3.0 else squad.desired_front
    squad.front = _turn_front(squad.front,desired_face,delta*1.8)
    var pace: float = _squad_speed(squad)*0.90*(1.15 if squad.routing else 1.0)
    var proposed: Vector3 = squad.center.move_toward(next,pace*delta)
    var body_center: Vector3 = Vector3.ZERO
    for unit: Full3dUnit in squad.units:
        if unit.alive:
            body_center += unit.global_position
    body_center /= float(squad.living_count())
    if _flat_distance(proposed,body_center) < 3.0:
        squad.center = proposed

func _fit_march_columns(squad: Full3dSquad,heading: Vector3,delta: float) -> void:
    # 导航网格已按角色半径收边。按真实横截面净空选行军列数，出口稳定后一次恢复。
    var nav_map: RID = navigation_region.get_navigation_map()
    var side: Vector3 = Vector3(-heading.z,0.0,heading.x)
    var available: int = 1
    for files: int in range(squad.columns,0,-1):
        var half: float = float(files-1)*FormationPlanner.FILE_PITCH*Full3dSquad.WORLD_SCALE*0.5
        var fits: bool = true
        for ahead: float in [0.0,1.8,3.3]:
            var sample: Vector3 = squad.center+heading*ahead
            for sign_value: float in [-1.0,0.0,1.0]:
                var point: Vector3 = sample+side*half*sign_value
                var nearest: Vector3 = NavigationServer3D.map_get_closest_point(nav_map,point)
                if _flat_distance(nearest,point) > 0.22:
                    fits = false
                    break
            if not fits:
                break
        if fits:
            available = files
            break
    if available < squad.actual_columns():
        squad.travel_columns = available
        squad.wide_clear_time = 0.0
    elif squad.travel_columns > 0:
        squad.wide_clear_time = squad.wide_clear_time+delta if available >= squad.columns else 0.0
        if squad.wide_clear_time >= 0.8:
            squad.travel_columns = 0
            squad.wide_clear_time = 0.0

func _squad_speed(squad: Full3dSquad) -> float:
    for unit: Full3dUnit in squad.units:
        if unit.alive:
            return unit.march_speed()
    return 0.0

func find_target(unit: Full3dUnit) -> Full3dUnit:
    var ranged: bool = unit.profile.stats.role == TroopStats.Role.ARCHER
    var radius: float = unit.attack_reach() if ranged else melee_search_radius
    var nearest: Full3dUnit = null
    var score: float = INF
    for candidate: Full3dUnit in _units:
        if not candidate.alive or candidate.squad.team == unit.squad.team or candidate.squad.withdrawn:
            continue
        var distance: float = _flat_distance(unit.global_position,candidate.global_position)
        if distance > radius or absf(unit.global_position.y-candidate.global_position.y) > 2.0:
            continue
        if not clear_sight(unit,candidate):
            continue
        var pressure: int = 0
        if not ranged:
            for other: Full3dUnit in unit.squad.units:
                if other != unit and other.alive and other.combat_target == candidate:
                    pressure += 1
        var candidate_score: float = distance+float(pressure)*0.45
        if candidate_score < score:
            nearest = candidate
            score = candidate_score
    return nearest

func clear_sight(from: Full3dUnit,to: Full3dUnit) -> bool:
    var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from.global_position+Vector3.UP*1.1,to.global_position+Vector3.UP*1.1,1)
    return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func separation_velocity(unit: Full3dUnit) -> Vector3:
    var result: Vector3 = Vector3.ZERO
    for other: Full3dUnit in _units:
        if other == unit or not other.alive or other.squad.withdrawn or absf(other.global_position.y-unit.global_position.y) > 0.7:
            continue
        var offset: Vector3 = unit.global_position-other.global_position
        offset.y = 0.0
        var distance: float = offset.length()
        if distance > 0.001 and distance < 0.9:
            result += offset/distance*(0.9-distance)/0.9
    return result.limit_length(1.0)

func release_strike(attacker: Full3dUnit,target: Full3dUnit) -> void:
    if not attacker.alive or not target.alive or attacker.squad.team == target.squad.team or attacker.squad.routing:
        return
    if not clear_sight(attacker,target):
        return
    if attacker.profile.stats.role == TroopStats.Role.ARCHER:
        _launch_bolt(attacker,target)
    elif _flat_distance(attacker.global_position,target.global_position) <= attacker.attack_reach()+0.40:
        melee_contacts += 1
        target.receive_hit(attacker.profile.stats.damage,attacker.global_position,false)

func _launch_bolt(attacker: Full3dUnit,target: Full3dUnit) -> void:
    assert(projectile_scene != null,"射击需要真实箭模型")
    var bolt: FlyingBolt = FlyingBolt.new()
    bolt.target = target
    bolt.source = attacker.global_position
    bolt.start = attacker.global_position+Vector3.UP*1.15
    bolt.duration = clampf(_flat_distance(attacker.global_position,target.global_position)/20.0,0.22,0.85)
    bolt.end = target.global_position+Vector3.UP*1.0+Vector3(target.velocity.x,0.0,target.velocity.z)*bolt.duration
    bolt.previous = bolt.start
    bolt.damage = attacker.profile.stats.damage
    bolt.model = Node3D.new()
    bolt.model.name = "FlyingBolt"
    var original: Node3D = projectile_scene.instantiate() as Node3D
    # 原arrow.gltf实测长轴为Y，尖端在-Y；父节点前方-Z用于瞄准。
    original.rotation.x = PI*0.5
    bolt.model.add_child(original)
    add_child(bolt.model)
    bolt.model.global_position = bolt.start
    _bolts.append(bolt)
    ranged_releases += 1

func _advance_bolts(delta: float) -> void:
    for index: int in range(_bolts.size()-1,-1,-1):
        var bolt: FlyingBolt = _bolts[index]
        bolt.elapsed += delta
        var progress: float = minf(1.0,bolt.elapsed/bolt.duration)
        var next: Vector3 = bolt.start.lerp(bolt.end,progress)+Vector3.UP*sin(progress*PI)*0.9
        var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(bolt.previous,next,1)
        var blocked: bool = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
        bolt.model.global_position = next
        if next.distance_squared_to(bolt.previous) > 0.0001:
            bolt.model.look_at(next+(next-bolt.previous).normalized(),Vector3.UP)
        bolt.previous = next
        if blocked or progress >= 1.0:
            if not blocked and is_instance_valid(bolt.target) and bolt.target.alive and not bolt.target.squad.withdrawn and _flat_distance(bolt.target.global_position,bolt.end) < 1.1:
                bolt.target.receive_hit(bolt.damage,bolt.source,true)
                ranged_hits += 1
            bolt.model.queue_free()
            _bolts.remove_at(index)

func _check_victory() -> void:
    var able: PackedInt32Array = PackedInt32Array([0,0])
    for squad: Full3dSquad in squads:
        if not squad.routing and not squad.withdrawn:
            able[squad.team] += squad.living_count()
    if able[0] > 0 and able[1] > 0:
        return
    victor = 0 if able[0] > 0 else 1
    for unit: Full3dUnit in _units:
        unit.stop_attack()
    for bolt: FlyingBolt in _bolts:
        bolt.model.queue_free()
    _bolts.clear()
    battle_finished.emit(victor)
    changed.emit()

static func _flat_distance(a: Vector3,b: Vector3) -> float:
    return Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))

static func _turn_front(current: Vector3,desired: Vector3,step: float) -> Vector3:
    # 全部朝向在XZ平面；以角度转向避免近反向向量slerp产生不稳定旋转轴。
    var yaw: float = rotate_toward(atan2(current.x,current.z),atan2(desired.x,desired.z),step)
    return Vector3(sin(yaw),0.0,cos(yaw))

func _exit_tree() -> void:
    # RefCounted编队可相互锁定；卸载会战时主动断开攻击目标与成员所有权。
    for squad: Full3dSquad in squads:
        squad.target = null
        for unit: Full3dUnit in squad.units:
            unit.stop_attack()
            unit.squad = null
            unit.world = null
        squad.units.clear()
    squads.clear()
    _units.clear()
    _bolts.clear()
