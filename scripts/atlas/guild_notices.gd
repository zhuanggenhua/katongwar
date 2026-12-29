extends RefCounted
## Local XY is the face of the board. Two battens behind it belong to the
## registry screen. Nothing stands on the walkable floor below the frame.
const Joinery:=preload("res://scripts/atlas/guild_carpentry.gd")
const G:=Joinery.G
const BRASS:=Color("d19c53")
const GILT:=Color("f0c37a")
const INK:=Color("613e34")

static func build(b: Joinery) -> void:
    var start:=b.verts.size()
    # Rebated, clipped corners. Full thickness includes the return moulding.
    _panel(b,.994,.669,.075,-.041,.008,Color("362331"))
    _panel(b,1.,.675,.075,-.029,-.015,BRASS)
    _panel(b,.999,.674,.074,.008,.019,BRASS)
    _panel(b,.972,.647,.071,.019,.026,b.wood(Color("723728"),Vector3.AXIS_Z))
    _panel(b,.907,.542,.044,.026,.035,GILT)
    _panel(b,.886,.521,.039,.035,.036,b.wood(Color("632d27"),Vector3.AXIS_X))
    _panel(b,.855,.486,.035,.036,.037,Color("b1804e"))
    _panel(b,.852,.483,.033,.037,.038,b.wood(Color("69332c"),Vector3.AXIS_X))
    for side: float in [-1.,1.]:
        var x:=side*.938
        for y: float in [-.43,0.,.43]:
            _stud(b,Vector3(x,y,.029),.022,BRASS)
        for end: float in [-1.,1.]:
            var clamp:=Vector3(.689*side,.608*end,.022)
            for rib in [-1,0,1]:
                b._box(clamp+Vector3(.029*rib,0,0),Vector3(.024,.132,.048),GILT if rib==0 else BRASS)
        for y: float in [-.602,.602]:
            b._box(Vector3(.374*side,y,.032),Vector3(.476,.012,.009),BRASS)
            _stud(b,Vector3(.106*side,y,.036),.018,GILT)
    for y in [-.602,.602]:
        var p:=Vector3(0,y,.036)
        for i in 4:
            var a:=Vector3.UP.rotated(Vector3.BACK,i*PI*.5)
            var d:=a.rotated(Vector3.BACK,PI*.5)
            b._tri(p,p+a*.048,p+d*.048,GILT if i%2 else BRASS)
    # 拔钉时撕下的小纸角。空白处仍是旧木板，只有可阅读的纸有完整轮廓。
    for scrap in [Vector2(-.742,.32),Vector2(-.787,.252),Vector2(.716,-.244),
            Vector2(.784,-.302),Vector2(.727,.237),Vector2(-.745,-.216),Vector2(.12,-.40)]:
        var p:=Vector3(scrap.x,scrap.y,.04)
        _stud(b,p,.010,Color("3b2323"))
        if scrap.x in [-.742,.716,.727]: continue
        var a:=p+Vector3(-.036,.029,.0001)
        var c:=p+Vector3(.039,.033,.0001)
        var d:=p+Vector3(.011,-.045,.001)
        b._tri(a,c,d,Color("cb9460"))
        b._tri(c,d,p+Vector3(.046,-.012,.006),Color("e3b676"))
        _stud(b,p+Vector3.BACK*.003,.013,BRASS)
    var origin:=b._at(G.BOARD)+Vector3.UP*1.425
    for i in range(start,b.verts.size()):
        b.verts[i]=origin+b.verts[i].rotated(Vector3.UP,PI*.5)
        b.norms[i]=b.norms[i].rotated(Vector3.UP,PI*.5)

static func _panel(b: Joinery,w: float,h: float,cut: float,z: float,front: float,tint: Color) -> void:
    var points: Array[Vector2]=[Vector2(-w+cut,-h),Vector2(w-cut,-h),Vector2(w,-h+cut),Vector2(w,h-cut),
        Vector2(w-cut,h),Vector2(-w+cut,h),Vector2(-w,h-cut),Vector2(-w,-h+cut)]
    for i in 8:
        var p:=Vector3(points[i-1].x,points[i-1].y,front)
        var q:=Vector3(points[i].x,points[i].y,front)
        var step:=Vector3.FORWARD*(front-z)
        b._tri(Vector3.BACK*front,p,q,tint)
        b._quad(p+step,q+step,q,p,tint.darkened(.22))
        if z<=-.041: b._tri(Vector3.BACK*z,q+step,p+step,tint)

static func _stud(b: Joinery,c: Vector3,r: float,tint: Color) -> void:
    for j in 8:
        var a:=Vector3.RIGHT.rotated(Vector3.BACK,j*PI*.25)
        var d:=a.rotated(Vector3.BACK,PI*.25)
        b._tri(c+Vector3.BACK*.004,c+a*r,c+d*r,tint)
