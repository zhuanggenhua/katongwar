class_name LegionBattlefield
extends Node2D

const CELL: float = 32.0
@export var layout: BattlefieldLayout
## 沿用基础波纹的地图由脚本画水，带水面材质的地图自行绘制。
@export var draw_river_ripples: bool = true
var grid: AStarGrid2D = AStarGrid2D.new()
var _movement_footprints: Dictionary[Vector2i, Array] = {}
var _river_x_span: Vector2
var shot_obstacles: Array[Rect2] = []
var _movement_cells: Dictionary[Vector2i, bool] = {}
var _shot_cells: Dictionary[Vector2i, Rect2] = {}
var _dynamic_obstacles: Dictionary = {}
var _movement_owners: Dictionary = {}
var _shot_owners: Dictionary = {}
var obstruction_revision: int = 0
var water_time: float = 0.0
var forests: Array[Rect2] = []

func _ready() -> void:
    assert(layout != null, "战场缺少布局资源")
    set_process(draw_river_ripples)
    _river_x_span = layout.river_span()
    var first_cell: Vector2i = cell_at(layout.bounds.position)
    var last_cell: Vector2i = cell_at(layout.bounds.end)
    grid.region = Rect2i(first_cell, last_cell - first_cell + Vector2i.ONE)
    grid.cell_size = Vector2(CELL, CELL)
    grid.offset = Vector2(CELL * 0.5, CELL * 0.5)
    grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
    grid.update()
    for node: Node in get_tree().get_nodes_in_group(&"map_obstacle"):
        if node is Sprite2D and is_ancestor_of(node):
            var footprint: Rect2 = obstacle_footprint(node)
            if node.get_meta(&"blocks_movement", true):_index_movement_footprint(footprint.grow(10.0))
            if node.get_meta(&"blocks_shots", true):shot_obstacles.append(footprint)
    for zone: Node in get_tree().get_nodes_in_group(&"forest_zone"):
        if zone is Node2D and is_ancestor_of(zone):
            var size: Vector2 = zone.get_meta(&"size",Vector2(240,160))
            forests.append(Rect2(to_local(zone.global_position)-size*0.5,size))
    for x: int in range(grid.region.position.x, grid.region.end.x):
        for y: int in range(grid.region.position.y, grid.region.end.y):
            var cell: Vector2i = Vector2i(x, y)
            grid.set_point_solid(cell, not terrain_open(grid.get_point_position(cell)))

func obstacle_footprint(node: Node2D) -> Rect2:
    var size: Vector2 = node.get_meta(&"footprint",Vector2(52,34))
    if node.get_meta(&"local_footprint",false):
        return (global_transform.affine_inverse() * node.global_transform) * Rect2(-size*0.5,size)
    return Rect2(to_local(node.global_position)-size*0.5,size)

func terrain_open(point: Vector2) -> bool:
    var cell: Vector2i = cell_at(point)
    if not layout.bounds.has_point(point) or _movement_cells.has(cell):
        return false
    if point.x > _river_x_span.x and point.x < _river_x_span.y and layout.crossing_at(point.y) < 0 and layout.river_contains(point):
        if not layout.shore_platforms.any(func(platform: Rect2) -> bool: return platform.has_point(point)):
            return false
    if _movement_footprints.has(cell):
        for obstacle: Rect2 in _movement_footprints[cell]:
            if obstacle.has_point(point):
                return false
    return true

func _index_movement_footprint(footprint: Rect2) -> void:
    var first: Vector2i = cell_at(footprint.position)
    var last: Vector2i = cell_at(footprint.end)
    for x: int in range(first.x,last.x+1):
        for y: int in range(first.y,last.y+1):
            var cell: Vector2i = Vector2i(x,y)
            if not _movement_footprints.has(cell):
                _movement_footprints[cell] = []
            _movement_footprints[cell].append(footprint)

func set_cell_obstruction(cell: Vector2i, blocks_movement: bool, blocks_shots: bool) -> void:
    var id: StringName = StringName("legacy:%d:%d" % [cell.x, cell.y])
    if blocks_movement or blocks_shots:
        register_dynamic_obstacle(id, [cell], blocks_movement, blocks_shots)
    else:
        unregister_dynamic_obstacle(id)

func register_dynamic_obstacle(id: StringName, cells: Array[Vector2i], blocks_movement: bool, blocks_shots: bool) -> void:
    assert(not id.is_empty(), "动态障碍 ID 不能为空")
    unregister_dynamic_obstacle(id)
    var valid: Array[Vector2i] = []
    for cell: Vector2i in cells:
        if not grid.is_in_boundsv(cell) or valid.has(cell):
            continue
        valid.append(cell)
        if blocks_movement:
            if not _movement_owners.has(cell):
                _movement_owners[cell] = {}
            _movement_owners[cell][id] = true
            _movement_cells[cell] = true
        if blocks_shots:
            if not _shot_owners.has(cell):
                _shot_owners[cell] = {}
            _shot_owners[cell][id] = true
            _shot_cells[cell] = Rect2(Vector2(cell) * CELL, Vector2.ONE * CELL)
        grid.set_point_solid(cell, not terrain_open(grid.get_point_position(cell)))
    _dynamic_obstacles[id] = {"cells": valid, "movement": blocks_movement, "shots": blocks_shots}
    if not valid.is_empty() and (blocks_movement or blocks_shots):
        obstruction_revision += 1

func unregister_dynamic_obstacle(id: StringName) -> void:
    if not _dynamic_obstacles.has(id):
        return
    var obstacle: Dictionary = _dynamic_obstacles[id]
    for cell: Vector2i in obstacle.cells:
        if obstacle.movement:
            _movement_owners[cell].erase(id)
            if _movement_owners[cell].is_empty():
                _movement_owners.erase(cell)
                _movement_cells.erase(cell)
        if obstacle.shots:
            _shot_owners[cell].erase(id)
            if _shot_owners[cell].is_empty():
                _shot_owners.erase(cell)
                _shot_cells.erase(cell)
        grid.set_point_solid(cell, not terrain_open(grid.get_point_position(cell)))
    _dynamic_obstacles.erase(id)
    if not obstacle.cells.is_empty() and (obstacle.movement or obstacle.shots):
        obstruction_revision += 1

func cell_at(point: Vector2) -> Vector2i:
    return Vector2i(floori(point.x / CELL), floori(point.y / CELL))

func closest_open(point: Vector2) -> Vector2:
    var cell: Vector2i = cell_at(point)
    var minimum: Vector2i = grid.region.position
    var maximum: Vector2i = grid.region.end - Vector2i.ONE
    cell = cell.clamp(minimum, maximum)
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
    return point

func deployment_point(team: int, requested: Vector2, front: Vector2, columns: int, count: int) -> Vector2:
    var zone: Rect2 = layout.deployment_zones[team]
    var offsets: PackedVector2Array = PackedVector2Array()
    var formation: Rect2 = Rect2(Vector2.ZERO, Vector2.ZERO)
    for index: int in count:
        var offset: Vector2 = FormationPlanner.offset(index, columns, count, front)
        offsets.append(offset)
        formation = formation.expand(offset)
    var minimum: Vector2 = zone.position - formation.position + Vector2.ONE
    var maximum: Vector2 = zone.end - formation.end - Vector2.ONE
    if minimum.x > maximum.x or minimum.y > maximum.y:
        return Vector2.INF
    var bounded: Vector2 = requested.clamp(minimum, maximum)
    if _formation_open(bounded, offsets):
        return bounded
    var best: Vector2 = Vector2.INF
    var score: float = INF
    var first: Vector2i = cell_at(minimum)
    var last: Vector2i = cell_at(maximum)
    for x: int in range(first.x, last.x + 1):
        for y: int in range(first.y, last.y + 1):
            var candidate: Vector2 = grid.get_point_position(Vector2i(x,y))
            var distance: float = bounded.distance_squared_to(candidate)
            if distance >= score or candidate != candidate.clamp(minimum,maximum):
                continue
            if _formation_open(candidate, offsets):
                best = candidate
                score = distance
    return best

func _formation_open(center: Vector2, offsets: PackedVector2Array) -> bool:
    if not terrain_open(center):
        return false
    for offset: Vector2 in offsets:
        if not terrain_open(center + offset):
            return false
    return true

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

func clear_shot(from: Vector2, to: Vector2, origin_cover: Rect2 = Rect2(), target_cover: Rect2 = Rect2()) -> bool:
    var bounds: Rect2 = Rect2(from,to-from).abs().grow(0.001)
    var origin_owner: StringName = _cover_owner(origin_cover)
    var target_owner: StringName = _cover_owner(target_cover)
    for obstacle: Rect2 in shot_obstacles:
        var origin_support: bool = origin_cover.has_area() and obstacle.has_point(from) and obstacle.intersects(origin_cover)
        var target_support: bool = target_cover.has_area() and obstacle.has_point(to) and obstacle.intersects(target_cover)
        if obstacle != origin_cover and obstacle != target_cover and not origin_support and not target_support and _blocks_segment(obstacle, bounds, from, to):
            return false
    for cell: Vector2i in _shot_cells:
        var obstacle: Rect2 = _shot_cells[cell]
        var owners: Dictionary = _shot_owners[cell]
        if owners.size() == 1 and (owners.has(origin_owner) or owners.has(target_owner)):
            continue
        if _blocks_segment(obstacle, bounds, from, to):
            return false
    return true

func _cover_owner(cover: Rect2) -> StringName:
    if not cover.has_area():
        return &""
    var chosen: StringName = &""
    var score: float = INF
    for id: StringName in _dynamic_obstacles:
        var obstacle: Dictionary = _dynamic_obstacles[id]
        if not obstacle.shots or obstacle.cells.is_empty():
            continue
        var first: Vector2i = obstacle.cells[0]
        var area: Rect2 = Rect2(Vector2(first) * CELL, Vector2.ONE * CELL)
        for cell: Vector2i in obstacle.cells:
            area = area.merge(Rect2(Vector2(cell) * CELL, Vector2.ONE * CELL))
        if not cover.grow(CELL).encloses(area) or not area.grow(CELL).encloses(cover):
            continue
        var candidate: float = cover.position.distance_squared_to(area.position) + cover.end.distance_squared_to(area.end)
        if candidate < score:
            chosen = id
            score = candidate
    return chosen

func _blocks_segment(obstacle: Rect2, bounds: Rect2, from: Vector2, to: Vector2) -> bool:
    if not obstacle.intersects(bounds,true):
        return false
    if obstacle.has_point(from) or obstacle.has_point(to):
        return true
    var a: Vector2 = obstacle.position
    var b: Vector2 = Vector2(obstacle.end.x,a.y)
    var c: Vector2 = obstacle.end
    var d: Vector2 = Vector2(a.x,c.y)
    return Geometry2D.segment_intersects_segment(from,to,a,b) != null \
        or Geometry2D.segment_intersects_segment(from,to,b,c) != null \
        or Geometry2D.segment_intersects_segment(from,to,c,d) != null \
        or Geometry2D.segment_intersects_segment(from,to,d,a) != null

func _process(delta: float) -> void:
    water_time += delta
    queue_redraw()

func _draw() -> void:
    if not draw_river_ripples:
        return
    var length: float = layout.bounds.size.y
    var count: int = ceili(length / 38.0)
    for i: int in count:
        var y: float = layout.bounds.position.y + fposmod(float(i) * length / float(count) + water_time * 16.0,length)
        if layout.crossing_at(y) >= 0:
            continue
        var x: float = layout.river_center(y) + sin(float(i) * 1.6) * 74.0
        draw_line(Vector2(x - 12, y), Vector2(x + 12, y), Color(0.72, 0.92, 0.94, 0.23), 2.0, true)

func closest_formation_slot(point: Vector2) -> Vector2:
    return point if terrain_open(point) else closest_open(point)

func in_forest(point: Vector2) -> bool:
    for patch: Rect2 in forests:
        if patch.has_point(point):return true
    return false

func speed_at(point: Vector2) -> float:
    if in_forest(point):return 0.76
    if in_ford(point):return 0.70
    return 1.0

func in_ford(point: Vector2) -> bool:
    return layout.ford_index >= 0 and layout.ford_index < layout.crossings.size() and layout.crossings[layout.ford_index].has_point(point)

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
