class_name BattlefieldLayout
extends Resource

@export var bounds: Rect2
@export var river_half_width: float
@export var river_spine: PackedVector2Array
## 每行保存 Y 坐标、左岸 X 和右岸 X，按 Y 递增。
@export var river_banks: PackedVector3Array
@export var shore_platforms: Array[Rect2] = []
@export var crossings: Array[Rect2]
@export var crossing_files: PackedInt32Array
@export var ford_index: int
@export var ford_approach: Vector2
@export var flank_entry: Vector2 = Vector2.INF
@export var flank_exit: Vector2 = Vector2.INF
@export var deployment_zones: Array[Rect2]
@export var spawn_points: PackedVector2Array
@export var retreat_zones: Array[Rect2]
@export var village_square: Rect2
@export var objective_name: String = "村心"
@export var capture_seconds: float

func crossing_at(y: float) -> int:
    for index: int in crossings.size():
        if y > crossings[index].position.y and y < crossings[index].end.y:
            return index
    return -1

func river_center(y: float) -> float:
    if not river_banks.is_empty():
        var edges: Vector2 = _bank_limits(y)
        return (edges.x+edges.y)*0.5
    for index: int in range(1,river_spine.size()):
        var next: Vector2 = river_spine[index]
        if y <= next.y:
            var previous: Vector2 = river_spine[index-1]
            var fraction: float = clampf(inverse_lerp(previous.y,next.y,y),0.0,1.0)
            return lerpf(previous.x,next.x,fraction)
    return river_spine[-1].x if not river_spine.is_empty() else 0.0

func river_offset(point: Vector2) -> float:
    return point.x - river_center(point.y)

func river_edges(y: float) -> Vector2:
    if not river_banks.is_empty():
        return _bank_limits(y)
    var center: float = river_center(y)
    return Vector2(center-river_half_width,center+river_half_width)

func river_contains(point: Vector2) -> bool:
    var edges: Vector2 = river_edges(point.y)
    return point.x > edges.x and point.x < edges.y

func river_span() -> Vector2:
    var span: Vector2 = Vector2(0.0,0.0)
    if not river_banks.is_empty():
        for row: Vector3 in river_banks:
            span.x = minf(span.x,row.y)
            span.y = maxf(span.y,row.z)
        return span
    for point: Vector2 in river_spine:
        span.x = minf(span.x,point.x)
        span.y = maxf(span.y,point.x)
    return span + Vector2(-river_half_width,river_half_width)

func _bank_limits(y: float) -> Vector2:
    for index: int in range(1,river_banks.size()):
        var next: Vector3 = river_banks[index]
        if y <= next.x:
            var previous: Vector3 = river_banks[index-1]
            var fraction: float = clampf(inverse_lerp(previous.x,next.x,y),0.0,1.0)
            return Vector2(previous.y,previous.z).lerp(Vector2(next.y,next.z),fraction)
    return Vector2(river_banks[-1].y,river_banks[-1].z)

func crossing_margin() -> float:
    return river_half_width + 24.0
