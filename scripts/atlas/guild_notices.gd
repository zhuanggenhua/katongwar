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
    _panel(b,.886,.521,.039,.035,.036,Color("482729"))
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
    _page(b,Vector2(-.644,.194),.314,.451,-.082,0)
    _page(b,Vector2(-.274,.258),.253,.339,.033,1)
    _page(b,Vector2(.148,.174),.383,.495,.054,2)
    _page(b,Vector2(.615,.238),.315,.395,-.049,0)
    _page(b,Vector2(-.486,-.263),.308,.350,.066,2)
    _page(b,Vector2(-.085,-.277),.274,.328,-.050,0)
    _page(b,Vector2(.466,-.277),.358,.353,.097,1)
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

static func _page(b: Joinery,pos: Vector2,w: float,h: float,angle: float,style: int) -> void:
    var start:=b.verts.size()
    var paper: Color=[Color("ffe3af"),Color("ddb27b"),Color("fff0cd")][style]
    b._box(Vector3(.012,-.014,.037),Vector3(w,h,.001),Color("311e22"))
    b._box(Vector3.BACK*.039,Vector3(w,h,.003),paper)
    b._box(Vector3(0,h*.276,.042),Vector3(w*.56,.024,.002),INK)
    for i in 3+style:
        var width:=w*(.68-.12*((i+style)%3))
        b._box(Vector3(-.35*w+width*.5,h*.113-.036*i,.042),Vector3(width,.009,.002),INK)
    _stud(b,Vector3(.265*w,-.318*h,.044),.034,Color("ad2931"))
    _stud(b,Vector3(0,h*.419,.045),.021,GILT)
    for i in range(start,b.verts.size()):
        b.verts[i]=Vector3(pos.x,pos.y,0)+b.verts[i].rotated(Vector3.BACK,angle)
        b.norms[i]=b.norms[i].rotated(Vector3.BACK,angle)
