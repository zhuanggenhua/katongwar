extends "res://scripts/atlas/guild_carpentry.gd"
## 二楼北翼的楼板与西侧双跑楼梯。以一楼地坪为零，切层时单独收起 Deck。
const RISE := G.RAIL_LEVEL
const SOFFIT := RISE-.32
const STORE_EAST := G.BOARD.position.x
const STORE_FRONT := G.EDGE+.10
const WAINSCOT := Color("603637")

func furnish() -> void:
    _deck()
    _batch("Deck")
    _edge_beam()
    _batch("EdgeBeam")
    _storehouse()
    _stock()
    _cloakroom()
    _batch("Storehouse")
    _stairs()
    _batch("StoneSteps")
    _handrails()
    _batch("Flight")

func _batch(label: String) -> void:
    finish()
    get_child(-1).name=label

func _deck() -> void:
    var slab:=G.ARCADE
    var planks:=.05
    var core:=RISE-SOFFIT-planks
    _box(_at(slab)+Vector3.UP*(SOFFIT+core*.5),Vector3(slab.size.x,core,slab.size.y),EDGING)
    var depth:=slab.size.y/16.
    for row in 16:
        var z:=slab.position.y+(row+.5)*depth
        var x:=slab.position.x
        while x<slab.end.x-.001:
            var width:=minf(slab.end.x-x,2.55+(row%3)*1.20 if x==slab.position.x else 6.)
            var tint:=Color("ac724a").darkened(.037*((row+roundi(x))%4))
            _box(Vector3(x+width*.5,RISE-.025,z),Vector3(width-.009,planks,depth-.009),tint)
            x+=width

func _edge_beam() -> void:
    # 梁在东侧上口柱之后起跨，西端不穿过楼梯。
    var start:=G.STAIR.end.x+.05
    var width:=G.INSIDE.end.x-start
    var face:=Vector3(start+width*.5,SOFFIT,G.EDGE)
    _box(face+Vector3(0,-.135,-.14),Vector3(width,.27,.28),EDGING)
    _box(face+Vector3(0,-.198,.019),Vector3(width,.049,.047),HONEY)
    _box(face+Vector3(0,.144,.005),Vector3(width,.306,.061),WAINSCOT)
    for x: float in [STORE_EAST-.12,G.SERVICE_SCREEN.get_center().x]:
        _box(Vector3(x,SOFFIT-.154,G.EDGE-.13),Vector3(.43,.34,.314),OAK)

func _storehouse() -> void:
    # 库房东墙与接待员后场相连，门洞在两段墙之间，告示板固定在南段外面。
    var x:=STORE_EAST-.12
    var left:=G.BACK+1.97
    var right:=G.BACK+3.67
    for limits: Vector2 in [Vector2(G.BACK+.10,left),Vector2(right,STORE_FRONT)]:
        var c:=Vector3(x,0,(limits.x+limits.y)*.5)
        var span:=limits.y-limits.x
        _box(c+Vector3(-.01,SOFFIT*.5,0),Vector3(.22,SOFFIT,span),WAINSCOT)
        for h: float in [.09,2.60,3.31]:
            _box(c+Vector3.UP*h,Vector3(.269,.121,span),EDGING)
        # 线脚与饰板退入墙身，给东侧告示板的木框让位。
        var count:=ceili(span/.277)
        for i in count:
            var z:=limits.x+(i+.5)*span/count
            _box(Vector3(STORE_EAST-.0125,1.337,z),Vector3(.025,2.364,span/count-.013),wood(OAK.darkened(.22+.039*(i%3)),Vector3.AXIS_Y))
    # 压条退在牌面之后，隔断与可拆卸的公告牌各自收边。
    var rail:=G.BOARD.get_center().y
    for y: float in [.42,2.29]:
        _box(Vector3(STORE_EAST+.009,y,rail),Vector3(.029,.095,2.20),wood(EDGING,Vector3.AXIS_Z))
        _box(Vector3(STORE_EAST+.026,y+.031,rail),Vector3(.014,.021,2.20),HONEY)
    for side: float in [-1,1]:
        _box(Vector3(STORE_EAST+.012,1.355,rail+side*1.091),Vector3(.032,1.96,.061),EDGING)
    # 两根板背横档承托外框，固定在东墙，完全藏在板后。
    for h: float in [1.07,1.82]:
        _box(Vector3(STORE_EAST+.004,h,G.BOARD.get_center().y),Vector3(.014,.063,G.BOARD.size.y-.24),EDGING)
    var head:=2.45
    _box(Vector3(x,(head+SOFFIT)*.5,(left+right)*.5),Vector3(.24,SOFFIT-head,right-left),WAINSCOT)
    _box(Vector3(x,head+.092,(left+right)*.5),Vector3(.34,.184,right-left+.38),OAK)
    for z: float in [left-.09,right+.09]:
        _box(Vector3(x,head*.5,z),Vector3(.31,head,.18),EDGING)
        _box(Vector3(x,head-.085,z),Vector3(.346,.085,.18),HONEY)
    var turn:=G.STAIR.end.x+.05
    var west:=G.WEST+.10
    var east:=STORE_EAST-.24
    _box(Vector3((west+turn)*.5,SOFFIT*.5,G.EDGE-.06),Vector3(turn-west,SOFFIT,.12),WAINSCOT)
    _box(Vector3((turn+east)*.5,SOFFIT*.5,STORE_FRONT-.11),Vector3(east-turn,SOFFIT,.22),WAINSCOT)

func _stock() -> void:
    # 两段货架错开北窗，南排五箱与东侧收货通道分离。
    for span: Vector2 in [Vector2(.68,2.50),Vector2(4.52,7.33)]:
        var width:=span.y-span.x
        var center:=Vector3(G.WEST+(span.x+span.y)*.5,0,G.BACK+1.065)
        for side: float in [-1.,1.]:
            _box(center+Vector3((width*.5-.057)*side,1.11,0),Vector3(.114,2.22,.82),EDGING)
        for row in 4:
            var base:=center+Vector3.UP*(.12+row*.67)
            _box(base,Vector3(width,.11,.83),OAK)
            if row==3: continue
            var slots:=3 if width>2. else 2
            for j in slots:
                var bin:=base+Vector3((j-(slots-1)*.5)*.77,.055,0)
                if (j+row)%3==0:
                    drum(bin,.226,.258,.38,Color("bb8150"),9)
                    drum(bin+Vector3.UP*.38,.263,.10,.114,STONE,9)
                    drum(bin+Vector3.UP*.49,.12,.122,.057,TEAL,9)
                else:
                    _box(bin+Vector3.UP*.216,Vector3(.652,.432,.65),WAINSCOT)
                    _box(bin+Vector3(0,.216,.34),Vector3(.318,.174,.036),STONE)
                    _box(bin+Vector3(0,.216,.364),Vector3(.134,.052,.025),HONEY)
    for i in 5:
        var p:=Vector3(G.WEST+1.10+i*.94,0,G.BACK+6.22)
        var h:=.74 if i%2==0 else .89
        _box(p+Vector3.UP*h*.5,Vector3(.705,h,.814),OAK)
        for s: float in [-1.,1.]:
            _box(p+Vector3(.261*s,h*.5+.015,0),Vector3(.067,h+.03,.852),EDGING)
        beam(p+Vector3(-.32,h+.023,-.36),p+Vector3(.32,h+.023,.36),.092,.042,HONEY)
        _box(p+Vector3(0,h*.53,-.409),Vector3(.22,.184,.024),STONE)

func _cloakroom() -> void:
    var start:=G.STAIR.end.x+.19
    var width:=STORE_EAST-start-.08
    var mid:=Vector3(start+width*.5,0,STORE_FRONT)
    for j in 14:
        _box(mid+Vector3((j-6.5)*width/14.,1.741,.018),Vector3(width/14.-.014,3.482,.06),OAK.darkened(.17+.035*(j%3)))
    for h: float in [.22,1.59,2.76,3.37]:
        _box(mid+Vector3(0,h,.05),Vector3(width,.15,.12),EDGING)
    for i in 4:
        _box(mid+Vector3((width-.168)*(i/3.-.5),SOFFIT*.5,.057),Vector3(.168,SOFFIT,.146),EDGING)
    for i in 6:
        var peg:=mid+Vector3((i-2.5)*.67,2.78,.10)
        beam(peg,peg+Vector3(0,.08,.118),.064,.064,HONEY)
        if i in [2,5]:
            var h:=1.38 if i==2 else 1.86
            var cloth:=TEAL if i==2 else CRIMSON
            for k in 5:
                var c:=peg+Vector3((k-2)*.10,-h*.5,.083+.027*(k%2))
                _box(c,Vector3(.109,h-.09*absf(k-2),.073),cloth.darkened(.11*(k%2)))
            _box(peg+Vector3(0,-.16,.106),Vector3(.56,.11,.10),HONEY)

func _stairs() -> void:
    for i in G.STAIR_TREADS:
        var step:=G.step_slab(i)
        var p:=step.get_center()
        var height:=step.size.y-.087
        _box(Vector3(p.x,height*.5,p.z),Vector3(step.size.x,height,step.size.z),Color("5b5969"))
        _box(Vector3(p.x,step.end.y-.0435,p.z),Vector3(step.size.x,.087,step.size.z-.003),Color("889098").lightened(.016*(i%3)))
        _nosing(step.end.z,step.end.y)
    # 第二十四级就是楼板的前缘。
    _nosing(G.EDGE,RISE)

func _nosing(z: float,y: float) -> void:
    _box(Vector3(G.STAIR.get_center().x,y-.024,z+G.NOSING*.5),Vector3(G.STAIR.size.x,.048,G.NOSING),Color("ccbb9e"))

func _handrails() -> void:
    var landing:=G.step_slab(11)
    for x: float in [G.STAIR.position.x,G.STAIR.end.x]:
        var base:=Vector3(x,0,G.STAIR.end.y)
        var lower:=Vector3(x,landing.end.y,landing.end.z)
        var upper:=Vector3(x,landing.end.y,landing.position.z)
        var head:=Vector3(x,RISE,G.EDGE)
        _rail(base,lower,10)
        _rail(lower,upper,5)
        _rail(upper,head,10)
        for corner: Vector3 in [base,lower,upper,head]:
            _box(corner+Vector3.UP*.57,Vector3(.185,1.14,.185),EDGING)
            _box(corner+Vector3.UP*1.10,Vector3(.241,.075,.241),HONEY)
            drum(corner+Vector3.UP*1.137,.104,.046,.134,OAK,6)
        drum(base,.139,.126,.29,WAINSCOT,8)

func _rail(a: Vector3,b: Vector3,n: int) -> void:
    beam(a+Vector3.UP*.088,b+Vector3.UP*.088,.164,.163,EDGING)
    beam(a+Vector3.UP*.948,b+Vector3.UP*.948,.15,.147,WAINSCOT)
    beam(a+Vector3.UP*1.032,b+Vector3.UP*1.032,.158,.049,HONEY)
    for i in range(1,n):
        var p:=a.lerp(b,float(i)/n)
        _box(p+Vector3.UP*.504,Vector3(.085,.815,.085),OAK)
        _box(p+Vector3.UP*.748,Vector3(.104,.096,.104),WAINSCOT)
