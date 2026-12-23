extends RefCounted
const Places := preload("res://scripts/atlas/places.gd")
const Terrain:=preload("res://scripts/atlas/valley_terrain.gd")
const STEP := Terrain.STEP
var terrain:Terrain
var _shortest:AStarGrid2D
var step:=STEP
var grid := AStarGrid2D.new()

func _init(town: bool, passable: Callable, room_blocks: Array = [], room := false, floor_bounds := Rect2(-10,-7,20,14), spacing:=STEP, field:Terrain=null) -> void:
    terrain=field
    step=spacing
    if room:
        var inner:=floor_bounds.grow(-.49)
        var first:=Vector2i((inner.position/step).ceil())
        grid.region=Rect2i(first,Vector2i((inner.end/step).floor())-first+Vector2i.ONE)
    else:
        grid.region=Places.CITY_GRID if town else Terrain.GRID
    grid.cell_size = Vector2.ONE*step
    grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
    grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
    grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
    grid.update()
    var blocks := room_blocks if room else Places.obstacles() if town else []
    for x in range(grid.region.position.x,grid.region.end.x):
        for y in range(grid.region.position.y,grid.region.end.y):
            var id := Vector2i(x,y)
            var p := Vector2(id)*step
            var building:=not town and not Places.clear(p,false)
            if building and terrain: terrain.buildings[id]=true
            if (not town and (building or not passable.call(p))) or (town and not room and (not Places.ground(p) or p.distance_to(Places.FOUNTAIN)<2.5)):
                grid.set_point_solid(id)
            elif terrain:
                grid.set_point_weight_scale(id,terrain.weight(id))
    for r: Rect2 in blocks:
        var bounds := r.grow(.49)
        for x in range(ceili(bounds.position.x/step),ceili(bounds.end.x/step)):
            for y in range(ceili(bounds.position.y/step),ceili(bounds.end.y/step)):
                if grid.is_in_bounds(x,y): grid.set_point_solid(Vector2i(x,y))

func valid(p: Vector2i) -> bool:
    return grid.is_in_boundsv(p) and not grid.is_point_solid(p)

# 只在首次按距离选路时才复制通行格，不复制临时绕行封锁。
func _distance_grid() -> AStarGrid2D:
    if _shortest: return _shortest
    _shortest=AStarGrid2D.new()
    _shortest.region=grid.region
    _shortest.cell_size=grid.cell_size
    _shortest.diagonal_mode=grid.diagonal_mode
    _shortest.default_compute_heuristic=grid.default_compute_heuristic
    _shortest.default_estimate_heuristic=grid.default_estimate_heuristic
    _shortest.update()
    for y in range(grid.region.position.y,grid.region.end.y):
        for x in range(grid.region.position.x,grid.region.end.x):
            var id:=Vector2i(x,y)
            if grid.is_point_solid(id): _shortest.set_point_solid(id)
    return _shortest

func route(start: Vector2, end: Vector2, shortest:=false) -> PackedVector2Array:
    var a := Vector2i((start/step).round())
    var b := Vector2i((end/step).round())
    if not valid(a) or not valid(b): return []
    var nav:=_distance_grid() if terrain and shortest else grid
    var path := nav.get_point_path(a,b)
    if path.size()>1 and path[0].distance_squared_to(start)<.0001: path.remove_at(0)
    return path

## 只临时封住巡逻走廊。原有河岸、树干和聚落阻挡不参与恢复。
func around(start: Vector2, end: Vector2, a: Vector2, b: Vector2, radius: float) -> PackedVector2Array:
    var saved: Array[Vector2i]=[]
    var margin:=Vector2.ONE*(radius+step)
    var low:=Vector2i(((a.min(b)-margin)/step).floor())
    var high:=Vector2i(((a.max(b)+margin)/step).ceil())
    for x in range(low.x,high.x+1):
        for y in range(low.y,high.y+1):
            var cell:=Vector2i(x,y)
            if not valid(cell): continue
            var p:=Vector2(cell)*step
            var nearest:=Geometry2D.get_closest_point_to_segment(p,a,b)
            if p.distance_to(nearest)>radius+step*.75: continue
            grid.set_point_solid(cell)
            saved.append(cell)
    var alternate:=route(start,end)
    for cell in saved: grid.set_point_solid(cell,false)
    return alternate
