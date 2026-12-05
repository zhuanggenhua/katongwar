extends SceneTree
## 从正式3D试验入口验证真实CharacterBody位移；不代表渲染或手感验收。

var checks: int = 0
var failures: Array[String] = []
var session: Full3dSession
var world: Full3dWorld

func _initialize() -> void:
    call_deferred(&"run")

func verify(ok: bool,message: String) -> void:
    checks += 1
    if not ok:
        failures.append(message)
        print("FAIL: ",message)

func frames(count: int) -> void:
    for index: int in count:
        await physics_frame

func load_battle() -> void:
    session = load("res://experiments/full3d/battle.tscn").instantiate() as Full3dSession
    root.add_child(session)
    current_scene = session
    world = session.world
    Engine.time_scale = 4.0
    await frames(8)

func isolate(blue: Full3dSquad,red: Full3dSquad) -> void:
    world._ai_timer = 100000.0
    for squad: Full3dSquad in world.squads:
        squad.withdrawn = squad != blue and squad != red
        squad.target = null
        for unit: Full3dUnit in squad.units:
            unit.stop_attack()
    world.clear_selection()
    blue.selected = true

func place_fixture(squad: Full3dSquad,center: Vector3) -> void:
    # 测试布置双方在同一开阔侧；不是运行时命令，也不用于证明通过城门。
    squad.center = center
    squad.destination = center
    squad.force_move = false
    squad.path.clear()
    for unit: Full3dUnit in squad.units:
        unit.global_position = squad.slot(unit.slot_index)+Vector3.UP*0.04
        unit.velocity = Vector3.ZERO
        unit.invalidate_move()

func run() -> void:
    await load_battle()
    verify(world.squads.size() == 8 and world.living_total(0) == 36 and world.living_total(1) == 36,"actual entry creates eight squads and 72 real units")
    verify(world._navigation_ready,"authored navigation map synchronizes")
    var guard: Full3dSquad = world.squads[0]
    var friend: Full3dSquad = world.squads[1]
    var foe: Full3dSquad = world.squads[4]
    verify(guard.units[0].visual.skeleton != null and guard.units[0] is CharacterBody3D,"actual entry uses original 3D skeleton and CharacterBody3D")
    verify(guard.units[0].facing.dot(Vector3.RIGHT) > 0.99 and foe.units[0].facing.dot(Vector3.LEFT) > 0.99,"both teams initially face the enemy")
    world.tactical_pause = true
    world.select_squad(0)
    var before: Vector3 = guard.center
    var before_destination: Vector3 = guard.destination
    var before_front: Vector3 = guard.front
    var before_columns: int = guard.columns
    guard.target = foe
    for bad: Vector3 in [Vector3(15,0,0),Vector3(-15,8,0),Vector3(-55,0,0),Vector3(-6,0,0)]:
        world.order_selected(bad,Vector3.LEFT,9)
        verify(guard.center == before and guard.destination == before_destination and guard.front == before_front and guard.columns == before_columns and guard.target == foe,"rejected deployment preserves every prior order field: %s" % bad)
    world.order_selected(Vector3(-15,0,0),Vector3.RIGHT,3)
    verify(guard.center.is_equal_approx(Vector3(-15,0,0)) and guard.target == null and not guard.force_move,"legal deployment commits position, facing and empty target")
    var valid_slots: bool = true
    for unit: Full3dUnit in guard.units:
        valid_slots = valid_slots and world.blue_deployment.has_point(Vector2(unit.position.x,unit.position.z)) and absf(unit.position.y-0.04) < 0.02
    verify(valid_slots,"deployed members all remain on physical ground inside zone")
    world.select_squad(1,true)
    world.order_selected(Vector3(-20,0,0),Vector3.RIGHT,6)
    verify(guard.columns+friend.columns == 6 and guard.columns == 3 and friend.columns == 3,"six dragged frontage files shared across two nine-person squads")
    var min_spacing: float = INF
    for a: Full3dUnit in guard.units:
        for b: Full3dUnit in friend.units:
            min_spacing = minf(min_spacing,a.position.distance_to(b.position))
    verify(min_spacing >= Full3dUnit.BODY_RADIUS*2.0,"multi-squad frontage preserves capsule spacing")
    before = guard.center
    var friend_before: Vector3 = friend.center
    world.order_selected(Vector3(-7,0,0),Vector3.RIGHT,6)
    verify(guard.center == before and friend.center == friend_before,"invalid group deployment is atomic")
    world.order_selected(Vector3(-20,0,0),Vector3.RIGHT,1)
    verify(guard.columns == 1 and friend.columns == 1,"frontage narrower than selection still allocates one file per squad")
    world.select_squad(0)
    world.order_selected(Vector3(-15,0,0),Vector3.RIGHT,3)
    isolate(guard,foe)
    place_fixture(foe,Vector3(45,0,0))
    world.start_battle()
    world._ai_timer = 100000.0
    world.tactical_pause = false
    var initial: PackedVector3Array = PackedVector3Array()
    for unit: Full3dUnit in guard.units:
        initial.append(unit.position)
    world.order_selected(Vector3(13,0,0),Vector3.RIGHT,3)
    var wall_crossings: int = 0
    var previous: PackedVector3Array = initial.duplicate()
    var arrived: bool = false
    for frame: int in 1300:
        await physics_frame
        arrived = true
        for index: int in guard.units.size():
            var unit: Full3dUnit = guard.units[index]
            var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(previous[index]+Vector3.UP*0.8,unit.position+Vector3.UP*0.8,1)
            if previous[index].distance_to(unit.position) > 0.001 and not world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
                wall_crossings += 1
            previous[index] = unit.position
            if Vector2(unit.position.x-guard.slot(unit.slot_index).x,unit.position.z-guard.slot(unit.slot_index).z).length() > 0.45 or unit.position.x < 8.0:
                arrived = false
        if arrived:
            break
    var minimum_move: float = INF
    for index: int in guard.units.size():
        minimum_move = minf(minimum_move,guard.units[index].position.distance_to(initial[index]))
    print("MOVEMENT minimum_member_displacement=",minimum_move," arrived=",arrived," center=",guard.center," wall_crossings=",wall_crossings)
    verify(minimum_move > 20.0,"every actual CharacterBody moves more than 20m through the open gate")
    verify(arrived,"all nine real bodies reach destination slots on opposite side")
    verify(wall_crossings == 0,"continuous physics displacement never crosses wall/door geometry")
    await frames(30) # 到阵容差内之后，允许最后一步缓停，再检查持续静止。
    var resting: PackedVector3Array = PackedVector3Array()
    for unit: Full3dUnit in guard.units:
        resting.append(unit.position)
    await frames(90)
    var rest_drift: float = 0.0
    for index: int in guard.units.size():
        rest_drift = maxf(rest_drift,guard.units[index].position.distance_to(resting[index]))
    print("REST maximum_member_drift=",rest_drift)
    verify(rest_drift < 0.10,"arrived bodies settle instead of continuously oscillating")
    world.tactical_pause = true
    var paused_position: Vector3 = guard.units[0].position
    var paused_animation: float = guard.units[0].visual.animation.current_animation_position
    await frames(10)
    verify(guard.units[0].position == paused_position and guard.units[0].visual.animation.current_animation_position == paused_animation,"local tactical pause freezes physics and native animation clock")
    friend.withdrawn = false
    world.select_squad(1,true)
    world.order_selected(Vector3(20,0,0),Vector3.RIGHT,36)
    verify(guard.columns == 9 and friend.columns == 9,"oversized dragged total frontage caps each squad at living personnel")
    friend.withdrawn = true
    world.select_squad(0)
    world.tactical_pause = false
    place_fixture(foe,Vector3(20,0,0))
    guard.order(guard.center,Vector3.RIGHT,3,foe)
    foe.order(foe.center,Vector3.LEFT,3,guard)
    var original_layout: int = guard.layout_count
    var original_index: int = guard.units[8].slot_index
    for frame: int in 1000:
        await physics_frame
        if world.melee_contacts > 25 and guard.living_count()+foe.living_count() < 18:
            break
    print("COMBAT contacts=",world.melee_contacts," alive=",guard.living_count(),"/",foe.living_count())
    verify(world.melee_contacts > 25,"actual bodies close distance and deliver native-animation contact events")
    verify(guard.living_count()+foe.living_count() < 18,"native melee contact produces real casualties")
    verify(guard.layout_count == original_layout and guard.units[8].slot_index == original_index,"casualties do not compact formation slots during combat")
    var corpse: Full3dUnit = null
    for unit: Full3dUnit in guard.units+foe.units:
        if not unit.alive:
            corpse = unit
            break
    verify(corpse != null and is_instance_valid(corpse) and corpse.is_inside_tree() and corpse.visual.active_clip == corpse.profile.death_clip,"dead member retains original death animation and remains in battlefield")
    var weak_guard: WeakRef = weakref(guard)
    guard = null
    friend = null
    foe = null
    corpse = null
    session.queue_free()
    world = null
    session = null
    await frames(3)
    verify(weak_guard.get_ref() == null,"battle reload releases mutually targeted RefCounted squads")
    await load_battle()
    var archer: Full3dSquad = world.squads[2]
    var victim: Full3dSquad = world.squads[4]
    isolate(archer,victim)
    place_fixture(archer,Vector3(15,0,0))
    place_fixture(victim,Vector3(28,0,0))
    archer.target = victim
    world.start_battle()
    world._ai_timer = 100000.0
    for frame: int in 400:
        await physics_frame
        if world.ranged_hits > 8:
            break
    print("RANGED original_arrow_releases=",world.ranged_releases," landed_hits=",world.ranged_hits)
    verify(world.ranged_releases > 0 and world.ranged_hits > 0,"original crossbow shoot animation launches actual arrow model and lands shared damage")
    session.queue_free()
    await frames(3)
    print("FULL3D ",checks-failures.size(),"/",checks," passed")
    quit(0 if failures.is_empty() else 1)
