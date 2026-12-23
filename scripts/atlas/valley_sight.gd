extends RefCounted
## 视野与镜头无关。越过一层树冠损失部分视距，近身必定发现。
const Terrain := preload("res://scripts/atlas/valley_terrain.gd")
const RANGE := 16.5
const WOOD_RANGE := 10.0
const Watch:=preload("res://scripts/atlas/valley_watch.gd")
const CLOSE:=Watch.CLOSE
const COVER_TIME := 1.5
enum { UNKNOWN, MEMORY, VISIBLE }
const TREE_COST := 2.0
var guard:=Watch.new()
var terrain: Terrain
var _intel:=PackedByteArray()
var _cover:=PackedFloat32Array()
var _lit:=PackedInt32Array()
var _origin:=Vector2i.MAX
var _rings:Array[Vector2i]=[]
var _parents:=PackedInt32Array()
var _distance:=PackedFloat32Array()
var in_woods:=false
var still:=0.
var radius:=RANGE
var watched:=false
var concealed:bool:
    get: return still>=COVER_TIME

func _init(field: Terrain) -> void:
    terrain=field
    _intel.resize(Terrain.GRID.get_area())
    _cover.resize(_intel.size())
    # 从内向外传播遮蔽距离。每个格子只访问一次，不必逐目标重复射线检测。
    for ring in range(1,ceili(RANGE/Terrain.STEP)+1):
        for side in 4:
            for t in range(-ring,ring):
                var offset:Vector2i=[Vector2i(t,-ring),Vector2i(ring,t),Vector2i(-t,ring),Vector2i(-ring,-t)][side]
                var d:=offset.length()*Terrain.STEP
                if d>RANGE: continue
                var parent:=Vector2i((Vector2(offset)*float(ring-1)/ring).round())
                var back:=parent-offset
                _parents.append(back.y*Terrain.GRID.size.x+back.x)
                _rings.append(offset)
                _distance.append(d)

func update(p:Vector2, seconds:float, moving:bool, enemy:Vector2, heading:Vector2) -> void:
    var id:=Terrain.cell(p)
    in_woods=terrain.kind_at(p)==Terrain.Kind.WOOD
    still=minf(COVER_TIME,still+seconds) if in_woods and not moving else 0.
    if id!=_origin:
        radius=WOOD_RANGE if in_woods else RANGE
        _origin=id
        _reveal()
    guard.orient(terrain,enemy,heading)
    watched=guard.detects(p,concealed)

func _reveal() -> void:
    for i in _lit: _intel[i]=MEMORY
    _lit.clear()
    var center:=Terrain.index(_origin)
    _cover[center]=0.
    _intel[center]=VISIBLE
    _lit.append(center)
    for n in _rings.size():
        if _distance[n]>radius: continue
        var id:=_origin+_rings[n]
        if not Terrain.GRID.has_point(id): continue
        var i:=Terrain.index(id)
        var cost:=_cover[i+_parents[n]]
        if terrain.cells[i]==Terrain.Kind.WOOD: cost+=TREE_COST
        _cover[i]=cost
        if _distance[n]>CLOSE and _distance[n]+cost>radius: continue
        _intel[i]=VISIBLE
        _lit.append(i)

func state(p: Vector2) -> int:
    var id:=Terrain.cell(p)
    return _intel[Terrain.index(id)] if Terrain.GRID.has_point(id) else UNKNOWN

func sees(p: Vector2) -> bool:
    return state(p)==VISIBLE
