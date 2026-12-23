extends "res://scripts/atlas/stonework.gd"
## Landmark shop façades face the street along +Z. Step edges meet Z = 0.

const WOOD := Color("50302d")
const EDGE_WOOD := Color("a36843")
const GLASS_DARK := Color("593b3b")
const GLASS_HONEY := Color("ffb158")
const GLASS_LIGHT := Color("ffd793")
const WROUGHT := Color("38313d")
const LIMESTONE := Color("c5a99b")
const BASALT := Color("77717d")
const LEAF := Color("468664")
const LIGHT_LEAF := Color("8db65e")
const AQUA := Color("67b8ae")
const EMBER := Color("f47938")
const INK := Color("3a2932")

var kind: String

func _ready() -> void:
    match kind:
        "forge":
            _forge()
        "herbs":
            _herbs()
        "market":
            _market()
        _:
            push_error("Unknown shopfront: " + kind)
            return
    finish()

func _forge() -> void:
    var charcoal := Color("615868")
    var iron := Color("566678")
    _sill_steps(2.22)
    _plinth(7.88, 5.14, -3.48, BASALT)
    _box(Vector3(-1.44, 1.88, -4.73), Vector3(4.94, 2.90, 2.80), charcoal)
    _box(Vector3(2.54, 1.72, -3.69), Vector3(2.16, 2.60, 4.95), Color("676471"))
    _gable_roof(Vector3(-1.41, 3.34,-4.87),2.82,1.55,1.36,iron,charcoal)
    _shed_canopy(-3.94, .92, -3.27, -.33, 3.01, 2.17, iron, false)
    for x: float in [-3.85,.83]:
        _box(Vector3(x,1.26,-.49),Vector3(.25,2.22,.24),WOOD)
        _box(Vector3(x,.30,-.49),Vector3(.42,.38,.43),BASALT)
        beam(Vector3(x,1.71,-.51),Vector3(x*.80,2.23,-.51),.14,.14,EDGE_WOOD)
    _box(Vector3(-1.90,.89,-3.21),Vector3(2.96,1.78,1.17),BASALT)
    _arch_frame(Vector3(-2.17,1.03,-2.59),.60,.15,.43,LIMESTONE)
    _front_panel(_arched_outline(Vector2(-2.17,1.03), .60,.44),-2.57,.05,Color("542939"))
    _front_panel(_arched_outline(Vector2(-2.17,.89), .45,.50),-2.53,.06,EMBER)
    for i in 5:
        var x := -2.57 + i * .20
        var height := .36 + .09 * ((i * 13) % 4)
        _front_panel(PackedVector2Array([Vector2(x-.11,.53),Vector2(x+.12,.54),
            Vector2(x+.035,.54+height),Vector2(x-.025,.64)]),-2.49,.023,Color("ffcc69").darkened(.053*(i%3)))
    _box(Vector3(-2.17,.51,-2.43),Vector3(1.52,.16,.34),BASALT)
    _box(Vector3(-2.52,.28,-1.12),Vector3(.67,.56,.57),EDGE_WOOD.darkened(.12))
    _anvil(Vector3(-2.52,.57,-1.12), 1.0)
    _box(Vector3(-.56,.57,-2.80),Vector3(1.08,.26,.60),EDGE_WOOD)
    _box(Vector3(-1.01,.28,-2.80),Vector3(.14,.56,.45),WOOD)
    _box(Vector3(-.09,.28,-2.80),Vector3(.14,.56,.45),WOOD)
    _shop_door(Vector3(.1,0,-1.31), .64, 1.81, WOOD, Color("675055"))
    _box(Vector3(.09,1.09,-1.65),Vector3(1.53,1.46,.55),charcoal)
    _box(Vector3(2.53,2.81,-3.78),Vector3(1.56,4.65,1.64),charcoal)
    for row in 9:
        _brick_row(2.53,1.06+row*.51,-2.91,1.58,.46,BASALT,row)
    for height: float in [1.02,4.02,5.23,6.19]:
        _box(Vector3(2.53,height,-3.76),Vector3(1.83,.23,1.87),LIMESTONE.darkened(.23))
    _box(Vector3(2.53,5.64,-3.76),Vector3(1.56,1.04,1.68),charcoal)
    _box(Vector3(2.53,6.32,-3.76),Vector3(1.92,.16,1.93),charcoal)
    _box(Vector3(2.53,6.413,-3.76),Vector3(1.15,.028,1.13),WROUGHT.darkened(.22))
    _tall_window(Vector3(2.46,1.78,-1.18),.75,.93,EMBER,true)
    _tall_window(Vector3(3.66,2.10,-3.7),.75,.93,GLASS_HONEY,true,PI/2)
    var sign := Vector3(2.58,2.87,-.60)
    _sign_bracket(sign,2.37)
    _medallion(sign,.50,Color("435362"))
    _anvil(sign+Vector3(0,-.19,.12),.62)
    _lamp(Vector3(1.29,2.31,-.78))

func _herbs() -> void:
    var sage := Color("d9dfae")
    var fern := Color("477b63")
    var bright := Color("9bd087")
    _sill_steps(2.07)
    _plinth(7.70,4.80,-3.51,LIMESTONE)
    _box(Vector3(.48,1.69,-3.75),Vector3(5.22,2.44,4.03),sage)
    _gable_roof(Vector3(.53,2.95,-3.87),2.65,2.12,1.34,fern,sage)
    _box(Vector3(0,1.53,-1.42),Vector3(1.89,2.21,.57),sage)
    _shop_door(Vector3(0,0,-1.12),.72,1.94,Color("386452"),Color("597e63"))
    _shed_canopy(-1.01,.94,-1.75,-.81,2.69,2.48,fern,false)
    _tall_window(Vector3(-1.52,1.61,-1.66),.68,1.27,Color("b5e7a9"),true)
    var tower := Vector3(-2.79,0,-3.60)
    drum(tower,1.30,1.24,.48,LIMESTONE,10)
    drum(tower + Vector3.UP*.48,1.20,1.08,4.55,sage,10)
    for height: float in [.54, 2.74, 4.88]:
        drum(tower + Vector3.UP*height,1.28 if height < 3.0 else 1.17,1.26 if height < 3.0 else 1.20,.14,Color("8c9a65"),10)
    for angle: float in [0.0,.66,1.26]:
        _tall_window(tower + radial(angle)*1.11 + Vector3.UP*4.13,.47,1.30,Color("cbeaa3"),true,angle)
    var levels: Array[float] = [5.02,5.28,5.72,6.32,7.06,7.80,8.32]
    var radii: Array[float] = [1.54,1.46,1.18,.85,.50,.20,.032]
    for i in range(levels.size()-1):
        drum(tower + Vector3.UP*levels[i],radii[i],radii[i+1],levels[i+1]-levels[i],fern.lightened(.035*(i%2)),12)
        drum(tower + Vector3.UP*(levels[i]-.058),radii[i]+.025,radii[i]+.017,.064,bright.darkened(.22),12)
    drum(tower + Vector3.UP*8.04,.075,.12,.32,Color("ceac60"),8)
    drum(tower + Vector3.UP*8.36,.12,0,.21,GOLD,8)
    _greenhouse()
    _flower_box(Vector3(-2.66,.55,-1.75),1.93,Color("e99bba"))
    _flower_box(Vector3(2.65,.58,-.42),2.61,Color("ffc668"))
    var sign := Vector3(.36,3.52,-1.64)
    _medallion(sign,.58,Color("426e60"))
    _potion(sign+Vector3(0,-.02,.12))

func _market() -> void:
    var adobe := Color("f2d0a0")
    var ochre := Color("bf7940")
    var painted := Color("5f567f")
    _sill_steps(2.42)
    _plinth(8.20,5.47,-3.28,LIMESTONE)
    _box(Vector3(0,2.91,-4.48),Vector3(7.79,4.93,3.89),adobe)
    _hip_roof(0.0,-4.14,5.35,4.15,2.41,1.42,ochre)
    for x: float in [-2.76,0.0,2.76]:
        _tall_window(Vector3(x,4.27,-2.45),.98,1.16,GLASS_HONEY,true)
        _box(Vector3(x,3.55,-2.37),Vector3(1.26,.14,.33),EDGE_WOOD)
    for x: float in [-3.83,-1.30,1.30,3.83]:
        _box(Vector3(x,1.39,-.91),Vector3(.32,2.16,.40),LIMESTONE)
        _box(Vector3(x,.62,-.91),Vector3(.47,.42,.50),BASALT.lightened(.22))
        _box(Vector3(x,2.37,-.91),Vector3(.53,.23,.53),RIM)
    for x: float in [-2.56,0.0,2.56]:
        _arch_frame(Vector3(x,2.30,-.67),1.04,.21,1.91,RIM)
    _box(Vector3(0,3.33,-1.33),Vector3(8.14,.28,2.09),adobe)
    _box(Vector3(0,3.52,-1.29),Vector3(8.40,.14,2.23),EDGE_WOOD)
    _shed_canopy(-4.18,4.18,-2.25,-.28,3.86,3.52,ochre,false)
    _shop_door(Vector3(0,0,-2.51), .76,2.12,WOOD,Color("987045"))
    for x: float in [-2.53,2.53]:
        var can := Color("ac5157") if x < 0.0 else painted
        _shed_canopy(x-1.12,x+1.12,-2.11,-.20,2.08,1.88,can,true)
        _box(Vector3(x,.86,-.76),Vector3(2.01,.22,.71),EDGE_WOOD)
        _box(Vector3(x,.55,-.87),Vector3(1.85,.47,.49),WOOD)
        _crate(Vector3(x*.83,.49,-1.32), .53)
        _crate(Vector3(x*1.22,.50,-1.10), .73)
        for i in 7:
            var fruit := Vector3(x-.73+.24*i,1.04,-.65 + .075*(i%2))
            var tint := Color("f6b35c") if i%3 == 0 else Color("bf6f54")
            drum(fruit,.119,.088,.13,tint,6)
    for i in 12:
        var x := -3.84 + i*.69
        var y := 3.58 + .24*pow(absf(x)/4.0,1.5)
        var tint: Color = [Color("d95d56"), Color("e9a84e"),Color("5a958f")][i%3]
        _tri(Vector3(x-.17,y,-.31),Vector3(x+.02,y-.33,-.21),Vector3(x+.18,y+.024,-.31),tint)
    var sign := Vector3(0,3.83,-.20)
    _medallion(sign,.32,painted)
    _front_panel(PackedVector2Array([Vector2(-.22,3.89),Vector2(.22,3.89),Vector2(.13,3.69),Vector2(-.13,3.69)]),-.114,.032,GOLD)

func _sill_steps(width: float) -> void:
    _box(Vector3(0,.08,-.76),Vector3(width,.16,1.52),BASALT.lightened(.15))
    _box(Vector3(0,.24,-.92),Vector3(width-.14,.16,1.20),LIMESTONE)
    _box(Vector3(0,.38,-1.09),Vector3(width-.31,.14,.86),LIMESTONE.lightened(.10))
    _box(Vector3(0,.156,-.024),Vector3(width+.02,.033,.048),LIMESTONE)
    _box(Vector3(0,.314,-.345),Vector3(width-.12,.034,.055),RIM.darkened(.10))

func _plinth(width: float, depth: float, z: float, tint: Color) -> void:
    _box(Vector3(0,.25,z),Vector3(width,.50,depth),tint.darkened(.34))
    _brick_row(0,.26,z+depth*.50,width,.40,tint,1)
    _box(Vector3(0,.49,z),Vector3(width+.09,.125,depth+.08),tint.lightened(.11))

func _brick_row(x: float,y: float,z: float,w: float,height: float,tint: Color,course: int) -> void:
    var count := maxi(2,roundi(w/.63) + course%2)
    var size := w/count
    for i in count:
        var stone := tint.lightened(.055*((i*5+course*3)%4))
        _box(Vector3(x-w*.5+size*(i+.5), y,z),Vector3(size-.025,height,.096),stone)

func _gable_roof(center: Vector3, half: float, depth: float, rise: float, tint: Color, plaster: Color) -> void:
    var near := Vector3(0,0,depth)
    var back := Vector3(0,0,-depth)
    var peak := Vector3.UP*rise
    var left := Vector3.LEFT*half
    var right := Vector3.RIGHT*half
    _tri(center+left+near,center+right+near,center+peak+near,plaster)
    _tri(center+right+back,center+left+back,center+peak+back,plaster.darkened(.10))
    for side: Vector3 in [left,right]:
        var eave := center+side
        _shingles(center+peak+back,center+peak+near,eave+near,eave+back,tint)
        beam(eave+near,center+peak+near,.155,.18,tint.darkened(.42))
        beam(eave+near+Vector3.UP*.105,center+peak+near+Vector3.UP*.105,.074,.077,tint.lightened(.18))
        _box(eave,Vector3(.13,.18,depth*2.0),WOOD)
    _box(center+peak+Vector3.UP*.08,Vector3(.165,.19,depth*2+.08),tint.lightened(.18))
    _box(center+near,Vector3(half*2.0,.13,.15),WOOD)

func _shingles(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
    var rows := maxi(3,roundi(a.distance_to(d)/.46))
    var count := maxi(4,roundi(a.distance_to(b)/.42))
    _up_quad(a,b,c,d,tint.darkened(.41))
    for row in rows:
        var low := float(row+1) / rows
        var high := float(row) / rows
        var left_high := a.lerp(d,high) + Vector3.UP*.021
        var right_high := b.lerp(c,high) + Vector3.UP*.021
        var left_low := a.lerp(d,low) + Vector3.UP*.078
        var right_low := b.lerp(c,low) + Vector3.UP*.078
        for j in count+1:
            var open := (j-.5*(row%2)) / count
            var from := maxf(open+.043/count,0)
            var to := minf(open+.96/count,1)
            if from >= to:
                continue
            var tile := tint.lightened(.039*((j*7+row*3)%5))
            var aa := left_high.lerp(right_high,from)
            var bb := left_high.lerp(right_high,to)
            var cc := left_low.lerp(right_low,to)
            var dd := left_low.lerp(right_low,from)
            _up_quad(aa,bb,cc,dd,tile)

func _hip_roof(x: float,z: float,y: float,w: float,d: float,h: float,tint: Color) -> void:
    var p := Vector3(x,y,z)
    var a := p + Vector3(-w,0,d)
    var b := p + Vector3(w,0,d)
    var c := p + Vector3(w,0,-d)
    var e := p + Vector3(-w,0,-d)
    var left := p + Vector3(-w*.57,h,0)
    var right := p + Vector3(w*.57,h,0)
    _shingles(left,right,b,a,tint)
    _shingles(right,left,e,c,tint.lightened(.06))
    _shingles(right,right,c,b,tint.darkened(.04))
    _shingles(left,left,a,e,tint.darkened(.09))
    for corner: Vector3 in [a,b,c,e]:
        beam(corner, left if corner.x<x else right,.112,.13,tint.darkened(.24))
    beam(left,right,.16,.16,tint.lightened(.22))
    _box(p,Vector3(w*2+.05,.16,d*2+.04),tint.darkened(.37))

func _shed_canopy(l: float,r: float,back: float,front: float,top: float,end: float,tint: Color, fabric: bool) -> void:
    if fabric:
        for i in 9:
            var span: float = (r-l)/9
            var x := l+span*i
            var cloth := tint if i%2==0 else Color("f5dbad")
            _up_quad(Vector3(x,top,back),Vector3(x+span,top,back),Vector3(x+span,end,front),Vector3(x,end,front),cloth)
            _quad(Vector3(x,end-.13,front),Vector3(x+span,end-.13,front),Vector3(x+span,end,front),Vector3(x,end,front),cloth)
            _tri(Vector3(x,end-.13,front),Vector3(x+span*.53,end-.29,front),Vector3(x+span,end-.13,front),cloth)
    else:
        _shingles(Vector3(l,top,back),Vector3(r,top,back),Vector3(r,end,front),Vector3(l,end,front),tint)
    _box(Vector3((l+r)*.5,end,front),Vector3(r-l,.10,.11),WOOD)

func _up_quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
    if ((b-a).cross(c-a) + (c-a).cross(d-a)).y >= 0.0:
        _quad(a,b,c,d,tint)
    else:
        _quad(d,c,b,a,tint)

func _tall_window(at: Vector3,w: float,h: float,tint: Color,arch: bool,angle := 0.0) -> void:
    var begin := verts.size()
    if arch:
        _front_panel(_arched_outline(Vector2(0,h*.12),w*.5,-h*.5),.013,.16,GLASS_DARK)
        _front_panel(_arched_outline(Vector2(0,h*.12),w*.388,-h*.403),.04,.016,tint)
    else:
        _box(Vector3.ZERO,Vector3(w,h,.16),GLASS_DARK)
        _box(Vector3(0,0,.091),Vector3(w*.81,h*.81,.037),tint)
    var z := .119 if not arch else .057
    for x: float in [-w*.205,w*.205]:
        _box(Vector3(x,0,z),Vector3(.048,h*.78,.032),EDGE_WOOD)
    _box(Vector3(0,-h*.04,z),Vector3(w*.84,.056,.045),EDGE_WOOD)
    _box(Vector3(0,-h*.48,.06),Vector3(w*1.14,.103,.27),LIMESTONE)
    _box(Vector3(-w*.31,h*.17,z-.009),Vector3(.045,h*.27,.009),tint.lightened(.24))
    var frame := Basis(Vector3.UP,angle)
    for i in range(begin,verts.size()):
        verts[i] = at+frame*verts[i]
        norms[i] = frame*norms[i]

func _arched_outline(spring: Vector2,radius: float,floor_y: float) -> PackedVector2Array:
    var profile := PackedVector2Array([Vector2(spring.x-radius,floor_y),Vector2(spring.x+radius,floor_y)])
    for i in 11:
        var angle := PI*i/10
        profile.append(spring+Vector2(cos(angle),sin(angle)*.82)*radius)
    return profile

func _front_panel(profile: PackedVector2Array,z: float,depth: float,tint: Color) -> void:
    var indices := Geometry2D.triangulate_polygon(profile)
    for i in range(0,indices.size(),3):
        var a := profile[indices[i]]
        var b := profile[indices[i+1]]
        var c := profile[indices[i+2]]
        _tri(Vector3(a.x,a.y,z),Vector3(b.x,b.y,z),Vector3(c.x,c.y,z),tint)
    for i in profile.size():
        var a := profile[i]
        var b := profile[(i+1)%profile.size()]
        _quad(Vector3(a.x,a.y,z-depth),Vector3(b.x,b.y,z-depth),Vector3(b.x,b.y,z),Vector3(a.x,a.y,z),tint.darkened(.24))

func _arch_frame(center: Vector3,radius: float,trim: float,floor_y: float,tint: Color) -> void:
    var origin := Vector2(center.x,center.y)
    for i in 9:
        var a := PI*i/9+.014
        var b := PI*(i+1)/9-.014
        var u := Vector2(cos(a),sin(a)*.82)
        var v := Vector2(cos(b),sin(b)*.82)
        _front_panel(PackedVector2Array([origin+u*radius,origin+u*(radius+trim),
            origin+v*(radius+trim),origin+v*radius]),center.z,.19,tint.lightened(.045*(i%2)))
    for side: float in [-1.0,1.0]:
        var w := radius+trim*.5
        _box(Vector3(center.x+side*w,(center.y+floor_y)*.5,center.z-.10),Vector3(trim,center.y-floor_y,.21),tint)

func _shop_door(at: Vector3,half: float,height: float,trim: Color,board: Color) -> void:
    var spring := Vector3(at.x,.42+height*.61,at.z)
    _front_panel(_arched_outline(Vector2(spring.x,spring.y),half,.42),at.z+.025,.15,trim.darkened(.22))
    _arch_frame(spring,half,.128,.42,trim)
    for i in 7:
        var x := at.x+(-.9 + .3*i)*half
        var full := spring.y-.43 + sqrt(maxf(.0, half*half-(x-at.x)*(x-at.x)))*.675
        _box(Vector3(x,.43+full*.5,at.z+.054),Vector3(.263*half,full,.067),board.lightened(.042*((i*3)%4)))
    _box(Vector3(at.x,spring.y-.69,at.z+.107),Vector3(half*1.61,.094,.046),trim)
    _box(Vector3(at.x+half*.46,spring.y-.38,at.z+.127),Vector3(.09,.116,.078),GOLD)

func _sign_bracket(at: Vector3,depth: float) -> void:
    _box(at+Vector3(0,.58,-depth*.46),Vector3(.12,.115,depth),EDGE_WOOD)
    _box(at+Vector3(0,.27,-.04),Vector3(.047,.59,.061),WROUGHT)
    beam(at+Vector3(0,.64,-depth*.87),at+Vector3(0,.78,-.17),.08,.08,WOOD)

func _medallion(at: Vector3,radius: float,tint: Color) -> void:
    for layer in 2:
        var points := PackedVector2Array()
        var r := radius * (1.0 if layer == 0 else .84)
        for i in 12:
            var angle := TAU*i/12
            points.append(Vector2(at.x+cos(angle)*r,at.y+sin(angle)*r))
        _front_panel(points,at.z+.046*layer,.12,Color("d6ac66") if layer==0 else tint)

func _anvil(at: Vector3,scale_factor: float) -> void:
    _box(at+Vector3(0,.055,0)*scale_factor,Vector3(.90,.11,.41)*scale_factor,WROUGHT)
    _box(at+Vector3(0,.17,0)*scale_factor,Vector3(.54,.20,.31)*scale_factor,WROUGHT)
    _box(at+Vector3(-.03,.31,0)*scale_factor,Vector3(.72,.13,.43)*scale_factor,Color("8b98a2"))
    var outline := PackedVector2Array([Vector2(at.x+.21*scale_factor,at.y+.24*scale_factor),
        Vector2(at.x+.64*scale_factor,at.y+.30*scale_factor),Vector2(at.x+.24*scale_factor,at.y+.39*scale_factor)])
    _front_panel(outline,at.z+.15*scale_factor,.27*scale_factor,Color("8b98a2"))

func _potion(at: Vector3) -> void:
    var p := Vector2(at.x,at.y)
    var body := PackedVector2Array([p+Vector2(-.18,-.40),p+Vector2(.17,-.40),p+Vector2(.35,-.19),
        p+Vector2(.33,-.03),p+Vector2(.11,.19),p+Vector2(.11,.29),
        p+Vector2(-.11,.29),p+Vector2(-.11,.19),p+Vector2(-.33,-.03),p+Vector2(-.35,-.18)])
    _front_panel(body,at.z,.09,Color("c9ddac"))
    var liquor := PackedVector2Array([p+Vector2(-.13,-.34),p+Vector2(.13,-.34),p+Vector2(.273,-.18),
        p+Vector2(.25,-.11),p+Vector2(-.25,-.10),p+Vector2(-.271,-.19)])
    _front_panel(liquor,at.z+.037,.026,Color("b478bd"))
    _box(at+Vector3(0,.30,.045),Vector3(.27,.12,.071),Color("bd8d59"))
    _box(at+Vector3(-.15,-.065,.049),Vector3(.059,.14,.016),Color("eef1ca"))

func _greenhouse() -> void:
    var back := -2.82
    var front := -.49
    var left := 1.11
    var right := 3.93
    var y := 2.38
    var muntin := Color("4a6a55")
    _box(Vector3((left+right)*.5,.40,(front+back)*.5),Vector3(right-left,.14,front-back),LIMESTONE)
    for i in 4:
        var dx := (right-left)/4
        var x := left+dx*i
        _quad(Vector3(x,.52,front),Vector3(x+dx,.52,front),Vector3(x+dx,y,front),Vector3(x,y,front),
            AQUA.lightened(.061*(i%3)))
        _box(Vector3(x,1.45,front+.03),Vector3(.095,1.98,.11),muntin)
        for side: float in [-1.0,1.0]:
            var top := y+.66
            var mid := (front+back)*.5
            var end_z := front if side>0.0 else back
            _up_quad(Vector3(x,top,mid),Vector3(x+dx,top,mid),Vector3(x+dx,y,end_z),Vector3(x,y,end_z),
                AQUA.darkened(.06*(i%3)))
            beam(Vector3(x,top,mid),Vector3(x,y,end_z),.072,.072,muntin)
    _box(Vector3(right,1.46,front+.01),Vector3(.14,1.97,.14),muntin)
    for i in 3:
        var start := back+i*(front-back)/3.0
        var end := back+(i+1)*(front-back)/3.0
        _quad(Vector3(right,.52,end),Vector3(right,.52,start),Vector3(right,y,start),Vector3(right,y,end),AQUA.darkened(.1))
        _box(Vector3(right,1.44,start),Vector3(.11,1.94,.09),muntin)
    for height: float in [.56,1.22,1.87,2.37]:
        _box(Vector3((left+right)*.5,height,front+.032),Vector3(right-left+.15,.081,.087),muntin)
        _box(Vector3(right+.024,height,(back+front)*.5),Vector3(.097,.081,front-back+.15),muntin)
    _box(Vector3((left+right)*.5,y+.66,(front+back)*.5),Vector3(right-left+.15,.10,.12),muntin)

func _flower_box(at: Vector3,width: float,petal: Color) -> void:
    _box(at,Vector3(width,.203,.34),EDGE_WOOD)
    _box(at+Vector3.UP*.11,Vector3(width+.065,.074,.41),WOOD)
    var count := maxi(3, roundi(width/.22))
    for i in count:
        var q := at+Vector3(width*((i+.5)/count-.5),.19+.03*(i%3),.05)
        drum(q,.126,.072,.135,LEAF.lightened(.05*(i%3)),6)
        _box(q+Vector3(-.041,.10,.075),Vector3(.14,.095,.13), LIGHT_LEAF)
        if i%2 == 0:
            drum(q+Vector3(0,.14,.045),.081,.053,.085,petal.lightened(.08*(i%3)),6)

func _crate(at: Vector3,size: float) -> void:
    _box(at,Vector3.ONE*size,EDGE_WOOD.darkened(.11))
    var z := at.z+.51*size
    for sign_x: float in [-1.0,1.0]:
        _box(Vector3(at.x+sign_x*size*.41,at.y,z),Vector3(size*.15,size,size*.08),WOOD)
    beam(Vector3(at.x-size*.34,at.y-size*.38,z),Vector3(at.x+size*.34,at.y+size*.38,z),size*.11,size*.108,WOOD)

func _lamp(at: Vector3) -> void:
    _box(at+Vector3(0,.14,-.065),Vector3(.11,.079,.37),WOOD)
    _box(at,Vector3(.16,.23,.14),GLASS_LIGHT)
    _box(at+Vector3(0,.145,0),Vector3(.22,.074,.20),EDGE_WOOD)
    _box(at+Vector3(0,-.14,0),Vector3(.22,.069,.20),WOOD)
