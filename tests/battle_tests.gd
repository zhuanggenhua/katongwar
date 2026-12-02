extends SceneTree

var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
    call_deferred(&"run")

func verify(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failures.append(label)
        print("FAIL: ",label)

func _verify_enemy_tactics() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    battle.started = true
    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment.id not in [0,1,4]
    var guard: LegionRegiment = battle.regiments[4]
    var first: LegionRegiment = battle.regiments[0]
    var threat: LegionRegiment = battle.regiments[1]
    guard.center = Vector2(310,120)
    first.center = Vector2(-130,90)
    threat.center = Vector2(-430,220)
    battle._enemy_orders()
    verify(guard.target == first,"enemy guard initially follows nearest target")
    threat.center = Vector2(171,160)
    battle._enemy_orders()
    verify(guard.target == threat,"enemy guard responds to a much closer threat")
    first.center = Vector2(175,107)
    battle._enemy_orders()
    verify(guard.target == threat,"enemy guard does not oscillate between nearly equal threats")

    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment.id not in [0,3,7]
    first.center = Vector2(-430,100)
    var raiders: LegionRegiment = battle.regiments[7]
    var blocking: LegionRegiment = battle.regiments[3]
    battle._enemy_orders()
    verify(raiders.ai_stage == 1 and raiders.target == null and raiders.destination.x < -235.0,"raiders try an open ford")
    blocking.center = Vector2(52,-325)
    battle._enemy_orders()
    verify(raiders.target == blocking and raiders.commands.is_empty(),"raiders respond to a contested ford")

    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment.id not in [0,1,6]
    var archers: LegionRegiment = battle.regiments[6]
    threat.center = Vector2(-160,96)
    first.center = Vector2(-390,220)
    battle._enemy_orders()
    verify(archers.destination.x >= 158.0 and archers.destination.x <= 260.0,"archers find a near-bank firing line")
    var bow: LegionSoldier = archers.soldiers[0]
    var behind_cover: LegionSoldier = first.soldiers[0]
    var exposed: LegionSoldier = threat.soldiers[0]
    for soldier: LegionSoldier in battle.soldiers:
        soldier.alive = soldier in [bow,behind_cover,exposed]
    battle.field.obstacles = [Rect2(-378,91,40,31)]
    bow.position = Vector2(-417,105)
    behind_cover.position = Vector2(-290,105)
    exposed.position = Vector2(-270,238)
    verify(battle._nearest_enemy(bow,260.0,true) == exposed,"an exposed unit wins over a closer target behind cover")
    battle.free()
func _verify_individual_contact() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    battle.started = true
    battle.ai_timer = 9999.0
    var blue: LegionRegiment = battle.regiments[0]
    var red: LegionRegiment = battle.regiments[4]
    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment not in [blue,red]
    for regiment: LegionRegiment in [blue,red]:
        regiment.center = Vector2(-697 if regiment == blue else -357,192)
        for soldier: LegionSoldier in regiment.soldiers:
            soldier.position = regiment.slot(soldier.slot_index)
        var opponent: LegionRegiment = red if regiment == blue else blue
        regiment.submit(LegionCommand.create(opponent.center,regiment.facing,4,opponent))
    var origin: Vector2 = blue.center
    blue.engaged_count = 1
    battle._advance_regiment(blue,1.0/60.0)
    verify(blue.center.x > origin.x,"one soldier reaching contact does not stop an entire frontage")
    blue.center = origin
    blue.engaged_count = 0
    blue.path.clear()
    var starts: Array[float] = [-1.0,-1.0,-1.0,-1.0]
    for frame: int in 300:
        battle._physics_process(1.0/60.0)
        for index: int in starts.size():
            if starts[index] < 0.0 and blue.soldiers[index].attack_time > 0.0:
                starts[index] = battle.elapsed
    verify(starts.min() > 0.0 and starts.max()-starts.min() > 0.12,"front files begin native attacks at different times")
    verify(battle.statistics["attacks"] >= 4,"independent contact still lands real animation hits")
    battle.free()

func _verify_arrow_flight() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    var shooter: LegionSoldier = battle.regiments[2].soldiers[0]
    var target: LegionSoldier = battle.regiments[6].soldiers[0]
    var durations: Array[float] = []
    var tower_flags: Array[bool] = []
    var origins: Array[Vector2] = []
    battle.combat.arrow_released.connect(
        func(origin: Vector2, _target: Vector2, flight: float, from_tower: bool, _ground: Vector2) -> void:
            durations.append(flight)
            tower_flags.append(from_tower)
            origins.append(origin)
    )

    for from_tower: bool in [false, true]:
        shooter.set_tower_height(160.0 if from_tower else 0.0)
        shooter.begin_attack(target, 8.0, true)
        shooter.on_native_event("OnProjectileRelease")
        shooter.on_native_event("OnAttackHit")

        var health: float = target.health
        var flight: float = 0.48 if from_tower else 0.3
        battle.combat.advance_projectiles(flight - 0.01)
        battle.combat.apply_ready_strikes()
        verify(target.health == health, "arrow does not hit before flight time, tower=%s" % from_tower)
        battle.combat.advance_projectiles(0.02)
        battle.combat.apply_ready_strikes()
        verify(target.health < health, "arrow resolves after flight time, tower=%s" % from_tower)
        shooter.cancel_attack()

    verify(durations == [0.3, 0.48] and tower_flags == [false, true], "one release per attack with ground and tower flight times")
    verify(origins.size() == 2 and is_equal_approx(origins[0].y - origins[1].y, 160.0), "tower arrow launches from the elevated bow")
    verify(battle.statistics["arrows"] == 2, "two completed arrows increment hit statistics exactly twice")
    battle.free()

func run() -> void:
    _verify_arrow_flight()
    _verify_enemy_tactics()
    _verify_individual_contact()
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    current_scene = battle
    battle.set_physics_process(false)
    battle.field.set_process(false)
    verify(battle.soldiers.size() == 80, "80 soldiers")
    verify(battle.regiments.size() == 8, "8 regiments")
    for i: int in range(4):
        verify(battle.regiments[i].stats == battle.regiments[i+4].stats, "same faction rules %d" % i)
    var r: LegionRegiment = battle.regiments[0]
    var s: LegionSoldier = r.soldiers[0]
    var before: float = s.health
    var result: LegionSoldier.HitResult = s.receive_hit(20,s.position+Vector2(60,0))
    verify(result.blocked and is_equal_approx(before-s.health,7.0), "front shield blocks")
    before = s.health
    result = s.receive_hit(20,s.position-Vector2(60,0))
    verify(not result.blocked and is_equal_approx(before-s.health,25.0), "rear bypasses shield")
    s.shield = 1
    result = s.receive_hit(20,s.position+Vector2(60,0))
    verify(result.broken and s.shield == 0, "shield breaks")
    s.health = r.stats.health
    s.shield = r.stats.shield
    r.morale = 100
    r.order(Vector2(-250,80),Vector2.DOWN,6)
    verify(r.columns == 6 and r.desired_facing == Vector2.DOWN, "formation width and facing")
    var previous: Vector2 = r.slot(0)
    verify(previous.distance_to(r.slot(1)) > 30, "formation has distinct slots")
    r.lose_morale(90)
    verify(r.routing and r.target == null and not r.selected, "morale routes and cancels attack")
    verify(not r.rally(), "cannot immediately rally")
    r.rout_time = 6
    r.morale = 35
    verify(r.rally() and not r.routing and r.morale == 50, "rally after recovery")
    r.morale = 100
    verify(not battle.field.terrain_open(Vector2(0,-160)), "river impassable")
    verify(battle.field.terrain_open(Vector2(0,96)), "bridge passable")
    verify(battle.field.terrain_open(Vector2(0,-320)), "ford passable")
    var path: PackedVector2Array = battle.field.path_to(Vector2(-350,20),Vector2(350,20))
    verify(not path.is_empty() and path[-1].distance_to(Vector2(350,20))<2.0, "cross-river path reaches destination")
    var path_valid: bool = true
    var path_previous: Vector2 = Vector2(-350,20)
    for point: Vector2 in path:
        if not battle.field.walk_segment(path_previous,point,0.0):path_valid=false
        path_previous=point
    verify(path_valid,"path stays on land and crossings")
    # Exercise actual manager ticks and shared combat with both armies ordered to engage.
    battle.started = true
    for i: int in range(4):
        battle.regiments[i].target = battle.regiments[i+4]
    var invalid_positions: int = 0
    var peak_ms: float = 0
    var accumulated_ms: float = 0
    for frame: int in range(7200):
        var begin: int = Time.get_ticks_usec()
        battle._physics_process(1.0/60.0)
        var cost: float = float(Time.get_ticks_usec()-begin)/1000.0
        accumulated_ms+=cost
        peak_ms=maxf(peak_ms,cost)
        if frame%120 == 0:
            for soldier: LegionSoldier in battle.soldiers:
                if soldier.alive and not soldier.regiment.withdrawn and not battle.field.terrain_open(soldier.position):invalid_positions+=1
    verify(battle.statistics["attacks"] > 50, "real combat produces attacks")
    verify(battle.statistics["blocks"] > 0, "real combat shield blocks")
    verify(battle.statistics["arrows"] > 0, "real combat archers fire")
    verify(battle.statistics["breaks"] > 0, "real combat breaks shields")
    verify(battle.statistics["charges"] > 0, "real combat charges")
    verify(battle.regiments[3].living_count() < 8 or battle.regiments[7].living_count() < 8, "short-reach formations actually engage across ford")
    verify(invalid_positions == 0, "soldiers do not enter blocked terrain")
    battle.ended = false
    battle.spell_targeting = true
    battle.spell_ready = 0.0
    battle.tactical_pause = true
    var old_time: float = battle.elapsed
    battle._physics_process(0.5)
    verify(battle.elapsed == old_time, "pause freezes simulation")
    battle.cast_spell(Vector2.ZERO)
    verify(battle.statistics["spells"] == 0, "pause prevents spell execution")
    battle.tactical_pause = false
    battle.cast_spell(Vector2.ZERO)
    battle.spell_targeting = true
    battle.cast_spell(Vector2.ZERO)
    verify(battle.statistics["spells"] == 1 and battle.spell_ready == 20, "spell cooldown prevents repeated casts")
    # Two reduced ranks must still close to melee range; this caught the fixed 85px stop gap.
    var a: LegionRegiment = battle.regiments[3]
    var b: LegionRegiment = battle.regiments[7]
    for reg: LegionRegiment in battle.regiments:
        reg.withdrawn = reg != a and reg != b
    for reg: LegionRegiment in [a,b]:
        reg.withdrawn = false
        reg.routing = false
        reg.morale = 100
        reg.columns = 4
        reg.center = Vector2(-60 if reg==a else 60,-320)
        reg.facing = Vector2.RIGHT if reg==a else Vector2.LEFT
        reg.desired_facing = reg.facing
        reg.target = b if reg==a else a
        reg.path.clear()
        reg.repath_time = 0
        for i: int in reg.soldiers.size():
            reg.soldiers[i].alive = i<2
            reg.soldiers[i].health = 95
            reg.soldiers[i]._outcome_clip = &""
            reg.soldiers[i]._death_finished = false
            reg.soldiers[i].attack_time = 0
            reg.soldiers[i].cooldown = 0
            reg.soldiers[i].position = reg.slot(i%2)
            reg.soldiers[i].repath_time = 0
            reg.soldiers[i].path.clear()
        for i: int in range(2):reg.soldiers[i].position = reg.slot(i)
    var old_attacks: int = battle.statistics["attacks"]
    battle.speed = 1
    battle.ended = false
    battle.ai_timer = 999
    for i: int in range(1200):battle._physics_process(1.0/60.0)
    verify(battle.statistics["attacks"] > old_attacks, "depleted short-reach ranks close and attack")
    print("COMBAT: ",JSON.stringify(battle.statistics))
    print("SIMULATION: 120 seconds; mean tick ", accumulated_ms/7200.0," ms; peak ",peak_ms," ms")
    print("RESULT: ",checks-failures.size(),"/",checks," passed; failures=",failures)
    battle.free()
    await process_frame
    quit(0 if failures.is_empty() else 1)
