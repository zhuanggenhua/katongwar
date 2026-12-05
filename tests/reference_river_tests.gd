extends SceneTree
## 原有会战回归继续使用原关卡夹具。本套检查实景参考版河畔村。

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
    call_deferred(&"run")

func run() -> void:
    var path: String = "res://scenes/reference_river_battle.tscn"
    var battle: LegionBattle = load(path).instantiate()
    root.add_child(battle)
    current_scene = battle
    battle.set_physics_process(false)
    var field: LegionBattlefield = battle.field
    var layout: BattlefieldLayout = field.layout
    verify(field.get_node_or_null("MeadowTiles") is TileMapLayer and not layout.river_banks.is_empty(), "the reference scenario uses the modular reference battlefield")
    var dependencies: PackedStringArray = ResourceLoader.get_dependencies(field.scene_file_path)
    for dependency: String in dependencies:
        if dependency.contains("res://assets/"):
            verify(dependency.contains("res://assets/world/"), "uses map artwork from the existing asset set: "+dependency.get_file())
    verify(battle.soldiers.size() == 72 and battle.soldiers.all(func(soldier: LegionSoldier) -> bool:
        return field.terrain_open(soldier.position)), "all 72 soldiers deploy on open terrain")
    verify(not field.terrain_open(_point(Vector2(475,445))), "water between crossings blocks movement")
    verify(not field.terrain_open(_point(Vector2(765,476))) and field.terrain_open(_point(Vector2(766,553))), "house bases block while adjoining frontage is open")
    verify(not field.clear_shot(_point(Vector2(754,400)),_point(Vector2(754,561))) and field.clear_shot(_point(Vector2(720,569)),_point(Vector2(943,566))),
        "terrace stops arrows while the street provides a firing lane")
    verify(field.terrain_open(layout.village_square.get_center()) and field.terrain_open(layout.ford_approach),
        "market objective and ford exit are accessible")
    var west: Vector2 = _point(Vector2(270,573))
    var east: Vector2 = _point(Vector2(727,574))
    _verify_crossing(battle,0,west,east)
    _verify_crossing(battle,1,_point(Vector2(350,176)),layout.ford_approach + Vector2(32,0))
    verify(not field.path_to(layout.ford_approach,layout.village_square.get_center()).is_empty(),
        "the east bank connects the ford to the market")
    print("REFERENCE BATTLEFIELD: ",checks-failures,"/",checks)
    battle.free()
    quit(0 if failures == 0 else 1)

func _verify_crossing(battle: LegionBattle, index: int, start: Vector2, goal: Vector2) -> void:
    var regiment: LegionRegiment = battle.regiments[index+4]
    for other: LegionRegiment in battle.regiments:
        other.withdrawn = other != regiment
    regiment.center = start
    regiment.destination = start
    regiment.facing = Vector2.RIGHT
    regiment.desired_facing = Vector2.RIGHT
    for i: int in regiment.soldiers.size():
        regiment.soldiers[i].position = regiment.slot(i)
    verify(regiment.soldiers.all(func(soldier: LegionSoldier) -> bool:
        return battle.field.terrain_open(soldier.position)), "formation can assemble at the entrance of crossing %s" % index)
    regiment.submit(LegionCommand.create(goal,Vector2.RIGHT,3))
    var files: int = 3
    var saw_lane: bool = false
    for frame: int in 2700:
        battle._advance_regiment(regiment,1.0/60.0)
        battle._advance_soldiers(regiment,1.0/60.0)
        if regiment.crossing_id == index:
            saw_lane = true
            files = mini(files,regiment.actual_columns())
        if regiment.settled and regiment.crossing_phase == 0 and regiment.center.distance_to(goal) < 14.0:
            break
    var formation_arrived: bool = regiment.soldiers.all(func(soldier: LegionSoldier) -> bool:
        return soldier.position.distance_to(regiment.slot(soldier.slot_index)) < 31.0 and not battle.field.layout.river_contains(soldier.position))
    print("Crossing ",index,": files=",files," center=",regiment.center," goal=",goal," stage=",regiment.crossing_phase)
    verify(saw_lane and files == battle.field.layout.crossing_files[index], "uses the intended lane and column width %s" % index)
    verify(formation_arrived and regiment.center.distance_to(goal) < 14.0 and regiment.crossing_phase == 0,
        "the entire formation clears and reforms after crossing %s" % index)

func _point(pixel: Vector2) -> Vector2:
    return (pixel - Vector2(490,570))*2.5 + Vector2(0,96)

func verify(condition: bool, description: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        print("FAIL: ",description)
