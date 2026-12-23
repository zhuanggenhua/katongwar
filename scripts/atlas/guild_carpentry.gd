extends "res://scripts/atlas/stonework.gd"
## Guild timber palette and shared cabinet and rug construction.
const G := preload("res://scripts/atlas/guild_plan.gd")
const OAK := Color("85462d")
const HONEY := Color("c88345")
const EDGING := Color("482936")
const TEAL := Color("21717c")
const CRIMSON := Color("a52f42")
const LAMP := Color("ffcc52")
var rng := RandomNumberGenerator.new()

# 公会网格为不透明材质，顶点色 A 只传递顺纹轴。石材、纸张、食物等保留 1。
static func wood(tint: Color, along: int) -> Color:
    return Color(tint,.2+.25*along)

# 木板只在四边收一道薄斜面，留住顶面高度和外部轮廓。
func _plank(center: Vector3, size: Vector3, tint: Color) -> void:
    var bevel:=minf(.019,size.y*.18)
    var head:=center+Vector3.UP*(size.y*.5)
    var edge:=head-Vector3.UP*bevel
    var bottom:=center-Vector3.UP*(size.y*.5)
    var corners: Array[Vector3]=[]
    var inset: Array[Vector3]=[]
    for side in [Vector3(1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1),Vector3(-1,0,1)]:
        corners.append(side*size*.5)
        inset.append(corners[-1]-side*bevel)
    var axis:=Vector3.AXIS_X if size.x>size.z else Vector3.AXIS_Z
    var tone:=wood(tint,axis)
    _quad(head+inset[0],head+inset[1],head+inset[2],head+inset[3],tone)
    _quad(bottom+corners[3],bottom+corners[2],bottom+corners[1],bottom+corners[0],tone.darkened(.26))
    for i in 4:
        var a:=corners[i-1]
        var b:=corners[i]
        _quad(bottom+a,bottom+b,edge+b,edge+a,tone.darkened(.16))
        _quad(edge+a,edge+b,head+inset[i],head+inset[i-1],tone.lightened(.17))

func _at(rect: Rect2) -> Vector3:
    return Vector3(rect.get_center().x,0,rect.get_center().y)

func _rug(p: Vector3,w: float,d: float,base: Color) -> void:
    _box(p,Vector3(w,.022,d),base.darkened(.3))
    _box(p+Vector3.UP*.013,Vector3(w-.15,.018,d-.15),Color("ecad51"))
    _box(p+Vector3.UP*.025,Vector3(w-.25,.015,d-.25),base)
    for s: float in [-1,1]:
        _box(p+Vector3(0,.04,s*(d*.5-.29)),Vector3(w-.24,.01,.058),RIM)

func _shelves(rect: Rect2) -> Array[Vector3]:
    var q:=_at(rect)
    _box(q+Vector3.UP*1.28,Vector3(rect.size.x,2.56,.37),EDGING)
    var rows: Array[Vector3]=[]
    for row in 2:
        var shelf:=q+Vector3(0,.88+row*.86,.14)
        _box(shelf,Vector3(rect.size.x,.095,.46),HONEY)
        rows.append(shelf)
    return rows
