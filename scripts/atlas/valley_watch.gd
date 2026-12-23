extends RefCounted
## 开阔地按实际方位检查遮挡，目标在林中时才使用与地面提示一致的正面扇区。
const Terrain:=preload("res://scripts/atlas/valley_terrain.gd")
const HALF_ANGLE:=PI*.28
const REACH:=11.
const FOREST:=6.
const CLOSE:=3.
const SEGMENTS:=40
var _terrain:Terrain
var origin:=Vector2.INF
var forward:=Vector2.ZERO
var lengths:=PackedFloat32Array()

func _init() -> void:
    lengths.resize(SEGMENTS+1)

func orient(terrain:Terrain,p:Vector2,direction:Vector2) -> void:
    if _terrain==terrain and origin==p and forward==direction: return
    _terrain=terrain
    origin=p
    forward=direction
    for i in lengths.size():
        var ray:=direction.rotated(lerpf(-HALF_ANGLE,HALF_ANGLE,float(i)/SEGMENTS))
        lengths[i]=_range_along(ray)

func _range_along(ray:Vector2) -> float:
    var reach:=REACH
    # 在林地内至多看清六格，林缘更远时只看到树林边。建筑挡住后面的路。
    for step in range(1,int(REACH/Terrain.STEP)+1):
        var distance:=step*Terrain.STEP
        if distance>reach: break
        var id:=Terrain.cell(origin+ray*distance)
        if not Terrain.GRID.has_point(id) or _terrain.buildings.has(id):
            reach=maxf(CLOSE,distance-Terrain.STEP*.5)
            break
        if _terrain.cells[Terrain.index(id)]==Terrain.Kind.WOOD:
            reach=minf(reach,maxf(FOREST,distance-Terrain.STEP*.5))
    return reach

func detects(point:Vector2,hidden:bool) -> bool:
    var delta:=point-origin
    var distance:=delta.length()
    if distance<=CLOSE: return true
    if hidden or distance>REACH: return false
    if _terrain.kind_at(point)!=Terrain.Kind.WOOD:
        return distance<=_range_along(delta/distance)
    var angle:=forward.angle_to(delta)
    if absf(angle)>HALF_ANGLE: return false
    var slot:=(angle/HALF_ANGLE+1.)*.5*SEGMENTS
    var i:=clampi(floori(slot),0,SEGMENTS-1)
    return distance<=lerpf(lengths[i],lengths[i+1],slot-i)
