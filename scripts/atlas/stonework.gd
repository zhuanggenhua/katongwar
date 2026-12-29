extends "res://scripts/march_borough.gd"
## Shared masonry and carpentry for the regional scale and the street scale.
const STONE := Color("ead7bb")
const RIM := Color("fff0cf")
const GOLD := Color("ffbd26")
const BLUE := Color("226a9c")
const TILE := Color("cf5137")

func _ready() -> void:
    pass

func finish() -> MeshInstance3D:
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = norms
    arrays[Mesh.ARRAY_COLOR] = cols
    var surface := ArrayMesh.new()
    surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mat := ShaderMaterial.new()
    mat.shader = preload("res://scripts/march_toon.gdshader")
    surface.surface_set_material(0, mat)
    var model := MeshInstance3D.new()
    model.mesh = surface
    add_child(model)
    verts.clear()
    norms.clear()
    cols.clear()
    return model

func radial(a: float) -> Vector3:
    return Vector3(sin(a), 0, cos(a))

func drum(base: Vector3, r: float, top: float, h: float, dye: Color, sides := 12) -> void:
    var cap := base + Vector3.UP*h
    for i in sides:
        var a := radial(TAU*i/sides)
        var b := radial(TAU*(i+1)/sides)
        _quad(base+a*r,base+b*r,cap+b*top,cap+a*top,dye)
        _tri(cap,cap+a*top,cap+b*top,dye)

func beam(a: Vector3, b: Vector3, w: float, h: float, color: Color) -> void:
    var along := (b-a).normalized()
    var n := along.cross(Vector3.UP if absf(along.y)<0.99 else Vector3.BACK).normalized()
    var begin := verts.size()
    _box(Vector3.ZERO, Vector3(w,h,a.distance_to(b)),color)
    var rot := Basis(n,n.cross(along),-along)
    for i in range(begin,verts.size()):
        verts[i] = (a+b)*.5 + rot*verts[i]
        norms[i] = rot*norms[i]

func flag(p: Vector3, size: float, color: Color) -> void:
    drum(p,.034*size,.032*size,size*1.3,TIMBER,6)
    drum(p+Vector3.UP*1.28*size,.11*size,.045*size,.13*size,GOLD,6)
    for i in 5:
        var u := float(i)/5
        var v := u+.2
        var a := p + Vector3(u,1.20+sin(u*6)*.09,u*.32)*size
        var b := p + Vector3(v,1.20+sin(v*6)*.09,v*.32)*size
        var drop := Vector3.DOWN*.5*size
        _quad(a+drop,b+drop,b,a,color)
        _quad(a+drop,b+drop,b+drop*.89,a+drop*.89,GOLD)

func turret(p: Vector3, r: float, high: float, color: Color, banner := false) -> void:
    drum(p,r,r,high,STONE)
    drum(p,r*1.12,r*1.07,r*.4,Color("bbb2aa"))
    var t := p+Vector3.UP*high
    drum(t-Vector3.UP*.64*r,r,r*1.13,.25*r,RIM)
    for i in 8:
        var n := radial(TAU*i/8)
        var slit := t + n*r*.976 - Vector3.UP*r*.91
        beam(slit+n*.06*r,slit-n*.08*r,r*.24,r*.5,DARK)
    for j in 3:
        var a := (1.42-j*.43)*r
        var q := t+Vector3.UP*r*(j*.48-.28)
        drum(q,a,a,.09*r,color.darkened(.4))
        drum(q+Vector3.UP*.09*r,a,a-.54*r,.54*r,color.lightened(.035*j))
    drum(t+Vector3.UP*1.2*r,.16*r,.09*r,.27*r,GOLD)
    if banner:
        flag(t+Vector3.UP*1.27*r,r*1.34,Color("c53638"))

func wall(a: Vector3, b: Vector3, h: float) -> void:
    beam(a+Vector3.UP*(h*.5),b+Vector3.UP*(h*.5),h*.38,h,STONE)
    beam(a+Vector3.UP*(h*.9),b+Vector3.UP*(h*.9),h*.47,h*.12,RIM)
    var count := maxi(1,roundi(a.distance_to(b)/(h*.53)))
    for i in count:
        var t := a.lerp(b,(i+.5)/count) + Vector3.UP*h*1.07
        var half := (b-a)*(.29/count)
        beam(t-half,t+half,h*.39,h*.2,RIM)
