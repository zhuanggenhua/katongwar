class_name SiegeAI
extends RefCounted
## 两秒调用一次，只给 AI 控制的攻守编队下令。

static func update(battle: LegionBattle) -> void:
    if battle.siege_structures.is_empty():
        return
    var attacker_index: int = 0
    var defender_index: int = 0
    var breach: SiegeStructure = null
    for structure: SiegeStructure in battle.siege_structures:
        if structure.destroyed and structure.kind != SiegeStructure.Kind.BARRICADE:
            breach = structure
            break
    for regiment: LegionRegiment in battle.regiments:
        if regiment.team == battle.player_team or regiment.withdrawn or regiment.routing or regiment.living_count() == 0:
            continue
        if regiment.team == 0:
            _defend(battle, regiment, defender_index, breach)
            defender_index += 1
        else:
            _attack(battle, regiment, attacker_index, breach)
            if regiment.stats.role != TroopStats.Role.ARCHER:
                attacker_index += 1

static func _defend(battle: LegionBattle, regiment: LegionRegiment, index: int, breach: SiegeStructure) -> void:
    if regiment.stats.role == TroopStats.Role.ARCHER:
        if battle._tower_for(regiment) != null:
            return
        var nearest: Sprite2D = null
        var distance: float = INF
        for tower: Sprite2D in battle.arrow_towers:
            if tower.destroyed or tower.group != null:
                continue
            var score: float = regiment.center.distance_squared_to(tower.staging_point())
            if score < distance:
                nearest = tower
                distance = score
        if nearest != null:
            var point: Vector2 = battle.field.closest_open(nearest.staging_point())
            regiment.submit(LegionCommand.create(point, point.direction_to(nearest.entrance_point()), regiment.columns))
            nearest.begin_occupation(regiment)
        return
    var center: Vector2 = Vector2(-620.0, float(index - 1) * 230.0)
    if breach != null:
        center = battle.field.to_local(breach.global_position) + Vector2(-200.0, float(index - 1) * 70.0)
    _move(battle, regiment, center, Vector2.RIGHT)

static func _attack(battle: LegionBattle, regiment: LegionRegiment, index: int, breach: SiegeStructure) -> void:
    if breach != null:
        battle.structure_orders.erase(regiment)
        var goal: Vector2 = battle.field.layout.village_square.get_center() + Vector2(0.0, float(index - 1) * 70.0)
        _move(battle, regiment, goal, Vector2.LEFT)
        return
    if regiment.stats.role == TroopStats.Role.ARCHER:
        var escort: Vector2 = battle.siege_ram.position + Vector2(150.0, 130.0) if is_instance_valid(battle.siege_ram) else Vector2(400.0, 0.0)
        _move(battle, regiment, escort, Vector2.LEFT)
        return
    var lane: float = [0.0, -760.0, 760.0][index % 3]
    var barricade: SiegeStructure = _nearest_lane(battle, SiegeStructure.Kind.BARRICADE, lane)
    var wall: SiegeStructure = _nearest_lane(battle, SiegeStructure.Kind.GATE if lane == 0.0 else SiegeStructure.Kind.WEAK_WALL, lane)
    var target: SiegeStructure = barricade if barricade != null else wall
    if target == null:
        return
    if battle.structure_orders.get(regiment) == target:
        return
    battle.structure_orders[regiment] = target
    var center: Vector2 = battle.field.to_local(target.global_position)
    var approach: Vector2 = center + Vector2(target.obstacle_size.x * 0.5 + 55.0, 0.0)
    var point: Vector2 = battle.field.closest_open(approach)
    regiment.submit(LegionCommand.create(point, Vector2.LEFT, regiment.columns))

static func _nearest_lane(battle: LegionBattle, kind: int, lane: float) -> SiegeStructure:
    var best: SiegeStructure = null
    var distance: float = INF
    for structure: SiegeStructure in battle.siege_structures:
        if structure.destroyed or structure.team != 0 or structure.kind != kind:
            continue
        var score: float = absf(battle.field.to_local(structure.global_position).y - lane)
        if score < distance:
            distance = score
            best = structure
    return best if distance < 300.0 else null

static func _move(battle: LegionBattle, regiment: LegionRegiment, point: Vector2, facing: Vector2) -> void:
    var goal: Vector2 = battle.field.closest_open(point)
    if regiment.destination.distance_to(goal) > 48.0:
        regiment.submit(LegionCommand.create(goal, facing, regiment.columns))
