extends RefCounted
## 将实际道路、桥面和树冠投到河谷寻路网格。林缘可走，树干仍由 Region 阻挡。
const Region := preload("res://scripts/atlas/region.gd")
enum Kind { MEADOW, ROAD, BRIDGE, WOOD }
const NAMES := ["草地", "道路", "桥面", "林地"]
const FACTORS := [1.0, 1.30, 1.30, 0.65]
const SPEED := 4.2
const STEP := 0.5
const CANOPY := 1.95
const LIMIT:=Vector2i(Region.WALK_LIMIT/STEP)
const GRID := Rect2i(-LIMIT,2*LIMIT+Vector2i.ONE)
var buildings:Dictionary[Vector2i,bool]={}
var cells := PackedByteArray()

func _init(region: Region) -> void:
    cells.resize(GRID.get_area())
    for root: Vector2 in region.tree_roots:
        _paint(root,root,CANOPY,Kind.WOOD)
    for i in region.roads.size():
        var line:=region.roads[i]
        _paint(Vector2(line.x,line.y),Vector2(line.z,line.w),region.road_widths[i]-.09,Kind.ROAD)
    for z: float in Region.BRIDGES:
        var center:=Vector2(region._river_center(z),z)
        var half:=Vector2(Region.BRIDGE_LENGTH, Region.BRIDGE_WIDTH*.5)
        for x in range(ceili((center.x-half.x)/STEP),floori((center.x+half.x)/STEP)+1):
            for y in range(ceili((z-half.y)/STEP),floori((z+half.y)/STEP)+1):
                cells[index(Vector2i(x,y))]=Kind.BRIDGE

func _paint(a: Vector2,b: Vector2,r: float,kind: Kind) -> void:
    var margin:=Vector2.ONE*r
    var low:=Vector2i(((a.min(b)-margin)/STEP).ceil()).max(GRID.position)
    var high:=Vector2i(((a.max(b)+margin)/STEP).floor()).min(GRID.end-Vector2i.ONE)
    for y in range(low.y,high.y+1):
        for x in range(low.x,high.x+1):
            var id:=Vector2i(x,y)
            var p:=Vector2(id)*STEP
            var nearest:=a if a==b else Geometry2D.get_closest_point_to_segment(p,a,b)
            if p.distance_squared_to(nearest)<=r*r:
                cells[index(id)]=kind

static func index(id: Vector2i) -> int:
    var cell:=id-GRID.position
    return cell.y*GRID.size.x+cell.x

static func cell(p: Vector2) -> Vector2i:
    return Vector2i((p/STEP).round())

func kind_at(p: Vector2) -> int:
    var id:=cell(p)
    return cells[index(id)] if GRID.has_point(id) else Kind.MEADOW

func speed_to(p: Vector2) -> float:
    return SPEED*FACTORS[kind_at(p)]

func weight(id: Vector2i) -> float:
    # 最快格的权重为 1，八方向距离仍是剩余耗时的下界。
    return FACTORS[Kind.ROAD]/FACTORS[cells[index(id)]]
