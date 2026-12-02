extends RefCounted

static func plan(regiments: Array[LegionRegiment],ground: ForestGround3D,elapsed: float) -> Array[Dictionary]:
    var orders: Array[Dictionary] = []
    var blue: Array[LegionRegiment] = []
    for regiment: LegionRegiment in regiments:
        if regiment.team==0 and not regiment.withdrawn and not regiment.routing and regiment.living_count()>0:
            blue.append(regiment)
    if blue.is_empty():
        return orders
    for regiment: LegionRegiment in regiments:
        if regiment.team!=1 or regiment.withdrawn or regiment.routing or regiment.living_count()==0:
            continue
        var enemy: LegionRegiment = _nearest(regiment.center,blue)
        match regiment.stats.role:
            TroopStats.Role.GUARD:
                var bridge_threat: LegionRegiment = _nearest(Vector2(206,96),blue)
                if absf(bridge_threat.center.y-96.0)<165.0:
                    enemy = bridge_threat
                orders.append(_order(regiment,enemy.center,enemy,ForestGround3D.BRIDGE))
            TroopStats.Role.SPEAR:
                var breach: LegionRegiment = _nearest(Vector2(246,-150),blue)
                if breach.center.x > -55.0 or elapsed>=12.0:
                    var lane: int = ground.shortest_lane(regiment.center,breach.center)
                    if regiment.center.x*breach.center.x<0.0 and regiments[4].engaged_count>0:
                        lane = ForestGround3D.FORD
                    orders.append(_order(regiment,breach.center,breach,lane))
                else:
                    orders.append(_order(regiment,Vector2(324,-111),null,-1))
            TroopStats.Role.ARCHER:
                orders.append(_ranged(regiment,blue,ground))
            TroopStats.Role.RAIDER:
                var screen: LegionRegiment = _nearest(Vector2(30,-325),blue)
                if regiment.center.x < -185.0 or screen.center.distance_to(Vector2(20,-325))<168.0 or regiment.center.distance_to(enemy.center)<142.0:
                    var victim: LegionRegiment = enemy if screen.center.distance_to(regiment.center)>235.0 else screen
                    orders.append(_order(regiment,victim.center,victim,ground.shortest_lane(regiment.center,victim.center)))
                else:
                    orders.append(_order(regiment,Vector2(-274,-325),null,ForestGround3D.FORD))
    return orders

static func _nearest(point: Vector2,groups: Array[LegionRegiment]) -> LegionRegiment:
    var best: float = INF
    var chosen: LegionRegiment
    for group: LegionRegiment in groups:
        var distance: float = point.distance_squared_to(group.center)
        if distance<best:
            best = distance
            chosen = group
    return chosen

static func _ranged(regiment: LegionRegiment,blue: Array[LegionRegiment],ground: ForestGround3D) -> Dictionary:
    var current: LegionRegiment = _nearest(regiment.center,blue)
    var distance: float = regiment.center.distance_to(current.center)
    if distance>137.0 and distance<regiment.stats.reach-37.0 and ground.shot_clear(regiment.center,current.center):
        return _order(regiment,regiment.center,null,-1)
    var score: float = INF
    var picked: Vector2 = regiment.destination
    for enemy: LegionRegiment in blue:
        for offset: float in [-115.0,-56.0,0.0,56.0,115.0]:
            var point: Vector2 = ground.nearest_walkable(enemy.center+Vector2(214,offset))
            if point.x<ForestGround3D.BANK+23.0 or not ground.shot_clear(point,enemy.center):
                continue
            var threat: float = point.distance_to(_nearest(point,blue).center)
            if threat<130.0:
                continue
            var grade: float = regiment.center.distance_to(point)-95.0*ground.height_at(point)
            if grade<score:
                score = grade
                picked = point
    if score==INF and distance<137.0:
        picked = ground.nearest_walkable(regiment.center+current.center.direction_to(regiment.center)*153.0)
    return _order(regiment,picked,null,-1)

static func _order(regiment: LegionRegiment,point: Vector2,enemy: LegionRegiment,lane: int) -> Dictionary:
    return {"group":regiment,"point":point,"enemy":enemy,"lane":lane}