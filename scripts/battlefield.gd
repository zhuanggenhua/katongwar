class_name LegionBattlefield
extends Node2D

const CELL: float = 32.0
var grid: AStarGrid2D = AStarGrid2D.new()
var obstacles: Array[Rect2] = []
var water_time: float = 0.0
var forests: Array[Rect2] = []

func _ready() -> void:
    grid.region = Rect2i(-30, -18, 60, 36)
    grid.cell_size = Vector2(CELL, CELL)
    grid.offset = Vector2(CELL * 0.5, CELL * 0.5)
    grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
    grid.update()
    for node: Node in get_tree().get_nodes_in_group(&"map_obstacle"):
        if node is Sprite2D and is_ancestor_of(node):
            var size: Vector2 = node.get_meta(&"footprint", Vector2(52, 34))
            obstacles.append(Rect2(node.position - size * 0.5, size))
    for zone: Node in get_tree().get_nodes_in_group(&"forest_zone"):
        if zone is Node2D and is_ancestor_of(zone):
            var size: Vector2 = zone.get_meta(&"size",Vector2(240,160))
            forests.append(Rect2(zone.position-size*0.5,size))
    for x: int in range(-30, 30):
        for y: int in range(-18, 18):
            var cell: Vector2i = Vector2i(x, y)
            grid.set_point_solid(cell, not terrain_open(grid.get_point_position(cell)))

func terrain_open(point: Vector2) -> bool:
    if absf(point.x) > 930.0 or absf(point.y) > 545.0:
        return false
    if absf(point.x) < 128.0 and not (point.y > 12.0 and point.y < 180.0) and not (point.y > -365.0 and point.y < -285.0):
        return false
    for obstacle: Rect2 in obstacles:
        if obstacle.grow(10.0).has_point(point):
            return false
    return true

func cell_at(point: Vector2) -> Vector2i:
    return Vector2i(floori(point.x / CELL), floori(point.y / CELL))

func closest_open(point: Vector2) -> Vector2:
    var cell: Vector2i = cell_at(point)
    cell.x = clampi(cell.x, -29, 28)
    cell.y = clampi(cell.y, -17, 16)
    if not grid.is_point_solid(cell):
        return grid.get_point_position(cell)
    for radius: int in range(1, 20):
        var best: Vector2 = Vector2.INF
        var distance: float = INF
        for x: int in range(-radius, radius + 1):
            for y: int in range(-radius, radius + 1):
                if absi(x) != radius and absi(y) != radius:
                    continue
                var test: Vector2i = cell + Vector2i(x, y)
                if grid.is_in_boundsv(test) and not grid.is_point_solid(test):
                    var pos: Vector2 = grid.get_point_position(test)
                    if pos.distance_squared_to(point) < distance:
                        distance = pos.distance_squared_to(point)
                        best = pos
        if best != Vector2.INF:
            return best
    return Vector2(-400, 80)

func walk_segment(from: Vector2, to: Vector2, margin: float = 6.0) -> bool:
    var steps: int = maxi(1,ceili(from.distance_to(to)/8.0))
    for i: int in range(steps+1):
        var point: Vector2 = from.lerp(to,float(i)/float(steps))
        for offset: Vector2 in [Vector2.ZERO,Vector2(margin,0),Vector2(-margin,0),Vector2(0,margin),Vector2(0,-margin)]:
            if not terrain_open(point+offset):return false
    return true

func path_to(from: Vector2, to: Vector2) -> PackedVector2Array:
    var end: Vector2 = closest_formation_slot(to)
    if walk_segment(from,end):return PackedVector2Array([end])
    var raw: PackedVector2Array = grid.get_point_path(cell_at(closest_open(from)),cell_at(closest_open(end)))
    if raw.is_empty():return raw
    if walk_segment(raw[-1],end,0.0):raw.append(end)
    var result: PackedVector2Array = PackedVector2Array()
    var anchor: Vector2 = from
    var cursor: int = 0
    while cursor<raw.size():
        var next: int = cursor
        for j: int in range(cursor+1,raw.size()):
            if not walk_segment(anchor,raw[j]):break
            next=j
        # Never steer back to the centre of the cell currently occupied.
        if anchor.distance_to(raw[next])>2.0:result.append(raw[next])
        anchor=raw[next]
        cursor=next+1
    return result

func clear_shot(from: Vector2, to: Vector2, ignore: Rect2 = Rect2()) -> bool:
    var bounds: Rect2 = Rect2(from,to-from).abs().grow(0.001)
    for obstacle: Rect2 in obstacles:
        # The rail leaves the 2D firing lane open. Scenery uses its existing solid footprint.
        if obstacle == ignore or not obstacle.intersects(bounds,true):
            continue
        if obstacle.has_point(from) or obstacle.has_point(to):
            return false
        var a: Vector2 = obstacle.position
        var b: Vector2 = Vector2(obstacle.end.x,a.y)
        var c: Vector2 = obstacle.end
        var d: Vector2 = Vector2(a.x,c.y)
        if Geometry2D.segment_intersects_segment(from,to,a,b) != null \
        or Geometry2D.segment_intersects_segment(from,to,b,c) != null \
        or Geometry2D.segment_intersects_segment(from,to,c,d) != null \
        or Geometry2D.segment_intersects_segment(from,to,d,a) != null:
            return false
    return true

func _process(delta: float) -> void:
    water_time += delta
    queue_redraw()

func _draw() -> void:
    for i: int in range(34):
        var y: float = fmod(float(i) * 41.0 + water_time * 16.0 + 900.0, 1200.0) - 600.0
        if y > 0.0 and y < 192.0 or y > -384.0 and y < -256.0:
            continue
        var x: float = sin(float(i) * 1.6) * 50.0
        draw_line(Vector2(x - 12, y), Vector2(x + 12, y), Color(0.72, 0.92, 0.94, 0.23), 2.0, true)

func closest_formation_slot(point: Vector2) -> Vector2:
    return point if terrain_open(point) else closest_open(point)

func in_forest(point: Vector2) -> bool:
    for patch: Rect2 in forests:
        if patch.has_point(point):return true
    return false

func speed_at(point: Vector2) -> float:
    if in_forest(point):return 0.76
    if absf(point.x) < 145.0 and point.y < -270.0:return 0.70
    return 1.0

func ranged_damage_at(point: Vector2) -> float:
    return 0.65 if in_forest(point) else 1.0

func march_files(point: Vector2, ahead: Vector2, front: Vector2, requested: int) -> int:
    var side: Vector2 = front.orthogonal()
    for files: int in range(requested,0,-1):
        var half: float = float(files-1)*19.0
        var fits: bool = true
        for test: Vector2 in [point,point.lerp(ahead,0.5),ahead]:
            if not terrain_open(test+side*half) or not terrain_open(test-side*half):
                fits = false
                break
        if fits:return files
    return 1
