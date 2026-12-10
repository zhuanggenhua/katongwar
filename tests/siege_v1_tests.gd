extends SceneTree

const TowerScript = preload("res://scripts/arrow_tower.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
    call_deferred(&"run")

func verify(condition: bool, description: String) -> void:
    checks += 1
    if not condition:
        failures += 1
        printerr("FAIL: ", description)

func run() -> void:
    var layout: BattlefieldLayout = BattlefieldLayout.new()
    layout.bounds = Rect2(-1000, -1000, 2000, 2000)
    var field: LegionBattlefield = LegionBattlefield.new()
    field.layout = layout
    field.draw_river_ripples = false
    root.add_child(field)
    var overlap: Array[Vector2i] = [Vector2i(1, 1)]
    field.register_dynamic_obstacle(&"a", overlap, true, true)
    field.register_dynamic_obstacle(&"b", overlap, true, true)
    var rev: int = field.obstruction_revision
    field.unregister_dynamic_obstacle(&"a")
    verify(not field.terrain_open(Vector2(48, 48)) and not field.clear_shot(Vector2(0, 48), Vector2(96, 48)), "重叠障碍删除一者后仍阻挡移动和射界")
    verify(field.obstruction_revision > rev, "动态障碍变动递增修订号")
    field.unregister_dynamic_obstacle(&"b")
    verify(field.terrain_open(Vector2(48, 48)) and field.clear_shot(Vector2(0, 48), Vector2(96, 48)), "所有障碍撤销后释放移动和射界")

    var gate: SiegeGate = SiegeGate.new()
    gate.id = &"test_gate"
    gate.position = Vector2(0, 0)
    gate.passage_direction = Vector2.RIGHT
    gate.passable_size = Vector2(64, 128)
    gate.start_closed = true
    gate.appearance = Sprite2D.new()
    gate.add_child(gate.appearance)
    gate.open_texture = preload("res://assets/fortifications/east_gate_barrier.png")
    gate.closed_texture = gate.open_texture
    gate.broken_texture = preload("res://assets/fortifications/east_gate_broken.png")
    field.add_child(gate)
    gate.bind_field(field)
    verify(not field.walk_segment(Vector2(-100, 0), Vector2(100, 0)) and not field.clear_shot(Vector2(-100, 0), Vector2(100, 0)), "关闭城门同时阻挡移动和射界")
    var combat: BattleCombat = BattleCombat.new(field)
    verify(combat.damage_structure(gate, 900.0, 0) == 0.0, "禁止友军伤害己方建筑")
    combat.damage_structure(gate, 900.0, 1)
    var no_units: Array[LegionSoldier] = []
    verify(gate.destroyed and gate.is_open and not gate.toggle(field, no_units), "城门破坏后不可逆开启")
    verify(field.walk_segment(Vector2(-100, 0), Vector2(100, 0)) and field.clear_shot(Vector2(-100, 0), Vector2(100, 0)), "城门破坏释放移动和射界")
    gate.queue_free()

    var wall: SiegeStructure = make_structure(field, &"wall", SiegeStructure.Kind.WEAK_WALL, Vector2(0, 400), Vector2(64, 128))
    var deck: Sprite2D = TowerScript.new()
    field.add_child(deck)
    deck.position = wall.position
    wall.deck_node = deck
    var stats: TroopStats = load("res://data/raiders.tres")
    var regiment: LegionRegiment = LegionRegiment.new()
    regiment.stats = stats
    regiment.initial_count = 1
    regiment.facing = Vector2.RIGHT
    var soldier: LegionSoldier = stats.visual_scene.instantiate()
    field.add_child(soldier)
    soldier.initialize(regiment, wall.position, 0)
    regiment.soldiers.append(soldier)
    soldier.set_tower_height(110.0)
    deck.set("_crew", [soldier] as Array[LegionSoldier])
    deck.set("_seated", [soldier] as Array[LegionSoldier])
    var initial_health: float = soldier.health
    combat.damage_structure(wall, 650.0, 1)
    verify(wall.destroyed and deck.get("destroyed"), "弱墙毁坏即强制撤驻并封闭墙段")
    verify(is_equal_approx(soldier.health, initial_health - 25.0), "墙顶士兵受到25点跌落伤")
    verify(soldier.tower_height == 0.0 and soldier.visible and field.terrain_open(soldier.position) and soldier.position.x < wall.position.x, "撤离士兵落在城内侧可通行地面")
    verify(deck.get("_crew").is_empty() and deck.get("_seated").is_empty(), "撤离后驻位已清空")
    verify(field.walk_segment(Vector2(-100, 400), Vector2(100, 400)) and field.clear_shot(Vector2(-100, 400), Vector2(100, 400)), "弱墙坍塌后释放通路与射界")
    soldier.queue_free()
    wall.queue_free()
    deck.queue_free()

    var barricade: SiegeStructure = make_structure(field, &"barricade", SiegeStructure.Kind.BARRICADE, Vector2(200, -400), Vector2(32, 96))
    verify(not field.walk_segment(Vector2(120, -400), Vector2(280, -400)) and field.clear_shot(Vector2(120, -400), Vector2(280, -400)), "木拒马阻路但不挡箭")
    var second_gate: SiegeStructure = make_structure(field, &"ram_gate", SiegeStructure.Kind.GATE, Vector2(-100, -400), Vector2(64, 128))
    second_gate.hp = 900.0
    var targets: Array[SiegeStructure] = [barricade, second_gate]
    var ram: SiegeRam = SiegeRam.new()
    ram.position = Vector2(500, -400)
    field.add_child(ram)
    ram.configure(field, combat, targets)
    verify(combat.damage_ram(ram, 100.0, 1, true) == 0.0, "友军不能损伤攻城锤")
    verify(is_equal_approx(combat.damage_ram(ram, 100.0, 0, true), 50.0) and is_equal_approx(ram.hp, 650.0), "通过战斗结算的攻城锤箭伤减免50%")
    verify(is_equal_approx(combat.damage_ram(ram, 20.0, 0, false), 20.0), "攻城锤受到正常近战伤害")
    var archer_stats: TroopStats = load("res://data/archers.tres")
    var archer_regiment: LegionRegiment = LegionRegiment.new()
    archer_regiment.team = 0
    archer_regiment.stats = archer_stats
    archer_regiment.initial_count = 1
    var archer: LegionSoldier = archer_stats.visual_scene.instantiate()
    field.add_child(archer)
    archer.initialize(archer_regiment, Vector2(500, -240), 0)
    archer_regiment.soldiers.append(archer)
    archer.cooldown = 0.0
    var before_arrow: float = ram.hp
    verify(combat.attack_ram(archer, ram, true), "敌方弓手可以瞄准并射击攻城锤")
    combat.advance_projectiles(0.29)
    verify(is_equal_approx(ram.hp, before_arrow), "飞行中的箭尚未造成伤害")
    combat.advance_projectiles(0.02)
    verify(is_equal_approx(ram.hp, before_arrow - archer_stats.damage * 0.5), "箭抵达后结算半额伤害")
    archer.cooldown = 0.0
    archer.attack_time = 0.0
    var shot_block: Array[Vector2i] = [field.cell_at(Vector2(500, -320))]
    field.register_dynamic_obstacle(&"shot_block", shot_block, false, true)
    verify(not combat.attack_ram(archer, ram, true), "墙体阻挡射界时无法射击攻城锤")
    field.unregister_dynamic_obstacle(&"shot_block")
    archer.set_tower_height(110.0)
    before_arrow = ram.hp
    verify(combat.attack_ram(archer, ram, true), "墙顶弓手可以射击攻城锤")
    combat.advance_projectiles(0.31)
    verify(is_equal_approx(ram.hp, before_arrow), "墙顶箭飞行0.31秒时尚未命中")
    combat.advance_projectiles(0.18)
    verify(is_equal_approx(ram.hp, before_arrow - archer_stats.damage * 0.5), "墙顶箭在0.48秒后结算")
    archer.set_tower_height(0.0)
    archer.cooldown = 0.0
    archer.attack_time = 0.0
    archer.position = Vector2(500, -350)
    var before_melee: float = ram.hp
    verify(combat.attack_ram(archer, ram, false) and is_equal_approx(ram.hp, before_melee - archer_stats.damage), "近距离攻击按原额结算")
    archer.queue_free()
    for i: int in 1800:
        ram.step(0.1)
        if second_gate.destroyed:
            break
    verify(ram.position.x < 500.0, "攻城锤向城门推进")
    verify(barricade.destroyed and field.walk_segment(Vector2(120, -400), Vector2(280, -400)), "攻城锤先破坏路线上的拒马并放行")
    verify(second_gate.destroyed, "攻城锤持续撞击摧毁城门")
    var wall_target: SiegeStructure = make_structure(field, &"ram_wall", SiegeStructure.Kind.WEAK_WALL, Vector2(-350, -400), Vector2(64, 128))
    targets.append(wall_target)
    verify(ram.order_attack(wall_target), "攻城锤可接收指定敌方弱墙指令")
    for i: int in 1200:
        ram.step(0.1)
        if wall_target.destroyed:
            break
    verify(wall_target.destroyed, "攻城锤依指定指令摧毁弱墙")
    field.queue_free()
    await process_frame
    await verify_encounter()
    await verify_narrow_lane_queue()
    print("siege_v1: %d passed, %d failed" % [checks - failures, failures])
    quit(1 if failures else 0)

func verify_narrow_lane_queue() -> void:
    var battle: LegionBattle = (load("res://scenes/siege_battle.tscn") as PackedScene).instantiate()
    root.add_child(battle)
    await process_frame
    var first: LegionRegiment = battle.regiments[0]
    var second: LegionRegiment = battle.regiments[1]
    first.submit(LegionCommand.create(Vector2(-1208, -65), Vector2.UP, 3))
    second.submit(LegionCommand.create(Vector2(-1132, -65), Vector2.UP, 3))
    Engine.time_scale = 4.0
    await create_timer(45.0).timeout
    first.submit(LegionCommand.create(Vector2(-1208, -420), Vector2.UP, 3))
    second.submit(LegionCommand.create(Vector2(-1132, -420), Vector2.UP, 3))
    var concurrent: bool = false
    for frame: int in 900:
        await physics_frame
        if first.center.y < -150.0 and first.center.y > -260.0 and second.center.y < -150.0 and second.center.y > -260.0:
            concurrent = true
    verify(not concurrent, "两支友军不会同时并排进入窄巷")
    verify(first.center.y < -280.0 and second.center.y < -280.0 and first.living_count() == 9 and second.living_count() == 9, "两支九人队依次通过窄巷")
    Engine.time_scale = 1.0
    battle.queue_free()
    await process_frame

func verify_encounter() -> void:
    var scene: PackedScene = load("res://scenes/siege_battle.tscn")
    if scene == null:
        verify(false, "攻城正式场景可加载")
        return
    for side: int in [0, 1]:
        var battle: LegionBattle = scene.instantiate()
        var config: BattleEncounterConfig = BattleEncounterConfig.new()
        config.battlefield_scene = load("res://scenes/siege_battlefield.tscn")
        config.player_team = side
        config.attacker_roster = [{"stats": load("res://data/raiders.tres"), "count": 2, "health": [42.0, 68.0]}]
        config.defender_roster = [{"stats": load("res://data/archers.tres"), "count": 1, "health": [40.0]}]
        config.has_siege_ram = true
        battle.encounter_config = config
        root.add_child(battle)
        battle.set_physics_process(false)
        await process_frame
        verify(battle.player_team == side and battle.regiments.size() == 2 and battle.regiments.all(func(r: LegionRegiment) -> bool: return r.controller_id == (0 if r.team == side else 1)), "配置控制方 %d 被正式场景采用" % side)
        verify(battle.regiments[0].soldiers.size() == 1 and battle.regiments[1].soldiers.size() == 2 and is_equal_approx(battle.regiments[1].soldiers[0].health, 42.0), "攻守清单人数及当前生命传入")
        verify(is_instance_valid(battle.siege_ram), "攻城锤配置生效")
        var map_gate: SiegeGate = battle.field.find_child("MainGate", true, false) as SiegeGate
        verify(is_instance_valid(map_gate), "正式地图存在单一主城门")
        if is_instance_valid(map_gate):
            var west: Vector2 = map_gate.position + Vector2(-150,0)
            var east: Vector2 = map_gate.position + Vector2(150,0)
            var empty_units: Array[LegionSoldier] = []
            verify(not battle.field.walk_segment(west,east), "正式主门关闭阻断通行")
            verify(map_gate.toggle(battle.field, empty_units) and battle.field.walk_segment(west,east), "正式主门开启后左右贯通")
            verify(map_gate.toggle(battle.field, empty_units) and not battle.field.walk_segment(west,east), "正式主门关闭后恢复阻挡")
        for wall_name: String in ["NorthWall", "SouthWall"]:
            var wall: Sprite2D = battle.field.find_child(wall_name, true, false) as Sprite2D
            var slots: PackedVector2Array = wall.get("deck_slots")
            var height: float = wall.get("deck_height")
            var inside: bool = slots.size() >= 9
            for slot: Vector2 in slots:
                var visual: Vector2 = slot - Vector2(0, height)
                inside = inside and visual.x >= -64.0 and visual.x <= 34.0 and absf(visual.y) < 250.0
            verify(inside and slots[0].x != slots[1].x, "墙顶十个驻位分两列且位于走道")
        var gap_edges: Array[Rect2] = []
        for node: Node in battle.field.get_tree().get_nodes_in_group(&"map_obstacle"):
            if node is Sprite2D and battle.field.is_ancestor_of(node):
                var rect: Rect2 = battle.field.obstacle_footprint(node)
                if absf(rect.get_center().y + 206.0) < 0.1 and (absf(rect.get_center().x + 1325.0) < 0.1 or absf(rect.get_center().x + 1015.0) < 0.1):
                    gap_edges.append(rect)
        gap_edges.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
        var gap: float = gap_edges[1].position.x - gap_edges[0].end.x if gap_edges.size() == 2 else 0.0
        verify(gap >= 150.0 and gap <= 175.0, "窄巷真实建筑障碍净距为 150 至 175")
        var path_clear: bool = true
        for x: int in [-1208, -1170, -1132]:
            for y: int in range(-250, -160, 16):
                path_clear = path_clear and battle.field.terrain_open(Vector2(x,y))
        verify(path_clear, "窄巷三列九人队横截面可通行")
        var defender: LegionSoldier = battle.regiments[0].soldiers[0]
        defender.position = Vector2(2200, 400)
        defender.regiment.center = defender.position
        defender.regiment.destination = defender.position
        defender.cooldown = 0.0
        battle.siege_ram.position = Vector2(2400, 400)
        var health_before: float = battle.siege_ram.hp
        battle._resolve_combat()
        battle.combat.advance_projectiles(0.31)
        verify(battle.siege_ram.hp < health_before, "正式会战敌方弓手选中攻城锤并在箭飞达后造成伤害")
        var barricade: SiegeStructure = make_structure(battle.field, &"encounter_barricade", SiegeStructure.Kind.BARRICADE, Vector2(2100, 800), Vector2(32, 96))
        battle.siege_structures.append(barricade)
        verify(is_instance_valid(barricade), "正式会战绑定临时拒马夹具")
        if is_instance_valid(barricade):
            var attackers: LegionRegiment = battle.regiments[1]
            var near_soldier: LegionSoldier = attackers.soldiers[0]
            var far_soldier: LegionSoldier = attackers.soldiers[1]
            var close_point: Vector2 = battle.field.to_local(barricade.global_position) + Vector2(barricade.obstacle_size.x * 0.5 + 5.0, 0.0)
            near_soldier.position = close_point
            far_soldier.position = close_point + Vector2(500.0, 0.0)
            near_soldier.cooldown = 0.0
            near_soldier.attack_time = 0.0
            far_soldier.cooldown = 0.0
            far_soldier.attack_time = 0.0
            battle.structure_orders[attackers] = barricade
            var initial_hp: float = barricade.hp
            battle._advance_structure_attacks(0.1)
            verify(is_equal_approx(barricade.hp, initial_hp - attackers.stats.damage), "仅接触拒马的一名士兵造成一次伤害，远处士兵不计入")
            battle._advance_structure_attacks(0.1)
            verify(is_equal_approx(barricade.hp, initial_hp - attackers.stats.damage), "攻击动作与冷却期间不重复结算")
            far_soldier.position = close_point
            battle._advance_structure_attacks(0.1)
            verify(is_equal_approx(barricade.hp, initial_hp - attackers.stats.damage * 2.0), "第二名士兵到达后单独造成一次伤害")
        var received: Array[Dictionary] = []
        battle.battle_finished.connect(func(result: Dictionary) -> void: received.append(result))
        if not battle.siege_structures.is_empty():
            battle.combat.damage_structure(battle.siege_structures[0], 10000.0, 1)
        battle._finish_battle(1, "测试结算")
        verify(received.size() == 1 and received[0].get("winner_team") == 1 and received[0].has_all(["reason", "survivors", "breached_structures"]), "会战结束信号输出胜方和完整战果字段")
        if not received.is_empty():
            verify(received[0].survivors.size() == 2 and received[0].breached_structures.size() > 0, "战果保留各编队和破坏结构记录")
        battle.queue_free()
        await process_frame

func make_structure(field: LegionBattlefield, id: StringName, kind: SiegeStructure.Kind, point: Vector2, size: Vector2) -> SiegeStructure:
    var structure: SiegeStructure = SiegeStructure.new()
    structure.id = id
    structure.kind = kind
    structure.position = point
    structure.obstacle_size = size
    structure.blocks_shots = kind != SiegeStructure.Kind.BARRICADE
    structure.max_hp = 260.0 if kind == SiegeStructure.Kind.BARRICADE else (900.0 if kind == SiegeStructure.Kind.GATE else 650.0)
    field.add_child(structure)
    structure.bind_field(field)
    return structure
