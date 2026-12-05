extends SceneTree
## 从正式入口验证横向单门战场；输入经真实视口分发，规则用固定步长推进。

const Session = preload("res://scripts/walled_town_session.gd")
const Tower = preload("res://scripts/arrow_tower.gd")
const STEP: float = 1.0/60.0

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
    call_deferred(&"run")

func run() -> void:
    # Headless默认根窗口只有64像素；对齐正式逻辑视口后再发送屏幕坐标输入。
    root.size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),ProjectSettings.get_setting("display/window/size/viewport_height"))
    var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
    var session: Session = load(scene_path).instantiate() as Session
    verify(session != null,"正式主入口加载城镇会战会话")
    if session == null:
        quit(1)
        return
    root.add_child(session)
    current_scene = session
    session.set_physics_process(false)
    await process_frame
    var field: LegionBattlefield = session.field
    var fortifications: Node = field.get_node("Scenery/Fortifications")
    var gate: SiegeGate = fortifications.get_node("MainGate") as SiegeGate
    var field_id: int = field.get_instance_id()
    var gate_center: Vector2 = field.to_local(gate.global_position)
    var inside: Vector2 = gate_center-Vector2(230,0)
    var outside: Vector2 = gate_center+Vector2(215,0)
    var gates: int = 0
    for child: Node in fortifications.get_children():
        if child is SiegeGate:
            gates += 1

    verify(session.visitor.visible and gate.is_open,"正常启动先显示游览角色和开启的城门")
    verify(gates == 1 and gate.passage_direction == Vector2.RIGHT,"正式地图只有一个东西通行的主门")
    verify(field.layout.bounds.size.x > session.get_viewport_rect().size.x/session.camera.zoom.x*2.0,"战场横向范围超过两幅当前视口")
    await _verify_camera(session)
    verify(field.layout.crossings.is_empty() and field.layout.river_spine.is_empty() and field.layout.river_half_width == 0.0,"横向战场没有沿用旧河流和渡口数据")
    verify(not field.in_ford(inside) and field.speed_at(inside) > 0.0 and field.speed_at(outside) > 0.0,"无河地面能够正常查询涉水与移动速度")
    verify(field.walk_segment(inside,outside,50.0),"门内到门外保留足够的编队直行净空")
    verify(session.soldiers.size() == 72 and session.soldiers.all(func(soldier: LegionSoldier) -> bool: return field.terrain_open(soldier.position)),"双方八支九人队的全部部署落点可通行")
    verify(session.regiments.slice(0,4).all(func(regiment: LegionRegiment) -> bool: return regiment.facing.x > 0.95) and session.regiments.slice(4).all(func(regiment: LegionRegiment) -> bool: return regiment.facing.x < -0.95),"敌我出生分别朝右和朝左")
    _verify_building_clearance(field)
    verify(session.arrow_towers.size() == 4 and session.arrow_towers.all(func(wall: Tower) -> bool: return wall.capacity() == 9),"四个完整可用墙段各提供九个驻位，边界截断墙段不可选")
    var all_slots_inside: bool = true
    for garrison: Tower in session.arrow_towers:
        var cover: Rect2 = field.obstacle_footprint(garrison)
        for slot: Vector2 in garrison.deck_slots:
            all_slots_inside = all_slots_inside and cover.has_point(field.to_local(garrison.global_position)+slot)
    verify(all_slots_inside,"所有驻位的地面投影均在自身墙段内，不进入邻墙或门柱")
    for point_name: String in ["Well","Merchant"]:
        var point: Marker2D = field.get_node("VillagePoints/"+point_name) as Marker2D
        verify(field.terrain_open(point.position) and not field.path_to(inside,point.position).is_empty(),"城内道路能到达%s交互点" % point_name)

    var wall: Tower = _nearest_wall(session,gate_center)
    verify(wall != null,"存在可由城内接近的驻军墙段")
    if wall == null:
        quit(1)
        return
    verify(not field.terrain_open(wall.position) and not field.clear_shot(wall.position+Vector2(-230,0),wall.position+Vector2(230,0)),"墙身同时阻挡地面通行与穿墙射线")
    verify(field.terrain_open(wall.entrance_point()) and field.terrain_open(wall.staging_point()) and not field.path_to(inside,wall.staging_point()).is_empty(),"驻墙入口与集合位置在可到达的城内地面")

    await click(session,outside,MOUSE_BUTTON_LEFT)
    _walk_visitor(session,outside)
    verify(session.visitor.position.distance_to(outside) < 6.0,"左键能够走到门外控制位置")
    await key(KEY_G)
    verify(not gate.is_open,"游览模式按G关闭附近主门")
    verify(not field.walk_segment(outside,inside) and not field.clear_shot(outside,inside),"关闭的城门阻挡左右通行及射界")
    verify(field.path_to(outside,inside).is_empty(),"封闭单门与连续墙体不产生旧桥绕行或穿墙路线")
    await key(KEY_G)
    verify(gate.is_open and field.walk_segment(outside,inside),"再次按G恢复通路")
    await click(session,gate_center,MOUSE_BUTTON_LEFT)
    _walk_visitor(session,gate_center)
    verify(session.visitor.position.distance_to(gate_center) < 6.0,"游览角色可以进入真实门洞")
    await key(KEY_G)
    verify(gate.is_open,"门洞有人时拒绝关闭")
    await click(session,inside,MOUSE_BUTTON_LEFT)
    _walk_visitor(session,inside)
    verify(session.visitor.position.distance_to(inside) < 6.0,"开门后访客从右侧穿到左侧城内")

    var guard: Marker2D = field.get_node("VillagePoints/Guard") as Marker2D
    await click(session,guard.position,MOUSE_BUTTON_LEFT)
    _walk_visitor(session,guard.position)
    await key(KEY_E)
    verify(session.village_phase == Session.Phase.DEFENSE and field.get_instance_id() == field_id,"守卫互动在同一地图实例进入部署")
    if session.village_phase != Session.Phase.DEFENSE:
        quit(1)
        return
    await key(KEY_ENTER)
    verify(session.started and session.regiments.slice(4).all(func(regiment: LegionRegiment) -> bool: return regiment.destination.is_finite()),"无河地图可以正式开战并产生有限的敌方指令")
    session.ai_timer = 10000.0
    _park_enemies(session)

    var first: LegionRegiment = session.regiments[0]
    var second: LegionRegiment = session.regiments[1]
    _place(first,gate_center-Vector2(310,0),Vector2.RIGHT)
    _place(second,gate_center-Vector2(510,0),Vector2.RIGHT)
    var first_goal: Vector2 = gate_center+Vector2(420,-220)
    var second_goal: Vector2 = gate_center+Vector2(420,220)
    verify(first.soldiers.all(func(soldier: LegionSoldier) -> bool: return field.terrain_open(soldier.position)) and second.soldiers.all(func(soldier: LegionSoldier) -> bool: return field.terrain_open(soldier.position)),"两队过门测试从可走地面开始")
    await key(KEY_1)
    await click(session,first_goal,MOUSE_BUTTON_RIGHT)
    await key(KEY_2)
    await click(session,second_goal,MOUSE_BUTTON_RIGHT)
    verify(first.destination.distance_to(first_goal) <= LegionBattlefield.CELL and second.destination.distance_to(second_goal) <= LegionBattlefield.CELL,"数字选队和右键下达两个门外目的地，允许一格寻路吸附")
    var first_crossed: bool = false
    var second_crossed: bool = false
    var narrowed: bool = false
    var crossed_on_open_ground: bool = true
    for tick: int in 2600:
        session._physics_process(STEP)
        narrowed = narrowed or first.actual_columns() < first.columns or second.actual_columns() < second.columns
        crossed_on_open_ground = crossed_on_open_ground and first.soldiers.all(func(soldier: LegionSoldier) -> bool: return field.terrain_open(soldier.position)) and second.soldiers.all(func(soldier: LegionSoldier) -> bool: return field.terrain_open(soldier.position))
        first_crossed = first.settled and first.center.distance_to(first.destination) < 14.0 and _on_right(first,gate)
        second_crossed = second.settled and second.center.distance_to(second.destination) < 14.0 and _on_right(second,gate)
        if first_crossed and second_crossed:
            break
    verify(narrowed,"编队在实际窄门收窄行军")
    verify(crossed_on_open_ground,"过门全过程没有士兵穿入墙身阻挡")
    verify(first_crossed and first.actual_columns() == first.columns,"第一支九人队向右穿门并展开到达")
    verify(second_crossed and second.actual_columns() == second.columns,"第二支九人队随后向右穿门并展开到达")
    verify(first.center.distance_to(second.center) > 350.0,"两支编队在门外各自展开而非叠在门洞")

    verify(wall.get_node_or_null("InnerStair") == null,"城墙驻守没有重新加入可见楼梯节点")
    await key(KEY_3)
    await click(session,wall.position+wall.interaction_area.get_center(),MOUSE_BUTTON_RIGHT)
    verify(wall.group == session.regiments[2],"右键城墙把选中弓手交给驻守流程")
    for tick: int in 1200:
        session._physics_process(STEP)
        if wall.occupied_slots() == 9:
            break
    verify(wall.occupied_slots() == 9,"九名弓手均通过入口完成驻墙")
    var targets: LegionRegiment = session.regiments[7]
    var previous_target_position: Vector2 = targets.center
    _place(targets,wall.position+Vector2(250,0),Vector2.LEFT)
    var raised_shots: Dictionary[Vector2,bool] = {}
    session.combat.arrow_released.connect(func(_origin: Vector2,_target: Vector2,_flight: float,from_wall: bool,ground: Vector2) -> void:
        if from_wall:
            raised_shots[ground] = true)
    for tick: int in 420:
        session._physics_process(STEP)
        if raised_shots.size() == 9:
            break
    verify(raised_shots.size() == 9,"九个墙上驻位均能向右射出箭矢")
    if raised_shots.size() != 9:
        print("墙上实际发射位置数：",raised_shots.size(),"；墙段：",wall.name)
        var own_cover: Rect2 = field.obstacle_footprint(wall)
        for archer: LegionSoldier in session.regiments[2].soldiers:
            if raised_shots.has(archer.position):
                continue
            print("未发射驻位：",archer.position,"；高度：",archer.tower_height)
            for obstruction: Rect2 in field.shot_obstacles:
                if obstruction != own_cover and obstruction.has_point(archer.position):
                    print("驻位落入其它射界阻挡：",obstruction)
    _place(targets,previous_target_position,Vector2.LEFT)
    var disembark_goal: Vector2 = field.closest_formation_slot(wall.staging_point()+Vector2(-230,240))
    await click(session,disembark_goal,MOUSE_BUTTON_RIGHT)
    for tick: int in 1200:
        session._physics_process(STEP)
        if wall.group == null:
            break
    verify(wall.group == null and wall.occupied_slots() == 0 and session.regiments[2].soldiers.all(func(soldier: LegionSoldier) -> bool: return soldier.tower_height == 0.0 and soldier.visible),"右键地面让九名弓手全部撤出城墙")
    verify(session.field.get_instance_id() == field_id,"游览、部署、过门和驻墙始终使用同一地图")
    print("Walled town: %d/%d checks" % [checks-failures,checks])
    quit(0 if failures == 0 else 1)

func verify(condition: bool, label: String) -> void:
    checks += 1
    if condition:
        print("PASS ",label)
    else:
        failures += 1
        printerr("FAIL ",label)

func key(code: Key) -> void:
    await key_state(code,true)
    await key_state(code,false)

func key_state(code: Key, pressed: bool) -> void:
    var event: InputEventKey = InputEventKey.new()
    event.device = 99
    event.keycode = code
    event.pressed = pressed
    Input.parse_input_event(event)
    Input.flush_buffered_events()
    await process_frame

func click(session: Session, point: Vector2, button: MouseButton) -> void:
    session._move_camera_to(point)
    session.camera.force_update_scroll()
    var event: InputEventMouseButton = InputEventMouseButton.new()
    event.device = 99
    event.button_index = button
    event.position = session.get_canvas_transform()*point
    event.pressed = true
    Input.parse_input_event(event)
    Input.flush_buffered_events()
    await process_frame
    var release: InputEventMouseButton = event.duplicate() as InputEventMouseButton
    release.pressed = false
    Input.parse_input_event(release)
    Input.flush_buffered_events()
    await process_frame

func _walk_visitor(session: Session, destination: Vector2) -> void:
    for tick: int in 1600:
        session._advance_visitor(STEP)
        if session.visitor.position.distance_to(destination) < 1.0:
            break

func _place(regiment: LegionRegiment, point: Vector2, direction: Vector2) -> void:
    regiment.center = point
    regiment.facing = direction
    regiment.desired_facing = direction
    regiment.stop()
    for soldier: LegionSoldier in regiment.soldiers:
        soldier.position = regiment.slot(soldier.slot_index)
        soldier.simulation_position = soldier.position

func _on_right(regiment: LegionRegiment, gate: SiegeGate) -> bool:
    return regiment.living_count() == 9 and regiment.soldiers.all(func(soldier: LegionSoldier) -> bool:
        return soldier.position.x-gate.position.x > gate.passage_depth()*0.5+10.0)

func _nearest_wall(session: Session, gate_center: Vector2) -> Tower:
    var result: Tower = null
    var best: float = INF
    for wall: Tower in session.arrow_towers:
        var distance: float = wall.position.distance_to(gate_center)
        if wall.capacity() == 9 and wall.staging_point().x < gate_center.x and distance < best:
            result = wall
            best = distance
    return result

func _park_enemies(session: Session) -> void:
    var bounds: Rect2 = session.field.layout.bounds
    for index: int in 4:
        _place(session.regiments[index+4],Vector2(bounds.end.x-450.0,-450.0+float(index)*300.0),Vector2.LEFT)

func _verify_building_clearance(field: LegionBattlefield) -> void:
    var footprints: Array[Rect2] = []
    for node: Node in get_nodes_in_group(&"map_obstacle"):
        if node is Sprite2D and field.is_ancestor_of(node) and str(node.name).begins_with("HouseFootprint"):
            footprints.append(field.obstacle_footprint(node as Sprite2D))
    verify(not footprints.is_empty(),"正式场景保留独立建筑地面占地")
    var separate: bool = true
    for first: int in footprints.size():
        for second: int in range(first+1,footprints.size()):
            separate = separate and not footprints[first].grow(FormationPlanner.FILE_PITCH*0.5).intersects(footprints[second].grow(FormationPlanner.FILE_PITCH*0.5))
    verify(separate,"不同建筑地面占地之间至少留出一列士兵宽度")

func _verify_camera(session: Session) -> void:
    var before: Vector2 = session.camera.position
    var zoom: Vector2 = session.camera.zoom
    await key_state(KEY_D,true)
    for tick: int in 40:
        session._physics_process(STEP)
    await key_state(KEY_D,false)
    verify(session.camera.position.x > before.x+150.0 and absf(session.camera.position.y-before.y) < 1.0 and session.camera.zoom == zoom,"D键向右浏览战场并保持角色显示比例")
    session._move_camera_to(session.field.layout.bounds.end+Vector2.ONE*10000.0)
    var half_view: Vector2 = session.get_viewport_rect().size*0.5/session.camera.zoom
    var bounds: Rect2 = session.field.layout.bounds
    verify(bounds.has_point(session.camera.position-half_view+Vector2.ONE*0.01) and bounds.has_point(session.camera.position+half_view-Vector2.ONE*0.01),"镜头能到达场地远端且完整视口被限制在地图内")
    session._move_camera_to(before)
