class_name ForestGround3D
extends RefCounted

const UNIT: float = 0.01
const BANK: float = 138.0
const BRIDGE: int = 0
const FORD: int = 1
const LANES: Array[float] = [96.0,-325.0]
const LANE_WIDTHS: Array[float] = [80.0,39.0]
const HOUSES: Array[Vector2] = [Vector2(-765,-420),Vector2(790,-215),Vector2(665,-405)]
const GROVES: Array[Vector2] = [Vector2(-690,-142),Vector2(673,361),Vector2(-908,337),Vector2(865,-420)]
const TREES: Array[Vector2] = [
    Vector2(-758,-164),Vector2(-674,-131),Vector2(-612,-186),Vector2(-705,-110),Vector2(-643,-104),
    Vector2(608,316),Vector2(678,381),Vector2(757,351),Vector2(733,424),Vector2(832,389),
    Vector2(-927,266),Vector2(-900,382),Vector2(-856,443),Vector2(-987,337),
    Vector2(854,-470),Vector2(930,-449),Vector2(963,-399),Vector2(895,-381),
    Vector2(-949,-449),Vector2(-870,-466),Vector2(956,170),Vector2(985,219)
]
const ROCKS: Array[Vector2] = [Vector2(-264,-126),Vector2(267,-166),Vector2(-202,337),Vector2(202,342)]
var blockers: Array[Rect2] = []
var roof_heights: Array[float] = []
var trail: AStar3D = AStar3D.new()

func _init() -> void:
    for point: Vector2 in HOUSES: _add_cover(point,Vector2(145,83),1.20)
    for point: Vector2 in TREES: _add_cover(point,Vector2(30,27),1.23)
    for point: Vector2 in ROCKS: _add_cover(point,Vector2(46,38),0.31)
    _add_cover(Vector2(544,-480),Vector2(320,18),0.53)
    _add_cover(Vector2(-700,350),Vector2(107,72),0.68)
    _add_cover(Vector2(730,340),Vector2(62,48),1.36)
    _add_cover(Vector2(511,-410),Vector2(60,36),0.61)
    for point: Vector2 in [Vector2(-649,-416),Vector2(-592,369),Vector2(755,-365),Vector2(620,-310),Vector2(-720,-310)]:
        _add_cover(point,Vector2(31,24),0.24)
    for col: int in range(-16,17):
        for row: int in range(-10,11):
            var point: Vector2 = Vector2(col*60,row*60+16)
            if walkable(point,11.0):
                trail.add_point(_id(col,row),world_point(point))
    for col: int in range(-16,17):
        for row: int in range(-10,11):
            var id: int = _id(col,row)
            if not trail.has_point(id):
                continue
            for step: Vector2i in [Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(1,-1)]:
                var next: int = _id(col+step.x,row+step.y)
                if col+step.x > 16 or absi(row+step.y) > 10 or not trail.has_point(next):
                    continue
                if walk_line(flat(trail.get_point_position(id)),flat(trail.get_point_position(next)),10.0):
                    trail.connect_points(id,next)

func _id(col: int,row: int) -> int:
    return (col+16)*21+row+10

func _add_cover(center: Vector2,size: Vector2,height: float) -> void:
    blockers.append(Rect2(center-size*0.5,size))
    roof_heights.append(height)

func height_at(point: Vector2) -> float:
    if absf(point.y-LANES[BRIDGE]) > 96.0:
        return 0.0
    var edge: float = 1.0-smoothstep(78.0,96.0,absf(point.y-LANES[BRIDGE]))
    return 0.56*clampf((234.0-absf(point.x))/105.0,0.0,1.0)*edge

func world_point(point: Vector2, lift: float = 0.0) -> Vector3:
    return Vector3(point.x*UNIT,height_at(point)+lift,point.y*UNIT)

func flat(point: Vector3) -> Vector2:
    return Vector2(point.x,point.z)/UNIT

func walkable(point: Vector2, margin: float = 0.0) -> bool:
    if absf(point.x) > 980.0-margin or absf(point.y) > 601.0-margin:
        return false
    if absf(point.x) < BANK+margin and absf(point.y-LANES[BRIDGE]) > LANE_WIDTHS[BRIDGE]-margin and absf(point.y-LANES[FORD]) > LANE_WIDTHS[FORD]-margin:
        return false
    for box: Rect2 in blockers:
        if box.grow(8.0+margin).has_point(point):
            return false
    return true

func walk_line(a: Vector2,b: Vector2,margin: float = 0.0) -> bool:
    var steps: int = maxi(1,ceili(a.distance_to(b)/34.0))
    for index: int in range(steps+1):
        if not walkable(a.lerp(b,float(index)/float(steps)),margin):
            return false
    return true

func nearest_walkable(point: Vector2) -> Vector2:
    if walkable(point):
        return point
    return flat(trail.get_point_position(trail.get_closest_point(world_point(point))))

func lane_here(point: Vector2) -> int:
    return BRIDGE if absf(point.y-LANES[BRIDGE]) < absf(point.y-LANES[FORD]) else FORD

func shortest_lane(a: Vector2,b: Vector2) -> int:
    var bridge: float = absf(a.y-LANES[BRIDGE])+absf(b.y-LANES[BRIDGE])
    var ford: float = absf(a.y-LANES[FORD])+absf(b.y-LANES[FORD])+84.0
    return BRIDGE if bridge < ford else FORD

func route(a: Vector2,b: Vector2,lane: int) -> PackedVector2Array:
    if lane < 0:
        return _land_route(a,b)
    var y: float = LANES[lane]
    if absf(b.x)<=149.0 and lane_here(b)==lane:
        if absf(a.x)<=149.0:
            return _land_route(a,b)
        var entry: Vector2 = Vector2(signf(a.x)*244.0,y)
        var partial: PackedVector2Array = _land_route(a,entry)
        partial.append(Vector2(signf(a.x)*141.0,y))
        partial.append(b)
        return partial
    var side: float = -1.0 if b.x < 0.0 else 1.0
    var exit: Vector2 = Vector2(side*244.0,y)
    var path: PackedVector2Array
    if absf(a.x) > 149.0 and a.x*side < 0.0:
        var entry: Vector2 = Vector2(-side*244.0,y)
        if a.distance_to(entry)>10.0:
            path.append_array(_land_route(a,entry))
        path.append(Vector2(-side*141.0,y))
    if absf(a.x) < 149.0 or a.x*side < 0.0:
        path.append(Vector2(side*141.0,y))
        path.append(exit)
    path.append_array(_land_route(exit if not path.is_empty() else a,b))
    return path

func _land_route(a: Vector2,b: Vector2) -> PackedVector2Array:
    if walk_line(a,b,4.0):
        return PackedVector2Array([b])
    var points: PackedVector3Array = trail.get_point_path(trail.get_closest_point(world_point(a)),trail.get_closest_point(world_point(b)))
    var result: PackedVector2Array
    for point: Vector3 in points:
        if not result.is_empty() or a.distance_to(flat(point))>10.0:
            result.append(flat(point))
    if result.is_empty() or walk_line(result[-1],b,2.0):
        result.append(b)
    return result

func pace_at(point: Vector2) -> float:
    if absf(point.x) < BANK and lane_here(point) == FORD:
        return 0.67
    for center: Vector2 in GROVES:
        if center.distance_squared_to(point) < 85.0*85.0:
            return 0.83
    return 1.0

func shot_clear(a: Vector2,b: Vector2) -> bool:
    var start_y: float = height_at(a)+0.45
    var end_y: float = height_at(b)+0.37
    var sweep: Rect2 = Rect2(a, b-a).abs().grow(1.0)
    for index: int in blockers.size():
        var box: Rect2 = blockers[index]
        if not box.intersects(sweep):
            continue
        var direction: Vector2 = b-a
        var t: float = clampf((box.get_center()-a).dot(direction)/maxf(0.01,direction.length_squared()),0.0,1.0)
        var point: Vector2 = a.lerp(b,t)
        var flight_y: float = lerpf(start_y,end_y,t)+sin(t*PI)*0.53
        if box.has_point(point) and flight_y < roof_heights[index]:
            return false
    return true