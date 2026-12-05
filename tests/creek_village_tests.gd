extends SceneTree
## 用键鼠回归原渡溪村的访问、守村和返回。

const VillageSession = preload("res://scripts/creek_village_session.gd")
const VILLAGE_SCENE: PackedScene = preload("res://scenes/creek_village_session.tscn")
const DT: float = 1.0/60.0

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
    call_deferred(&"run")

func run() -> void:
    var village: VillageSession = VILLAGE_SCENE.instantiate() as VillageSession
    root.add_child(village)
    current_scene = village
    village.set_physics_process(false)
    var map: LegionBattlefield = village.field
    var original_scene_id: int = village.get_instance_id()
    var points: Node2D = map.get_node("VillagePoints")
    verify(village.visitor.visible and not village.units.visible and not village.started,"normal entry starts in peaceful visit mode")
    verify(village.visitor.position == _spot(points,&"Arrival"),"visitor appears on the authored approach")
    verify(village.soldiers.all(func(s: LegionSoldier) -> bool: return map.terrain_open(s.position)), "combat deployment slots are all passable")

    _key(village,KEY_E)
    verify(village.village_phase == VillageSession.Phase.VISIT,"interaction away from the village stays in visit mode")
    for marker_name: StringName in [&"ApproachBend",&"GateApron",&"TownGate",&"FirstStreet",&"BridgeWest",&"BridgeEast"]:
        _walk_to(village,_spot(points,marker_name))
    verify(map.walk_segment(_spot(points,&"GateApron"),_spot(points,&"TownGate"),52.0),
        "the town gate is wide enough for a formed squad")
    var gate: Vector2 = _spot(points,&"TownGate")
    verify(not map.terrain_open(gate+Vector2(-112,0)) and not map.terrain_open(gate+Vector2(112,0)),
        "the two stone gate wings are solid")
    var previous: Vector2 = _spot(points,&"Arrival")
    var passes_gate: bool = false
    for corner: Vector2 in map.path_to(previous,_spot(points,&"FirstStreet")):
        passes_gate = passes_gate or Geometry2D.segment_intersects_segment(previous,corner,
            gate-Vector2(70,0),gate+Vector2(70,0)) != null
        previous = corner
    verify(passes_gate,"one click from the approach to the first street routes through the gate opening")
    var smith: VillageResident = map.get_node("Residents/Smith")
    var smith_start: Vector2 = smith.position
    _walk_to(village,_spot(points,&"Well"))
    _key(village,KEY_E)
    verify(village.water_taken,"the visitor reaches the well and takes water using E")
    verify(smith.headwear != null and smith.position.distance_to(smith_start) > 2.0,
        "a skinned smith actually moves through the workshop")
    _walk_to(village,_spot(points,&"Merchant"))
    _key(village,KEY_E)
    verify(village._shop.visible and village.coins == 12,"the merchant opens trade without charging the visitor")
    _key(village,KEY_E)
    verify(not village._shop.visible and village.coins == 9 and village.rations == 1,"buying debits coins and grants a ration")
    _walk_to(village,_spot(points,&"Guard"))
    var visitor_position: Vector2 = village.visitor.position
    var static_shape: Vector2 = (map.get_node("StoneBridge") as Node2D).position
    _key(village,KEY_E)
    verify(village.village_phase == VillageSession.Phase.DEFENSE and village.hud.visible and village.units.visible and not village.visitor.visible, "the sentry switches to battle deployment")
    verify(village.get_instance_id() == original_scene_id and village.field == map and (map.get_node("StoneBridge") as Node2D).position == static_shape,
        "still exactly the same loaded village and bridge")
    verify(not village.started,"defense enters deployment before battle starts")
    for resident: VillageResident in village._residents:
        for frame: int in 1200:
            resident.advance_resident(DT)
            if not resident.moving and resident.path.is_empty():
                break
        verify(map.terrain_open(resident.alarm_destination) and resident.position.distance_to(resident.alarm_destination) < 3.0,
            "%s reaches a passable evacuation or sentry position" % resident.name)
    _key(village,KEY_ENTER)
    verify(village.started and not village.ended,"Enter starts the existing battle rules")
    for frame: int in 1500:
        village._physics_process(DT)
        if village.statistics["attacks"] >= 8:break
    verify(village.statistics["attacks"] >= 8,"enemies and defenders actually fight on the shared map")
    # Exercise the real victory rule without a long second battle in this lifecycle test.
    for regiment: LegionRegiment in village.regiments:
        if regiment.team == 1:regiment.withdrawn = true
    village._check_victory(0.0)
    verify(village.ended and not village.outcome.is_empty(),"victory resolves through the battle engine")
    _key(village,KEY_ENTER)
    verify(village.village_phase == VillageSession.Phase.AFTERMATH and village.visitor.visible and not village.units.visible,
        "post-battle Enter returns to village visit")
    verify(village.get_instance_id() == original_scene_id and village.field == map and village.visitor.position == visitor_position,
        "the same village and visitor position survive the entire battle")
    verify(village.water_taken and village._context == village.outcome,"village interaction and result survive the round trip")
    verify(village.coins == 9 and village.rations == 1 and smith.visible,"trade and local residents survive the defense")
    _walk_to(village,_spot(points,&"Well"))
    _key(village,KEY_E)
    verify(village.village_phase == VillageSession.Phase.AFTERMATH and village._context == "水囊已有水。",
        "the same well still works after the battle")
    village.free()
    _verify_routes()
    print("CREEK VILLAGE: ",checks-failures,"/",checks)
    quit(0 if failures == 0 else 1)

func _verify_routes() -> void:
    var village: VillageSession = VILLAGE_SCENE.instantiate() as VillageSession
    root.add_child(village)
    village.set_physics_process(false)
    village.started = true
    var map: LegionBattlefield = village.field
    verify(map.walk_segment(Vector2(2166,-238), Vector2(2305,-144), 24.0),
        "the workshop fence leaves the north street bend open")
    verify(map.walk_segment(Vector2(1937,589), Vector2(2096,622), 24.0)
        and map.walk_segment(Vector2(2096,622), Vector2(2208,681), 24.0),
        "the farm track can lead a formation to the southeast")
    var quay: Rect2 = map.layout.shore_platforms[0]
    var on_deck: Vector2 = quay.position + Vector2(16, quay.size.y * 0.5)
    verify(map.layout.river_contains(on_deck) and map.walk_segment(quay.get_center()+Vector2(123,0),on_deck),
        "the timber landing is walkable from the east bank")
    verify(not map.terrain_open(on_deck-Vector2(34,0)),
        "the landing does not form a third crossing")
    for regiment: LegionRegiment in village.regiments:
        regiment.withdrawn = true
    var squad: LegionRegiment = village.regiments[0]
    squad.withdrawn = false
    for crossing: int in [0, map.layout.ford_index]:
        var lane: Rect2 = map.layout.crossings[crossing]
        var start: Vector2 = Vector2(-430.0, lane.get_center().y)
        var target: Vector2 = Vector2(356.0, lane.get_center().y)
        squad.center = start
        squad.facing = Vector2.RIGHT
        squad.columns = 5
        squad.travel_columns = 5
        squad.submit(LegionCommand.create(target, Vector2.RIGHT, 5))
        for index: int in squad.soldiers.size():
            squad.soldiers[index].position = squad.slot(index)
        var narrowest: int = 5
        for frame: int in 2100:
            village._advance_regiment(squad, DT)
            for soldier: LegionSoldier in squad.soldiers:
                soldier.simulation_position = soldier.position
            village._advance_soldiers(squad, DT)
            narrowest = mini(narrowest, squad.travel_columns)
        verify(squad.center.distance_to(target) < 14.0 and squad.soldiers.all(
            func(soldier: LegionSoldier) -> bool: return soldier.position.x > lane.end.x + 70.0 and map.terrain_open(soldier.position)),
            "all nine soldiers make it past crossing %d" % crossing)
        verify(narrowest == map.layout.crossing_files[crossing] and squad.travel_columns == 5,
            "crossing %d narrows then restores a five-file line" % crossing)
    village.free()

func _spot(points: Node2D, label: StringName) -> Vector2:
    return (points.get_node(NodePath(String(label))) as Marker2D).position

func _walk_to(village: VillageSession, point: Vector2) -> void:
    var event: InputEventMouseButton = InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.position = village.get_canvas_transform()*point
    village._unhandled_input(event)
    for frame: int in 2400:
        village._physics_process(DT)
        if village.visitor.position.distance_to(point) < 2.0:break
    verify(village.visitor.position.distance_to(point) < 2.0,"visitor actually walks to %s" % point)

func _key(village: VillageSession, code: Key) -> void:
    var event: InputEventKey = InputEventKey.new()
    event.keycode = code
    event.pressed = true
    village._unhandled_input(event)

func verify(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        print("FAIL: ",label)
