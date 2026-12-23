extends "res://scripts/atlas/stonework.gd"
## 石础、木柱、壁灯及悬挂织物。跟随镜头按结构跨隐藏整组近景遮挡。
const G := preload("res://scripts/atlas/guild_plan.gd")
const BEAM := Color("472938")
const OAK := Color("75422d")
const EDGE := Color("ac6741")
const WINE := Color("97233b")
const METAL := Color("d88939")
const BRONZE := Color("488884")
const PATINA := Color("285059")

const Carpentry:=preload("res://scripts/atlas/guild_carpentry.gd")

# 立柱与屋架均由这里出网格，不改变黄铜包边和灯罩的材质。
func _box(p: Vector3, size: Vector3, color: Color) -> void:
    var axis:=size.max_axis_index()
    if p!=Vector3.ZERO and size[axis]>.5 and (color==BEAM or color==OAK or color==EDGE):
        color=Carpentry.wood(color,axis)
    super._box(p,size,color)

func build() -> void:
    var sockets:=G.wall_lights()
    for i in G.PILLARS.size():
        _post(G.PILLARS[i].get_center())
        _lantern(sockets[i],1.)
        finish()
        get_child(-1).name="Post%d"%i
    _service_trim()
    for i in range(G.PILLARS.size(),sockets.size()):
        _lantern(sockets[i],.79 if i<6 else .85)
    finish()

func _service_trim() -> void:
    var back:=G.SERVICE_WALL
    var rim:=Vector3(G.WAITING.get_center().x+.62,3.71,G.EDGE+.13)
    beam(rim,rim+Vector3(0,-.82,1.21),.087,.09,BEAM)
    beam(rim+Vector3(0,-.82,1.21),G.wall_lights()[6]+Vector3.UP*.27,.056,.06,METAL)
    for i in [4,5]:
        var lamp:=G.wall_lights()[i]+Vector3.UP*.39
        beam(lamp,Vector3(lamp.x,3.79,G.BAR.end.y-.12),.066,.065,BEAM)
    var desk:=G.wall_lights()[7]+Vector3.UP*.44
    var bracket:=Vector3(desk.x,4.01,back+.15)
    beam(desk,bracket+Vector3.BACK*(desk.z-bracket.z),.062,.062,METAL)
    beam(bracket,Vector3(desk.x,bracket.y,desk.z+.08),.12,.13,BEAM)

func _post(at: Vector2) -> void:
    var p:=Vector3(at.x,0,at.y)
    var rise:=G.SPLICE
    _box(p+Vector3.UP*.23,Vector3(.91,.46,.91),Color("80767a"))
    _box(p+Vector3.UP*.49,Vector3(.89,.11,.89),Color("c2ada0"))
    _box(p+Vector3.UP*(rise+.54)*.5,Vector3(.64,rise-.54,.64),OAK)
    for side: float in [-1.,1.]:
        _box(p+Vector3(side*.29,(rise+.54)*.5,.31),Vector3(.048,rise-.57,.046),EDGE)
    for y: float in [.68,3.17]:
        _box(p+Vector3.UP*y,Vector3(.677,.13,.677),BEAM)
        for side: float in [-1.,1.]:
            _box(p+Vector3(side*.214,y,.342),Vector3(.051,.052,.033),METAL)
    var end:=p+Vector3(-.824,3.11,0)
    beam(end+Vector3.LEFT*.12,p+Vector3.UP*3.11,.082,.08,BEAM)
    beam(end,end+Vector3.DOWN*.28,.06,.071,METAL)

func _lantern(c: Vector3,s: float) -> void:
    var iron:=Color("362439")
    drum(c+Vector3.UP*.26*s,.41*s,0,.27*s,iron,4)
    drum(c+Vector3.DOWN*.26*s,.25*s,.327*s,.51*s,Color("fff0a1"),4)
    for i in 4:
        var v:=radial(i*PI*.5)
        beam(c+(v*.25+Vector3.DOWN*.26)*s,c+(v*.33+Vector3.UP*.26)*s,.046,.049,iron)
    drum(c+Vector3.DOWN*.33*s,.17*s,.31*s,.104*s,iron,4)
    drum(c+Vector3.DOWN*.44*s,.045*s,.106*s,.14*s,GOLD,6)

func swag(a: Vector3,b: Vector3,dye: Color,drop: float,depth: float) -> void:
    for i in 24:
        var u:=i/24.
        var v:=(i+1)/24.
        var l:=a.lerp(b,u)+Vector3.DOWN*drop*sin(u*PI)
        var r:=a.lerp(b,v)+Vector3.DOWN*drop*sin(v*PI)
        var hem:=Vector3.DOWN*depth
        var fold:=Vector3.BACK*.045*cos(u*TAU*6.)
        var next:=Vector3.BACK*.045*cos(v*TAU*6.)
        _quad(l,r,r+hem+next,l+hem+fold,dye.lightened(.065*(1.+sin(u*TAU*6.))))
        for f: float in [.12,.87]:
            var x:=l+f*(hem+fold)+Vector3.BACK*.012
            var y:=r+f*(hem+next)+Vector3.BACK*.012
            beam(x,y,.034,.048,Color("e4ad53"))
        if i%4==2:
            var m:=l+(hem+fold)*.5+Vector3.BACK*.022
            _quad(m+Vector3.UP*.137,m+Vector3.RIGHT*.105,m+Vector3.DOWN*.137,m+Vector3.LEFT*.105,Color("edc574"))
    for p: Vector3 in [a,b]:
        beam(p+Vector3.FORWARD*.39,p+Vector3.BACK*.11,.097,.11,METAL)
        drum(p-Vector3.UP*.13,.085,.103,.21,GOLD,8)

func _pennant(at: Vector3,w: float,h: float,dye: Color) -> void:
    var a:=at-Vector3.RIGHT*w*.5
    var b:=at+Vector3.RIGHT*w*.5
    var bottom:=at-Vector3.UP*h
    var c:=b+Vector3.DOWN*h*.72
    var d:=a+Vector3.DOWN*h*.72
    beam(a+Vector3.FORWARD*.32,a,.07,.074,BEAM)
    beam(b+Vector3.FORWARD*.32,b,.07,.074,BEAM)
    beam(a,b,.083,.081,EDGE)
    _quad(a,d,c,b,dye)
    _tri(d,bottom,c,dye)
    for v: Vector3 in [d,c]:
        beam(v,bottom,.047,.044,GOLD)
        beam(v,v+Vector3.UP*h*.72,.035,.035,METAL)
    for face: float in [-1.,1.]:
        var k:=at+Vector3(0,-h*.4,.055*face)
        for side: float in [-1,1]:
            beam(k+Vector3(-.2*side,-.21,0),k+Vector3(.2*side,.2,0),.055,.078,GOLD)
            beam(k+Vector3(-.07*side,-.19,.02*face),k+Vector3(-.2*side,-.055,.02*face),.054,.059,RIM)
        drum(k+Vector3.DOWN*.02,.102,.09,.15,GOLD,6)
