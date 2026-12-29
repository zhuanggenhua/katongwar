extends "res://scripts/atlas/stonework.gd"
## Each facade is laid out in its own wall plane, then rotated around the house.
const Places := preload("res://scripts/atlas/places.gd")
const LIME := Color("efdbb7")
const ROSE := Color("c56549")
const SLATE := Color("55798a")
const ORIEL := Color("f5e6c8")
const ASH := Color("89776a")
const TRIM := Color("63463a")
const DEPTH := 4.05
const NARROW_WIDTH := 4.56
const WINDOW_OFFSET := .297
enum Form { COTTAGE, LOFT, MERCHANT, HALL, MILLER }
const DISTRICT := [
    Form.LOFT,Form.COTTAGE,Form.HALL,Form.MERCHANT, Form.MILLER,
    Form.HALL,Form.COTTAGE,Form.MERCHANT, Form.MILLER,Form.LOFT,
    Form.COTTAGE,Form.HALL,Form.COTTAGE,Form.LOFT,Form.MERCHANT,
    Form.LOFT,Form.MILLER,Form.COTTAGE,Form.MERCHANT,Form.HALL,
    Form.COTTAGE,Form.MILLER,Form.LOFT]
const WALLS := [Color("f4e4c3"),Color("e0b98e"),Color("f4d7a9"),Color("f5e7d0"),Color("ecd2a4")]
const TILES := [ROSE,Color("a95641"),Color("ca7847"),SLATE,Color("bf583a"),Color("698576")]

func _ready() -> void:
    for i in Places.HOMES.size():
        var p: Vector2=Places.HOMES[i]
        var kind: int=DISTRICT[i]
        var roof: Color=TILES[(i*5+kind*2)%TILES.size()]
        _residence(Vector3(p.x,0,p.y),kind,roof,i)
    finish()

# 前门踏步的外沿相对住宅中心的坐标，门前小径也由此起步。
func _threshold(kind: int) -> Vector3:
    var x := -NARROW_WIDTH*WINDOW_OFFSET if kind==Form.MILLER else 0.
    return Vector3(x,0,DEPTH*.5+.48)

func _residence(p: Vector3, kind: int, tile: Color, index: int) -> void:
    var plaster: Color=WALLS[kind]
    var wide:=kind in [Form.MERCHANT,Form.HALL]
    var oak:=kind in [Form.LOFT,Form.MERCHANT]
    var h: float=[2.97,4.58,4.94,4.41,3.88][kind]
    var w:=5.36 if wide else NARROW_WIDTH
    var d:=DEPTH
    var pitch:=2.19 if wide else 2.56
    _box(p+Vector3.UP*h*.5,Vector3(w,h,d),plaster)
    _box(p+Vector3.UP*.22,Vector3(w+.18,.44,d+.18),Color("b4a294"))
    _box(p+Vector3.UP*(h-.06),Vector3(w+.15,.16,d+.16),TRIM)
    if oak: _box(p+Vector3.UP*2.38,Vector3(w+.16,.18,d+.16),TIMBER)
    for k in 4:
        var first:=verts.size()
        var face_width:=w if k%2==0 else d
        var out:=d*.5 if k%2==0 else w*.5
        _front(face_width,h,kind,k,oak,index)
        for j in range(first,verts.size()):
            verts[j]=p+(verts[j]+Vector3.BACK*out).rotated(Vector3.UP,k*PI/2)
            norms[j]=norms[j].rotated(Vector3.UP,k*PI/2)
    var eaves:=p+Vector3.UP*h
    if wide:
        var first:=verts.size()
        _roof(Vector3.ZERO,d,w,pitch,tile,plaster)
        for j in range(first,verts.size()):
            verts[j]=eaves+verts[j].rotated(Vector3.UP,PI/2)
            norms[j]=norms[j].rotated(Vector3.UP,PI/2)
        if kind==Form.HALL:
            for x: float in [-1.33,1.33]: _dormer(eaves+Vector3.RIGHT*x,tile,plaster)
        else:
            _dormer(eaves,tile,plaster)
    else:
        _roof(eaves,w,d,pitch,tile,plaster)
        var center:=eaves+Vector3(0,.87,d*.5+.25)
        if kind==Form.COTTAGE: _oculus(center)
        elif kind==Form.LOFT: _casement(center,.65,1.03,0)
        else:
            for s: float in [-1,1]:
                beam(center+Vector3(s*1.55,-.8,-.025),center+Vector3(0,.51,-.025),.11,.11,TIMBER)
    if index%3!=1 and index!=12:
        var chimney:=eaves+Vector3(-1.21,pitch*.72,-1.02)
        _box(chimney,Vector3(.52,1.88,.54),Color("d0aa8c"))
        _box(chimney+Vector3.UP*.93,Vector3(.73,.18,.72),TRIM)
        _box(chimney+Vector3.UP*1.03,Vector3(.36,.035,.38),DARK)

func _front(w: float,h: float,kind: int,k: int,oak: bool,index: int) -> void:
    var center_door:=kind!=Form.MILLER
    var row:=w*WINDOW_OFFSET
    var trim:=TRIM if oak else Color("ceb698")
    for s: float in [-1,1]:
        _box(Vector3(s*(w*.5-.08),h*.5,.018),Vector3(.18,h-.1,.13),trim)
        if k==0 and not center_door and s<0: continue
        if k==2 and s<0 and kind==Form.COTTAGE: continue
        _casement(Vector3(row*s,1.44,.0),.81,1.16,1 if oak else 0)
        if k==0 and kind in [Form.HALL,Form.COTTAGE] and (s>0 or index%2==1):
            for n in 5:
                var shrub:=Vector3(row*s+(n-2)*.31,.01,.32)
                var r:=.29+.048*cos(n*3.0+index)
                var leaf:=Color("52874a").lightened(.036*(n%3))
                drum(shrub,r*.73,r,.34,leaf.darkened(.10),7)
                drum(shrub+Vector3.UP*.34,r,r*.64,.18+r*.25,leaf,7)
    if k==0:
        var door:=Vector3(_threshold(kind).x,1.06,.06)
        _box(door,Vector3(1.25,2.11,.2),TRIM)
        _box(door+Vector3(0,-.04,.12),Vector3(.96,1.97,.08),Color("95552f") if index%3 else Color("4c7366"))
        for y: float in [-.57,.59]: _box(door+Vector3(0,y,.18),Vector3(.88,.09,.072),TRIM)
        _box(door+Vector3(.30,-.03,.224),Vector3(.105,.15,.08),GOLD)
        _box(door+Vector3(0,-.99,.18),Vector3(1.47,.16,.48),Color("c2b6a9"))
        if kind==Form.COTTAGE:
            for side: float in [-.59,.59]:
                beam(door+Vector3(side,.71,.16),door+Vector3(side,1.1,.6),.084,.097,TRIM)
            _box(door+Vector3(0,1.19,.35),Vector3(1.59,.16,.88),SLATE)
    if h<3.5: return
    var n:=3 if kind==Form.HALL and k%2==0 else 2
    var y:=(2.29+h)*.5
    for i in n:
        var x:=w*(float(i+.5)/n-.5)
        _casement(Vector3(x,y,0),.79 if n==3 else .91,minf(1.48,h-2.75),2 if kind==Form.HALL else 1)
    if oak:
        _box(Vector3(0,y,.045),Vector3(.13,h-2.39,.13),TRIM)
        for s: float in [-1,1]:
            beam(Vector3(s*(w*.5-.18),h-.12,.055),Vector3(s*(w*.5-.65),h-.78,.055),.105,.13,TRIM)
    if kind==Form.MERCHANT and k==0:
        _box(Vector3(0,2.41,.31),Vector3(3.76,.17,.69),TRIM)
        for i in 10: _box(Vector3((i-4.5)*.393,2.79,.62),Vector3(.061,.64,.074),TIMBER)
        _box(Vector3(0,3.11,.62),Vector3(3.75,.088,.10),TIMBER)
        for s: float in [-1,1]:
            _box(Vector3(1.79*s,3.11,.33),Vector3(.092,.094,.62),TIMBER)
            beam(Vector3(s*1.76,1.87,.1),Vector3(s*1.76,2.4,.57),.14,.12,TRIM)

func _casement(c: Vector3,w: float,h: float,style: int) -> void:
    var frame:=TRIM if style==1 else ASH
    var pane:=Color("668692") if style==0 else Color("45657b") if style==2 else Color("658b93")
    _box(c+Vector3.BACK*.025,Vector3(w,h,.092),frame)
    _box(c+Vector3.BACK*.083,Vector3(w-.156,h-.17,.044),pane)
    _box(c+Vector3(0,.20*h,.11),Vector3(w-.17,.38*h,.014),pane.lightened(.19))
    _box(c+Vector3.BACK*.134,Vector3(.052,h-.115,.04),TRIM)
    for y: float in [-.13,.15]:
        _box(c+Vector3(0,h*y,.134),Vector3(w-.1,.049,.04),TRIM)
    _box(c+Vector3(0,-h*.5,.081),Vector3(w+.19,.112,.245),Color("d3b99b"))
    if style==2: _box(c+Vector3(0,h*.5,.04),Vector3(w+.16,.14,.174),ORIEL)

func _oculus(c: Vector3) -> void:
    for i in 14:
        var a:=Vector3(cos(i*TAU/14),sin(i*TAU/14),0)*.38
        var b:=Vector3(cos((i+1)*TAU/14),sin((i+1)*TAU/14),0)*.38
        _tri(c,c+a,c+b,Color("557383"))
        beam(c+a,c+b,.113,.097,TRIM)
    for scale_vec: Vector3 in [Vector3(.054,.716,.058),Vector3(.716,.054,.058)]:
        _box(c+Vector3.BACK*.043,scale_vec,TIMBER)

func _dormer(eaves: Vector3,tile: Color,plaster: Color) -> void:
    # The visible face sits above the roof surface at the eaves.
    var face:=eaves+Vector3(0,0,1.96)
    _box(face+Vector3(0,.74,-.74),Vector3(1.28,1.37,1.48),plaster)
    _roof(face+Vector3(0,1.41,-.79),1.23,1.55,.74,tile,plaster)
    _casement(face+Vector3(0,.875,.005),.68,.86,1)
