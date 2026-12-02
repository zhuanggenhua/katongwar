class_name EnemyTactics2D
extends RefCounted

const FORD_EXIT: Vector2 = Vector2(-272,-336)
const FORD: Vector2 = Vector2(0,-325)
const RETARGET_RATIO: float = 0.76

static func update(regiments: Array[LegionRegiment], allegiance: BattleAllegiances, field: LegionBattlefield) -> void:
    for group: LegionRegiment in regiments:
        if group.controller_id != 1 or group.routing or group.withdrawn or group.living_count() == 0:
            continue
        var enemy: LegionRegiment = _choose_enemy(regiments,allegiance,group)
        if enemy == null:
            continue
        match group.stats.role:
            TroopStats.Role.ARCHER: _archers(field,group,enemy)
            TroopStats.Role.RAIDER:
                if not _keep_flanking(regiments,allegiance,group,enemy):
                    _engage(group,enemy,true)
            _: _engage(group,enemy,false)

static func _choose_enemy(regiments: Array[LegionRegiment], allegiance: BattleAllegiances, group: LegionRegiment) -> LegionRegiment:
    var best: LegionRegiment
    var best_score: float = INF
    for enemy: LegionRegiment in regiments:
        if not _available(allegiance,group,enemy):
            continue
        var score: float = _threat_score(group,enemy)
        if score < best_score:
            best = enemy
            best_score = score
    if best == null:
        return null
    if _available(allegiance,group,group.target) and best_score >= _threat_score(group,group.target)*RETARGET_RATIO:
        return group.target
    return best

static func _available(allegiance: BattleAllegiances, group: LegionRegiment, enemy: LegionRegiment) -> bool:
    return enemy != null and not enemy.routing and not enemy.withdrawn and enemy.living_count() > 0 and allegiance.hostile(group,enemy)

static func _threat_score(group: LegionRegiment, enemy: LegionRegiment) -> float:
    var distance: float = group.center.distance_to(enemy.center)
    # Prioritize an immediate threat before preferring the exposed ranged line.
    if group.stats.role == TroopStats.Role.RAIDER and enemy.stats.role == TroopStats.Role.ARCHER and distance > 230.0:
        return distance*0.77
    return distance

static func _engage(group: LegionRegiment, enemy: LegionRegiment, run: bool) -> void:
    if group.target == enemy:
        return
    if group.target != null:
        # Retarget the existing attack without clearing its corridor state or a strike in progress.
        group.target = enemy
        group.destination = enemy.center
        group.repath_time = 0.0
    else:
        group.submit(LegionCommand.create(enemy.center,group.center.direction_to(enemy.center),maxi(group.columns,4),enemy,run))

static func _keep_flanking(regiments: Array[LegionRegiment], allegiance: BattleAllegiances, group: LegionRegiment, enemy: LegionRegiment) -> bool:
    if group.ai_stage == 2:
        return false
    var ford_contested: bool = false
    for hostile: LegionRegiment in regiments:
        if _available(allegiance,group,hostile) and hostile.center.distance_to(FORD) < 178.0:
            ford_contested = true
            break
    if ford_contested or group.center.distance_to(enemy.center) < 145.0 or group.center.x < -205.0:
        group.ai_stage = 2
        return false
    if group.ai_stage == 0:
        group.ai_stage = 1
        # One exit objective lets the corridor controller own the approaches and column changes.
        group.submit(LegionCommand.create(FORD_EXIT,Vector2.LEFT,4,null,true))
    return true

static func _archers(field: LegionBattlefield, group: LegionRegiment, enemy: LegionRegiment) -> void:
    var distance: float = group.center.distance_to(enemy.center)
    if distance >= 134.0 and distance <= group.stats.reach-32.0 and field.clear_shot(group.center,enemy.center):
        if group.target != null or group.center.distance_to(group.destination)>18.0:
            group.stop()
        return
    var away: Vector2 = enemy.center.direction_to(group.center)
    if away.is_zero_approx():
        away = Vector2.RIGHT
    var radius: float = minf(group.stats.reach-40.0,235.0)
    var candidates: Array[Vector2] = []
    var opposite_bank: bool = absf(group.center.x)>153.0 and enemy.center.x*group.center.x<0.0
    if opposite_bank:
        var bank_side: float = signf(group.center.x)
        for x: float in [166.0,208.0,255.0]:
            for shift: float in [0.0,-65.0,65.0,-112.0,112.0]:
                candidates.append(Vector2(x*bank_side,enemy.center.y+shift))
    else:
        for angle: float in [0.0,-0.52,0.52,-0.92,0.92]:
            candidates.append(enemy.center+away.rotated(angle)*radius)
    var destination: Vector2 = group.center
    var best: float = INF
    for point: Vector2 in candidates:
        var candidate: Vector2 = field.closest_formation_slot(point)
        var range_to_enemy: float = candidate.distance_to(enemy.center)
        if range_to_enemy<=134.0 or not field.clear_shot(candidate,enemy.center):
            continue
        if opposite_bank and candidate.x*signf(group.center.x)<158.0:
            continue
        var travel: float = candidate.distance_to(group.center)
        var out_of_range: float = maxf(0.0,range_to_enemy-(group.stats.reach-22.0))
        var score: float = travel+out_of_range*4.2
        if score < best:
            destination = candidate
            best = score
    if best == INF and distance < 134.0:
        destination = field.closest_open(group.center+away*145.0)
    if destination.distance_to(group.destination)>43.0:
        group.submit(LegionCommand.create(destination,destination.direction_to(enemy.center),group.columns,null,distance<134.0))
