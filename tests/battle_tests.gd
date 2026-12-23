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
    guard.center = Vector2(-310,120)
    first.center = Vector2(130,90)
    threat.center = Vector2(430,220)
    battle._enemy_orders()
    verify(guard.target == first,"enemy guard initially follows nearest target")
    threat.center = Vector2(-171,160)
    battle._enemy_orders()
    verify(guard.target == threat,"enemy guard responds to a much closer threat")
    first.center = Vector2(-175,107)
    battle._enemy_orders()
    verify(guard.target == threat,"enemy guard does not oscillate between nearly equal threats")

    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment.id not in [0,3,7]
    first.center = Vector2(430,100)
    var raiders: LegionRegiment = battle.regiments[7]
    var blocking: LegionRegiment = battle.regiments[3]
    battle._enemy_orders()
    verify(raiders.ai_stage == 1 and raiders.target == null and raiders.destination.x > 235.0,"raiders try an open ford")
    var ford: Vector2 = battle.field.layout.crossings[battle.field.layout.ford_index].get_center()
    blocking.center = ford + Vector2(52,0)
    battle._enemy_orders()
    verify(raiders.target == blocking and raiders.commands.is_empty(),"raiders respond to a contested ford")

    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment.id not in [0,1,6]
    var archers: LegionRegiment = battle.regiments[6]
    threat.center = Vector2(160,96)
    first.center = Vector2(390,220)
    battle._enemy_orders()
    verify(archers.destination.x <= -158.0 and archers.destination.x >= -260.0,"archers find a near-bank firing line")
    guard.withdrawn = false
    guard.crossing_phase = 1
    guard.crossing_id = 0
    guard.crossing_direction = 1.0
    archers.center = Vector2(-175,113)
    archers.destination = archers.center
    threat.center = Vector2(90,113)
    battle._enemy_orders()
    var bridge: Rect2 = battle.field.layout.crossings[0]
    verify(absf(archers.destination.y-bridge.get_center().y) >= bridge.size.y*0.5+28.0,"archers vacate the bridge lane for friendly melee columns")
    var bow: LegionSoldier = archers.soldiers[0]
    var behind_cover: LegionSoldier = first.soldiers[0]
    var exposed: LegionSoldier = threat.soldiers[0]
    for soldier: LegionSoldier in battle.soldiers:
        if soldier not in [bow, behind_cover, exposed]: soldier.health = 0.0
    battle.field.shot_obstacles = [Rect2(-378,91,40,31)]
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
        regiment.columns = 4
        regiment.travel_columns = 4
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

func _verify_tower_garrison() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    battle.started = true
    battle.ai_timer = 9999.0
    var archers: LegionRegiment = battle.regiments[2]
    var enemy: LegionRegiment = battle.regiments[7]
    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment not in [archers, enemy]
    enemy.center = Vector2(216,68)
    enemy.destination = enemy.center
    for soldier: LegionSoldier in enemy.soldiers:
        soldier.position = enemy.slot(soldier.slot_index)
        soldier.health = 500.0

    var tower: LegionBattle.ArrowTower = battle.arrow_towers[0]
    var tower_footprint: Rect2 = battle.field.obstacle_footprint(tower)
    verify(tower.capacity() == 9 and battle.field.shot_obstacles.has(tower_footprint),
        "the nine-seat tower is present and its own footprint participates in sight checks")
    var original_art: Sprite2D = tower.get_node_or_null("OriginalTowerArt") as Sprite2D
    verify(original_art != null and original_art.texture == preload("res://assets/world/props/Tower_01.png")
        and original_art.scale.x > 1.0 and is_equal_approx(original_art.scale.x, original_art.scale.y),
        "the tower uses the original texture enlarged by the same factor on both axes")
    verify(battle.field.terrain_open(tower.entrance_point()), "the tower's approach opens onto traversable ground")
    var tower_point: Vector2 = tower.position + tower.deck_slots[4] - Vector2(0.0,tower.deck_height)
    var origins: Dictionary[Vector2,bool] = {}
    battle.combat.arrow_released.connect(
        func(_origin: Vector2, _target: Vector2, _flight: float, from_tower: bool, ground: Vector2) -> void:
            if from_tower:origins[ground] = true
    )

    battle._select_card(2)
    _right_click(battle, tower_point)
    verify(tower.group == archers, "right click on the actual deck assigns the selected archers")
    for frame: int in 960:
        battle._physics_process(1.0/60.0)
        if origins.size() == 9:break

    verify(tower.occupied_slots() == 9 and archers.living_count() == 9, "all nine living archers occupy the deck")
    var seated_positions: Dictionary[Vector2,bool] = {}
    for soldier: LegionSoldier in archers.soldiers:
        if tower.on_deck(soldier):
            seated_positions[soldier.position - tower.position] = true
    var all_slots_used: bool = seated_positions.size() == tower.capacity()
    for slot: Vector2 in tower.deck_slots:
        all_slots_used = all_slots_used and seated_positions.has(slot)
    verify(all_slots_used, "all nine troops stand on distinct authored positions")
    verify(origins.size() == 9, "all nine original troops release arrows from their elevated stations")
    var defender: LegionSoldier = archers.soldiers[0]
    for soldier: LegionSoldier in archers.soldiers:
        if tower_footprint.has_point(soldier.position):
            defender = soldier
            break
    var hostile_shooter: LegionSoldier = enemy.soldiers[0]
    # Isolate the deck slot as a target and use an otherwise open line from across the apron.
    var original_hp: Array[float] = []
    for soldier: LegionSoldier in archers.soldiers:
        original_hp.append(soldier.health)
        if soldier != defender: soldier.health = 0.0
    hostile_shooter.position = Vector2(216,68)
    verify(battle._nearest_enemy(hostile_shooter,390.0,true) == defender,
        "ground fire can target a deck occupant past the tower's own footprint")
    for i: int in archers.soldiers.size():
        archers.soldiers[i].health = original_hp[i]

    var withdrawal: Vector2 = Vector2(610,106)
    _right_click(battle, withdrawal)
    for frame: int in 900:
        battle._physics_process(1.0/60.0)
        if tower.group == null and archers.center.distance_to(withdrawal) < 12.0 and archers.settled:break
    verify(tower.group == null and archers.center.distance_to(withdrawal) < 12.0 and archers.soldiers.all(
        func(soldier: LegionSoldier) -> bool: return soldier.tower_height == 0.0 and soldier.position.distance_to(withdrawal) < 85.0),
        "right click away clears the tower and reunites all nine troops at their next order")

    _right_click(battle, tower_point)
    for frame: int in 720:
        battle._physics_process(1.0/60.0)
        if tower.has_members_above_ground():break
    verify(tower.has_members_above_ground() and tower.occupied_slots() == 0, "the first archer enters the tower before appearing on the deck")
    _right_click(battle, withdrawal)
    for frame: int in 720:
        battle._physics_process(1.0/60.0)
        if tower.group == null and archers.settled and archers.center.distance_to(withdrawal) < 12.0:break
    verify(tower.group == null and archers.soldiers.all(
        func(soldier: LegionSoldier) -> bool: return soldier.tower_height == 0.0), "changing the order during entry returns the archer to ground and frees the tower")
    battle.free()

func _right_click(battle: LegionBattle, point: Vector2) -> void:
    var event: InputEventMouseButton = InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_RIGHT
    event.position = battle.get_canvas_transform() * point
    event.pressed = true
    battle._unhandled_input(event)
    event.pressed = false
    battle._unhandled_input(event)

func _verify_village_rules() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    var field: LegionBattlefield = battle.field
    var downstream: Vector2 = Vector2(field.layout.river_center(1120.0),1120.0)
    verify(downstream.x > field.layout.river_half_width and not field.terrain_open(downstream),"the downstream river bend blocks movement where the water is drawn")
    verify(field.terrain_open(Vector2(0,1120.0)),"the land left by the downstream bend stays traversable")
    var outer_route: PackedVector2Array = field.path_to(Vector2(-1300,200),Vector2(1540,490))
    verify(not outer_route.is_empty() and outer_route[-1].distance_to(Vector2(1540,490)) < 35.0,"pathfinding connects staging grounds across several screens")
    var center: Vector2 = Vector2(16,112)
    var cell: Vector2i = field.cell_at(center)
    var west: Vector2 = Vector2(-48,112)
    var east: Vector2 = Vector2(80,112)
    field.set_cell_obstruction(cell,true,false)
    verify(field.grid.is_point_solid(cell) and not field.walk_segment(west,east),"temporary obstruction blocks the grid and direct movement")
    verify(field.clear_shot(west,east),"movement-only obstruction keeps the shooting lane open")
    var detour: PackedVector2Array = field.path_to(west,east)
    verify(detour.size() > 1 and detour[-1] == east,"a new route avoids the blocked bridge cell")
    field.set_cell_obstruction(cell,false,true)
    verify(field.walk_segment(west,east) and not field.clear_shot(west,east),"shot-only obstruction keeps the movement lane open")
    field.set_cell_obstruction(cell,false,false)
    verify(not field.grid.is_point_solid(cell) and field.clear_shot(west,east),"removing an obstruction restores the bridge cell and shooting lane")
    var guard: LegionRegiment = battle.regiments[0]
    var invader: LegionRegiment = battle.regiments[4]
    guard.lose_morale(100.0)
    guard.center = field.layout.retreat_zones[1].get_center()
    battle._advance_regiment(guard,1.0/60.0)
    verify(not guard.withdrawn,"a routed defender cannot withdraw through the attacker's exit")
    guard.center = field.layout.retreat_zones[0].get_center()
    battle._advance_regiment(guard,1.0/60.0)
    verify(guard.withdrawn,"the defender withdraws at its own exit")
    invader.center = field.layout.village_square.get_center()
    var reserve: LegionRegiment = battle.regiments[3]
    reserve.center = field.layout.village_square.end + Vector2(100,0)
    battle._check_victory(field.layout.capture_seconds - 1.0)
    verify(not battle.ended and battle.village_capture_elapsed > 0.0,"uncontested attackers start capturing the village")
    reserve.center = invader.center
    battle._check_victory(1.0)
    verify(not battle.ended and battle.village_capture_elapsed == 0.0,"returning defenders interrupt the capture")
    reserve.center = field.layout.village_square.end + Vector2(100,0)
    battle._check_victory(field.layout.capture_seconds)
    verify(battle.ended and battle.village_capture_elapsed >= field.layout.capture_seconds,"continuous capture ends the battle while defenders still live")
    battle.free()

func _verify_east_retreat_route() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    var guard: LegionRegiment = battle.regiments[0]
    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment != guard
    guard.lose_morale(100.0)
    for frame: int in range(3600):
        battle._advance_regiment(guard,1.0/60.0)
        if guard.withdrawn:
            break
        battle._advance_soldiers(guard,1.0/60.0)
    verify(guard.withdrawn and guard.living_count() == guard.initial_count,"the full east guard escapes from deployment to its distant retreat route")
    battle.free()

func _verify_depleted_ford_contact() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    battle.set_physics_process(false)
    battle.started = true
    battle.ai_timer = 999.0
    var layout: BattlefieldLayout = battle.field.layout
    var ford: Vector2 = layout.crossings[layout.ford_index].get_center()
    var first: LegionRegiment = battle.regiments[3]
    var second: LegionRegiment = battle.regiments[7]
    for regiment: LegionRegiment in battle.regiments:
        regiment.withdrawn = regiment not in [first,second]
    # Isolate the depleted clash from prior battles' corridor, fatigue and slot state.
    for regiment: LegionRegiment in [first,second]:
        var on_west: bool = regiment == first
        regiment.center = ford + Vector2(-60.0 if on_west else 60.0,5.0)
        regiment.facing = Vector2.RIGHT if on_west else Vector2.LEFT
        regiment.desired_facing = regiment.facing
        regiment.target = second if on_west else first
        regiment.layout_count = 2
        for index: int in regiment.soldiers.size():
            if index >= 2: regiment.soldiers[index].health = 0.0
        for index: int in 2:
            regiment.soldiers[index].position = regiment.slot(index)
    for frame: int in range(1200):
        battle._physics_process(1.0/60.0)
    verify(battle.statistics["attacks"] > 0,"depleted short-reach ranks close and attack")
    battle.free()

func _verify_soldier_state() -> void:
    # 纯规则不需要实例化角色或 AnimationPlayer。
    var state := LegionSoldier.CombatState.new()
    state.reset(42.0, 0.0, 0, 0)
    verify(state.start_attack(0.5, false, true, 10.0), "attack opens a contact window")
    var recovery := state.cooldown
    verify(not state.start_attack(2.0, true, false) and state.cooldown == recovery, "active action cannot be overwritten")
    verify(not state.take_contact(true) and state.take_contact(false) and not state.take_contact(false), "one valid contact only")
    state.finish_step(0.6)
    state.tick(2.0)
    verify(state.start_attack(0.5, false, false) and state.cooldown == recovery and not state.take_contact(false), "structure uses same clock without a second hit")
    state.stop_attack(true)
    verify(is_equal_approx(state.cooldown, 0.3), "active interruption")
    state.reset(20.0, 0.0, 0, 0)
    state.start_attack(1.0, true, true, 9.0)
    var hit := state.receive_hit(50.0, Vector2.RIGHT, Vector2.RIGHT, false, 0.3, 5)
    verify(hit.killed and not state.alive and not state.take_contact(true) and hit.impact_morale_loss == 18.0, "death cancels release")
    verify(not state.receive_hit(50.0, Vector2.RIGHT, Vector2.RIGHT, false, 0.3, 5).killed, "no second death")
    state.reset(10.0, 4.0, 0, 0)
    verify(state.alive and state.shield == 4.0 and state.hit_time == 0.0 and not state.take_contact(true), "reset clears stale actions")

func _verify_wounded_roster() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    var config := BattleEncounterConfig.new()
    config.defender_roster = [{"count": 3, "health": [0.0, 42.0]}]
    battle.encounter_config = config
    root.add_child(battle)
    battle.set_physics_process(false)
    var line := battle.regiments[0]
    verify(line.living_count() == 2 and not line.soldiers[0].visible, "zero health member excluded from play")
    verify(line.soldiers[1].health == 42.0 and line.soldiers[2].health == line.stats.health, "wounded and default health")
    battle.free()

func run() -> void:
    _verify_soldier_state()
    _verify_wounded_roster()
    _verify_arrow_flight()
    _verify_tower_garrison()
    _verify_enemy_tactics()
    _verify_individual_contact()
    _verify_village_rules()
    _verify_east_retreat_route()
    _verify_depleted_ford_contact()
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    current_scene = battle
    battle.set_physics_process(false)
    battle.field.set_process(false)
    verify(battle.soldiers.size() == 72, "72 soldiers")
    verify(battle.regiments.size() == 8, "8 regiments")
    verify(battle.regiments.all(func(regiment: LegionRegiment) -> bool: return regiment.initial_count == 9 and regiment.actual_columns() == 3), "every regiment deploys in three ranks of three")
    for i: int in range(4):
        verify(battle.regiments[i].stats == battle.regiments[i+4].stats, "same faction rules %d" % i)
    var r: LegionRegiment = battle.regiments[0]
    var s: LegionSoldier = r.soldiers[0]
    var before: float = s.health
    var result: LegionSoldier.HitResult = s.receive_hit(20,s.position+r.facing*60.0)
    verify(result.blocked and is_equal_approx(before-s.health,7.0), "front shield blocks")
    before = s.health
    result = s.receive_hit(20,s.position-r.facing*60.0)
    verify(not result.blocked and is_equal_approx(before-s.health,25.0), "rear bypasses shield")
    s.shield = 1
    result = s.receive_hit(20,s.position+r.facing*60.0)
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
    var ford_y: float = battle.field.layout.crossings[battle.field.layout.ford_index].get_center().y
    verify(battle.field.terrain_open(Vector2(0,ford_y+5)), "ford passable")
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
    verify(battle.regiments[3].living_count() < battle.regiments[3].initial_count or battle.regiments[7].living_count() < battle.regiments[7].initial_count, "short-reach formations actually engage across ford")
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
    print("COMBAT: ",JSON.stringify(battle.statistics))
    print("SIMULATION: 120 seconds; mean tick ", accumulated_ms/7200.0," ms; peak ",peak_ms," ms")
    print("RESULT: ",checks-failures.size(),"/",checks," passed; failures=",failures)
    battle.free()
    await process_frame
    quit(0 if failures.is_empty() else 1)
