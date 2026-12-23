extends Node3D
## Cartoon town meshes are generated in one flat-shaded, vertex-coloured surface.
const CREAM := Color("ead2a2")
const TIMBER := Color("795033")
const DARK := Color("503329")
const GLASS := Color("399be4")
const FOUNDATION := Color("788589")
const TILE_COLORS := [Color("ed4930"), Color("ff5632"), Color("fc4f2f"), Color("cc694b"), Color("5b83a5"), Color("648f82"), Color("777e87")]
var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()

func _ready() -> void:
    var xs := [-18.0, -32.0, -40.0, -53.0, -58.5]
    var zs := [-57.0, -51.5, -46.0, -40.5, -35.0, -25.0, -19.5, -14.0, -8.5, 8.5, 14.0, 19.5, 25.0, 35.0, 40.5, 46.0, 51.5, 57.0]
    for xi in range(xs.size()):
        for zi in range(zs.size()):
            var seed := xi * 31 + zi * 17
            var center := Vector3(xs[xi], 0, zs[zi])
            if xi == 3 and (zi == 3 or zi == 14):
                _landmark(center, zi == 14)
            else:
                var w := 3.7 + 0.25 * float(seed % 3)
                var d := 3.65 + 0.22 * float((seed / 3) % 3)
                var wall_h := 3.35 + 0.28 * float(seed % 4)
                var roof_h := 1.65 + 0.18 * float((seed / 7) % 4)
                var roof: Color = TILE_COLORS[(seed * 7) % 4 if seed % 5 > 0 else 4 + seed % 3]
                _house(center, w, d, wall_h, roof_h, roof, seed)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = norms
    arrays[Mesh.ARRAY_COLOR] = cols
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    verts.clear()
    norms.clear()
    cols.clear()
    var mat := ShaderMaterial.new()
    mat.shader = preload("res://scripts/march_toon.gdshader")
    mesh.surface_set_material(0, mat)
    var instance := MeshInstance3D.new()
    instance.name = "BoroughMesh"
    instance.mesh = mesh
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    add_child(instance)

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
    var n := (b - a).cross(c - a).normalized()
    if n.length_squared() < 0.5: return
    verts.append(a)
    verts.append(c)
    verts.append(b)
    for i in 3:
        norms.append(n)
        cols.append(color)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
    _tri(a, b, c, color)
    _tri(a, c, d, color)

func _box(p: Vector3, size: Vector3, color: Color) -> void:
    var a := p - size * 0.5
    var b := p + size * 0.5
    _quad(Vector3(a.x,a.y,b.z), Vector3(b.x,a.y,b.z), Vector3(b.x,b.y,b.z), Vector3(a.x,b.y,b.z), color)
    _quad(Vector3(b.x,a.y,a.z), Vector3(a.x,a.y,a.z), Vector3(a.x,b.y,a.z), Vector3(b.x,b.y,a.z), color.darkened(0.08))
    _quad(Vector3(b.x,a.y,b.z), Vector3(b.x,a.y,a.z), Vector3(b.x,b.y,a.z), Vector3(b.x,b.y,b.z), color.darkened(0.03))
    _quad(Vector3(a.x,a.y,a.z), Vector3(a.x,a.y,b.z), Vector3(a.x,b.y,b.z), Vector3(a.x,b.y,a.z), color.darkened(0.12))
    _quad(Vector3(a.x,b.y,b.z), Vector3(b.x,b.y,b.z), Vector3(b.x,b.y,a.z), Vector3(a.x,b.y,a.z), color.lightened(0.05))
    _quad(Vector3(a.x,a.y,a.z), Vector3(b.x,a.y,a.z), Vector3(b.x,a.y,b.z), Vector3(a.x,a.y,b.z), color.darkened(0.15))

func _house(p: Vector3, w: float, d: float, wall_h: float, roof_h: float, roof: Color, seed: int) -> void:
    var wall := CREAM.lerp(Color("fff1c9"), 0.12 * float(seed % 3))
    _box(p + Vector3(0,0.23,0), Vector3(w,0.46,d), FOUNDATION)
    _box(p + Vector3(0,(wall_h+0.46)*0.5,0), Vector3(w,wall_h-0.46,d), wall)
    var trading := absf(p.z) == 8.5 and p.x >= -40.0
    var eaves := p + Vector3.UP * wall_h
    var windows_y := (wall_h + 2.15) * 0.5
    for side: float in [-1.0, 1.0]:
        var front := p + Vector3.RIGHT * (side * w * 0.5)
        var gable := p + Vector3.BACK * (side * d * 0.5)
        for y: float in [0.55, 2.15, wall_h - 0.10]:
            _box(front + Vector3(side * 0.03,y,0), Vector3(0.10,0.15,d+0.12), TIMBER)
            _box(gable + Vector3(0,y,side * 0.03), Vector3(w+0.12,0.15,0.10), TIMBER)
        for edge: float in [-1.0, 1.0]:
            _box(front + Vector3(side*0.04,(wall_h+0.5)*0.5,d*0.46*edge),Vector3(0.11,wall_h-0.5,0.12),TIMBER)
            _box(gable + Vector3(w*0.46*edge,(wall_h+0.5)*0.5,side*0.04),Vector3(0.12,wall_h-0.5,0.11),TIMBER)
            _window_x(front + Vector3(side*0.10,windows_y,d*0.24*edge),side)
            _window_z(gable + Vector3(w*0.24*edge,windows_y,side*0.10),side)
        _box(gable + Vector3(0,(wall_h+0.5)*0.5,side*0.04),Vector3(0.13,wall_h-0.5,0.11),TIMBER)
        _box(front + Vector3(side*0.04,(wall_h+0.5)*0.5,0),Vector3(0.11,wall_h-0.5,0.13),TIMBER)
        var door_z := d*0.24*side
        _door(front - Vector3.BACK*door_z, side, trading or seed%4 == 0)
        var sill := front + Vector3(side*0.10,1.28,door_z)
        _window_x(sill,side)
        if trading or (seed + int(side)) % 4 == 0:
            _flowers(sill + Vector3(side*0.17,-0.5,0), seed)
        if trading and side*p.z<0:
            _stall(gable,side,seed)
        elif absf(p.z) in [25.0,35.0] and side * (30.0*signf(p.z)-p.z) > 0 and seed%2 == 0:
            # A shallow shop window keeps both sidewalks clear on the narrower cross streets.
            _awning(gable,side,seed,.88)
            for x: float in [-.78,.0,.78]:
                _window_z(gable+Vector3(x,1.32,side*.10),side)
            _box(gable+Vector3(0,.83,side*.22),Vector3(2.52,.15,.45),TIMBER)
        else:
            _window_z(gable+Vector3(w*0.23,1.30,side*.10),side)
    _roof(eaves,w,d,roof_h,roof,wall)
    if seed % 3 != 0:
        var flue := eaves + Vector3(-w*.22,roof_h*.69,-d*.18)
        _box(flue,Vector3(.48,1.4,.48),Color("b86e54"))
        _box(flue+Vector3.UP*.62,Vector3(.61,.20,.61),DARK)
        _box(flue+Vector3.UP*.72,Vector3(.38,.04,.38),Color("332331"))

func _door(base: Vector3, side: float, arched: bool) -> void:
    var out := Vector3.RIGHT*side
    var door := base+Vector3.UP*1.065
    _box(door+out*.09,Vector3(.20,1.43,1.02),DARK)
    _box(door+out*.19,Vector3(.06,1.36,.79),Color("ae642f"))
    if arched:
        var center := base + Vector3.UP*1.68
        for i in 8:
            var a := PI * i/8.0
            var b := PI * (i+1)/8.0
            var u := Vector3(0,sin(a),cos(a)*side)
            var v := Vector3(0,sin(b),cos(b)*side)
            var face := center+out*.23
            _quad(center+u*.51,face+u*.51,face+v*.51,center+v*.51,TIMBER)
            _quad(face+u*.39,face+v*.39,face+v*.51,face+u*.51,DARK)
            _tri(face,face+v*.39,face+u*.39,Color("ae642f"))
    _box(door+out*.24+Vector3.BACK*(.235*side),Vector3(.09,.12,.12),Color("ffbb17"))
    _box(base + out*.29 + Vector3.UP*.18, Vector3(.62,.36,1.17), FOUNDATION)
    _box(base + out*.65 + Vector3.UP*.09, Vector3(.34,.18,1.28), CREAM)

# Fine details on the street side, outside the doorway footprint.
func _flowers(base: Vector3, seed: int) -> void:
    _box(base, Vector3(.32,.23,1.12),Color("9b4b2a"))
    _box(base+Vector3.UP*.1,Vector3(.36,.10,1.18),Color("d98343"))
    for i in 3:
        var bush := base + Vector3(0, .18 + .05 * ((seed+i)%2), (i-1)*.335)
        _box(bush,Vector3(.39,.24,.36),Color("72b334") if i==1 else Color("50932e"))
        _box(bush+Vector3.UP*.13,Vector3(.17,.14,.16),Color("ffcf36") if seed%2 else Color("ff634f"))

func _awning(p: Vector3, side: float, seed: int, depth: float) -> void:
    var out := Vector3.BACK * side
    var across := Vector3.RIGHT * side
    var dye: Color = [Color("ed4834"),Color("259e97"),Color("e78b26")][seed%3]
    var valance := p + out*depth + Vector3.UP*1.90
    for i in 7:
        var tint := dye if i%2 == 0 else Color("fff0c3")
        var lip := valance + across*((i-3)*.41)
        var left := lip - across*.205
        var right := lip + across*.205
        var rise := Vector3.UP*.46 - out*depth
        _quad(left,right,right+rise,left+rise,tint)
        _quad(left-Vector3.UP*.13,right-Vector3.UP*.13,right,left,tint)
        _tri(left-Vector3.UP*.13,lip-Vector3.UP*.23,right-Vector3.UP*.13,tint)

# The stall faces the street. Keep its posts inside the frontage and off the lane.
func _stall(p: Vector3, side: float, seed: int) -> void:
    var out := Vector3.BACK * side
    _awning(p, side, seed, 1.49)
    _box(p+out*.13+Vector3.UP*1.30,Vector3(2.55,1.21,.13),DARK)
    for x: float in [-1.28,1.28]:
        _box(p+Vector3(x,.96,side*1.34),Vector3(.11,1.92,.11),TIMBER)
    var counter := p+out*1.05
    _box(counter+Vector3.UP*.34,Vector3(2.44,.68,.65),TIMBER)
    _box(counter+Vector3.UP*.70,Vector3(2.57,.11,.77),Color("dc9052"))
    for i in 3:
        var bin := counter + Vector3((i-1)*.78,.82,0)
        _box(bin,Vector3(.72,.15,.57),Color("9e542c"))
        var fruit: Color = [Color("fd5434"),Color("ffbd2b"),Color("9acc3d")][(i+seed)%3]
        for j in 3:
            _box(bin+Vector3((j-1)*.209,.13+.06*(j%2),0),Vector3(.19,.19,.40),fruit)

# Use one stepped profile for the tile lips, the verge and the gable infill.
# Each slope has five broad tiles across and three overlapping courses down.
func _roof(p: Vector3, w: float, d: float, h: float, tile: Color, plaster: Color) -> void:
    var half := w*.5 + .28
    var depth := d*.5 + .25
    var lift := Vector3.UP*.098
    _box(p+Vector3.UP*(h+.092),Vector3(.32,.26,depth*2+.16),tile.lightened(.045))
    for side: float in [-1,1]:
        var along := Vector3.BACK*side
        var slope := Vector3.RIGHT*half*side
        _box(p+slope-Vector3.UP*.07,Vector3(.13,.18,2*depth),DARK)
        _box(p+Vector3.UP*(h*.42)+along*(depth-.105),Vector3(.14,h*.84,.14),TIMBER)
        _box(p+along*(depth-.105),Vector3(w+.22,.14,.14),TIMBER)
        for row in 3:
            var t := row/3.0
            var end := (row+1)/3.0
            var top := p + slope*t + Vector3.UP*h*(1.0-pow(t,.78))
            var low := p + slope*end + Vector3.UP*h*(1.0-pow(end,.78))
            for edge: float in [-1,1]:
                var g := along*edge*(depth-.15)
                var a := top+g
                var b := low+g
                var c := p+slope*end+g
                var e := p+slope*t+g
                if edge > 0:
                    _quad(e,c,b,a,plaster)
                    _quad(a,b,b+lift,a+lift,tile.darkened(.25))
                else:
                    _quad(a,b,c,e,plaster)
                    _quad(a+lift,b+lift,b,a,tile.darkened(.25))
            for col in 5:
                var z := along*depth*(col*.4-1.0)
                var span := along*depth*.4
                var a := top + z
                var b := low + z
                var edge_tint := tile.darkened(.24)
                var tint := tile.lightened(.027*((col+row)%2))
                _quad(a+span,b+span,b,a,edge_tint)
                var inset := along*.022
                _quad(a+span-inset+lift*.28,b+span-inset+lift,b+inset+lift,a+inset+lift*.28,tint)
                _quad(b,b+lift,b+lift+span,b+span,edge_tint)

func _window_x(pos: Vector3, side := 1.0) -> void:
    _box(pos, Vector3(0.12,0.84,0.72), DARK)
    _box(pos+Vector3(side*0.07,0,0), Vector3(0.04,0.65,0.53), GLASS)
    _box(pos+Vector3(side*0.10,0,0), Vector3(0.04,0.68,0.06), TIMBER)
    _box(pos+Vector3(side*0.10,0,0), Vector3(0.04,0.06,0.56), TIMBER)

func _window_z(pos: Vector3, side := 1.0) -> void:
    _box(pos, Vector3(0.72,0.84,0.12), DARK)
    _box(pos+Vector3(0,0,side*0.07), Vector3(0.53,0.65,0.04), GLASS)
    _box(pos+Vector3(0,0,side*0.10), Vector3(0.06,0.68,0.04), TIMBER)
    _box(pos+Vector3(0,0,side*0.10), Vector3(0.56,0.06,0.04), TIMBER)

func _landmark(p: Vector3, windmill: bool) -> void:
    _box(p+Vector3(0,4.9,0), Vector3(3.5,9.8,3.5), CREAM)
    for y in [0.5,3.2,6.2,9.4]:
        _box(p+Vector3(1.79,y,0), Vector3(0.12,0.18,3.6), TIMBER)
        _box(p+Vector3(0,y,1.79), Vector3(3.6,0.18,0.12), TIMBER)
    for y in [3.9,7.0]:
        _window_x(p+Vector3(1.83,y,0))
        _window_z(p+Vector3(0,y,1.83))
    _box(p+Vector3(0,10.1,0), Vector3(4.0,0.6,4.0), Color("b75c42"))
    _box(p+Vector3(0,10.8,0), Vector3(3.1,0.9,3.1), Color("c65b3f"))
    _box(p+Vector3(0,11.45,0), Vector3(2.0,0.5,2.0), Color("d16e49"))
    if windmill:
        var hub := p+Vector3(1.92,8.0,0)
        _box(hub,Vector3(0.34,0.55,0.55),DARK)
        for s in [-1.0,1.0]:
            _box(hub+Vector3(0.04,s*1.2,0),Vector3(0.13,2.1,0.17),TIMBER)
            _box(hub+Vector3(0.09,s*1.45,0.28),Vector3(0.08,1.35,0.65),Color("e6c7a3"))
            _box(hub+Vector3(0.04,0,s*1.2),Vector3(0.13,0.17,2.1),TIMBER)
            _box(hub+Vector3(0.09,0.28,s*1.45),Vector3(0.08,0.65,1.35),Color("e6c7a3"))
    else:
        _box(p+Vector3(0,12.5,0),Vector3(0.25,1.8,0.25),TIMBER)
        _box(p+Vector3(0.55,13.15,0),Vector3(1.0,0.45,0.08),Color("d99551"))


