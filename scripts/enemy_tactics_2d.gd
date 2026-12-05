class_name EnemyTactics2D
extends RefCounted

const RETARGET_RATIO: float = 0.76

static func update(regiments: Array[LegionRegiment], allegiance: BattleAllegiances, field: LegionBattlefield) -> void:
    for group: LegionRegiment in regiments:
        if group.controller_id != 1 or group.routing or group.withdrawn or group.living_count() == 0:
            continue
        var enemy: LegionRegiment = _choose_enemy(regiments,allegiance,group)
        if enemy == null:
            continue
        if group.stats.role == TroopStats.Role.ARCHER:
            _archers(field,group,enemy,regiments)
            continue
        var raider: bool = group.stats.role == TroopStats.Role.RAIDER
        if raider and _keep_flanking(regiments,allegiance,field.layout,group,enemy):
            continue
        var square: Vector2 = field.layout.village_square.get_center()
        if _has_river_crossings(field.layout) and field.layout.river_offset(group.center) * signf(field.layout.river_offset(square)) > field.layout.crossing_margin() and group.center.distance_to(enemy.center) > 235.0:
            if group.target != null or not group.destination.is_equal_approx(square):
                group.submit(LegionCommand.create(square,group.center.direction_to(square),group.columns))
            continue
        _engage(group,enemy,raider)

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

static func _keep_flanking(regiments: Array[LegionRegiment], allegiance: BattleAllegiances, layout: BattlefieldLayout, group: LegionRegiment, enemy: LegionRegiment) -> bool:
    if group.ai_stage == 2:
        return false
    if not layout.flank_entry.is_finite() and (layout.ford_index < 0 or layout.ford_index >= layout.crossings.size()):
        return false
    var ford: Vector2 = layout.flank_entry if layout.flank_entry.is_finite() else layout.crossings[layout.ford_index].get_center()
    var flank_exit: Vector2 = layout.flank_exit if layout.flank_exit.is_finite() else layout.ford_approach
    var ford_contested: bool = false
    for hostile: LegionRegiment in regiments:
        if _available(allegiance,group,hostile) and hostile.center.distance_to(ford) < 178.0:
            ford_contested = true
            break
    if ford_contested or group.center.distance_to(enemy.center) < 145.0 or group.center.distance_to(flank_exit) < 20.0:
        group.ai_stage = 2
        return false
    if group.ai_stage == 0:
        group.ai_stage = 1
        # One exit objective lets the corridor controller own the approaches and column changes.
        group.submit(LegionCommand.create(flank_exit,group.center.direction_to(flank_exit),group.columns,null,true))
    return true

static func _archers(field: LegionBattlefield, group: LegionRegiment, enemy: LegionRegiment, regiments: Array[LegionRegiment]) -> void:
    # Once committed, clear the corridor before looking for a firing position.
    if group.crossing_phase == 2:
        return
    var bank_edge: float = field.layout.crossing_margin()
    var bank_side: float = signf(field.layout.river_offset(group.center))
    var opposite_bank: bool = _has_river_crossings(field.layout) and absf(field.layout.river_offset(group.center))>bank_edge and field.layout.river_offset(enemy.center)*bank_side<0.0
    var bridge: Rect2 = field.layout.crossings[0] if not field.layout.crossings.is_empty() else Rect2()
    var bridge_y: float = bridge.get_center().y
    var clear_lane: float = bridge.size.y * 0.5 + 28.0
    var reserve_bridge: bool = opposite_bank and _melee_approaching_bridge(group,regiments,bank_side)
    var distance: float = group.center.distance_to(enemy.center)
    var clear_of_bridge: bool = not reserve_bridge or absf(group.center.y-bridge_y) >= clear_lane
    if clear_of_bridge and distance >= 134.0 and distance <= group.stats.reach-32.0 and field.clear_shot(group.center,enemy.center):
        if group.target != null or group.center.distance_to(group.destination)>18.0:
            group.stop()
        return
    var away: Vector2 = enemy.center.direction_to(group.center)
    if away.is_zero_approx():
        away = Vector2.RIGHT
    var radius: float = minf(group.stats.reach-40.0,235.0)
    var candidates: Array[Vector2] = []
    if opposite_bank:
        for x: float in [bank_edge+14.0,bank_edge+56.0,bank_edge+103.0]:
            for shift: float in [0.0,-65.0,65.0,-136.0,136.0]:
                var y: float = enemy.center.y+shift
                candidates.append(Vector2(field.layout.river_center(y)+x*bank_side,y))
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
        if opposite_bank and field.layout.river_offset(candidate)*bank_side<bank_edge+6.0:
            continue
        if reserve_bridge and absf(candidate.y-bridge_y) < clear_lane:
            continue
        var travel: float = candidate.distance_to(group.center)
        var out_of_range: float = maxf(0.0,range_to_enemy-(group.stats.reach-22.0))
        var score: float = travel+out_of_range*4.2
        if score < best:
            destination = candidate
            best = score
    if best == INF and not clear_of_bridge:
        var preferred_side: float = -1.0 if group.center.y <= bridge_y else 1.0
        var clear_y: float = bridge_y+preferred_side*(clear_lane+20.0)
        destination = field.closest_formation_slot(Vector2(field.layout.river_center(clear_y)+(bank_edge+56.0)*bank_side,clear_y))
    elif best == INF and distance < 134.0:
        destination = field.closest_open(group.center+away*145.0)
    elif opposite_bank and not reserve_bridge and distance > group.stats.reach and (best == INF or (group.center.distance_to(destination) < 40.0 and destination.distance_to(enemy.center) > group.stats.reach)):
        destination = bridge.get_center() + Vector2(-bank_side * (bank_edge + 102.0),0.0)
    if destination.distance_to(group.destination)>43.0:
        group.submit(LegionCommand.create(destination,destination.direction_to(enemy.center),group.columns,null,distance<134.0))

static func _melee_approaching_bridge(group: LegionRegiment, regiments: Array[LegionRegiment], bank_side: float) -> bool:
    for ally: LegionRegiment in regiments:
        if ally.team != group.team or ally.stats.role == TroopStats.Role.ARCHER or ally.routing or ally.withdrawn or ally.living_count() == 0:
            continue
        if ally.crossing_phase > 0 and ally.crossing_id == 0 and ally.crossing_direction * bank_side < 0.0:
            return true
    return false

static func _has_river_crossings(layout: BattlefieldLayout) -> bool:
    return not layout.crossings.is_empty() and layout.river_half_width > 0.0 and (not layout.river_spine.is_empty() or not layout.river_banks.is_empty())
