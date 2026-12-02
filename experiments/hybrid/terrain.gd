extends Node3D

const WATER: Shader = preload("res://experiments/hybrid/water.gdshader")
const UNIT: float = 0.01
const LAWN: Color = Color("627a48")
const DIRT: Color = Color("968158")
const STONE: Color = Color("777f7e")
const WOOD: Color = Color("6c5240")
const LEAVES: Array[Color] = [Color("596d3c"), Color("748849"), Color("8a914d"), Color("9c8b4b")]

var layout: ForestGround3D
var surface: SurfaceTool = SurfaceTool.new()
var random: RandomNumberGenerator = RandomNumberGenerator.new()

func build(map_layout: ForestGround3D) -> void:
    layout = map_layout
    random.seed = 71244
    var paint: StandardMaterial3D = StandardMaterial3D.new()
    paint.vertex_color_use_as_albedo = true
    paint.vertex_color_is_srgb = true
    paint.roughness = 1.0
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    _banks()
    _add_geometry("Banks",paint,false)
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    _bridge()
    _ford()
    _dwellings()
    _scatter()
    _add_geometry("CrossingsAndProps",paint,true)

    var river: MeshInstance3D = MeshInstance3D.new()
    river.name = "River"
    var water_plane: PlaneMesh = PlaneMesh.new()
    water_plane.size = Vector2(2.70, 68.0)
    river.mesh = water_plane
    river.position.y = -0.18
    river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var water_material: ShaderMaterial = ShaderMaterial.new()
    water_material.shader = WATER
    river.material_override = water_material
    add_child(river)

func _add_geometry(label: String,paint: StandardMaterial3D,casts: bool) -> void:
    var geometry: MeshInstance3D = MeshInstance3D.new()
    geometry.name = label
    geometry.mesh = surface.commit()
    geometry.material_override = paint
    if not casts:
        geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(geometry)

func _banks() -> void:
    const BORDER: Array[float] = [1.07, 1.26, 1.45, 2.15, 3.6, 5.6, 8.2, 10.6, 13.1, 18.0, 31.0]
    for side: float in [-1.0, 1.0]:
        for row: int in range(-24, 25):
            var z: float = float(row) * 1.4
            for stripe: int in range(BORDER.size() - 1):
                var a: Vector3 = _bank_point(side,BORDER[stripe],z)
                var b: Vector3 = _bank_point(side,BORDER[stripe+1],z)
                var c: Vector3 = _bank_point(side,BORDER[stripe+1],z+1.4)
                var d: Vector3 = _bank_point(side,BORDER[stripe],z+1.4)
                if side < 0.0:
                    _bank_face(d,c,b)
                    _bank_face(d,b,a)
                else:
                    _bank_face(a,b,c)
                    _bank_face(a,c,d)
    _track([Vector2(-8.9,1.73),Vector2(-6.7,1.44),Vector2(-4.8,0.94),Vector2(-3.05,0.85),Vector2(-1.31,0.96)],1.22)
    _track([Vector2(1.31,0.96),Vector2(2.78,1.01),Vector2(4.24,0.77),Vector2(6.03,0.20),Vector2(9.05,-0.65)],1.22)
    _track([Vector2(-6.70,-3.91),Vector2(-4.80,-3.66),Vector2(-2.80,-3.15),Vector2(-1.28,-3.25)],0.75)
    _track([Vector2(1.28,-3.25),Vector2(2.75,-3.31),Vector2(4.38,-3.64),Vector2(6.38,-4.39)],0.75)
    _track([Vector2(4.24,0.77),Vector2(5.14,-0.43),Vector2(6.25,-1.82),Vector2(6.65,-3.42)],0.63)

func _bank_face(a: Vector3, b: Vector3, c: Vector3) -> void:
    var normal: Vector3 = (c-a).cross(b-a).normalized()
    for point: Vector3 in [a,b,c]:
        var meadow: float = (sin(point.x * 1.33 + point.z * 0.71) + cos(point.z * 1.26)) * 0.19 + 0.49
        var meadow_hue: Color = LAWN.lerp(Color("87945c"), meadow)
        var coast: float = 1.0 - smoothstep(1.18,1.62,absf(point.x))
        surface.set_color(meadow_hue.lerp(Color("867c5f"),coast))
        surface.set_normal(normal)
        surface.add_vertex(point)

func _bank_point(side: float, distance: float, z: float) -> Vector3:
    var coastal: float = clampf((1.60 - distance) * 0.17, 0.0, 0.09)
    var rough: float = sin(z*0.99+distance*0.54)*0.16 * (1.0 if distance < 1.6 else 2.3)
    var height: float = 0.0
    if distance <= 1.07:
        height = -0.35
    elif distance <= 1.26:
        height = -0.11
    elif distance > 10.0:
        height = minf(0.74,(distance-10.0)*0.075) * (cos(z*0.6)*0.36+0.66)
    return Vector3(side * (distance + rough - coastal),height,z)

func _track(points: Array, width: float) -> void:
    for index: int in range(points.size()-1):
        var a: Vector2 = points[index]
        var b: Vector2 = points[index+1]
        var ya: float = width * (0.49 + sin(float(index) * 2.8) * 0.08)
        var yb: float = width * (0.49 + sin(float(index+1) * 2.8) * 0.08)
        _quad(Vector3(a.x,0.012,a.y-ya),Vector3(b.x,0.012,b.y-yb),
            Vector3(b.x,0.012,b.y+yb),Vector3(a.x,0.012,a.y+ya),_tint(DIRT,0.033))

func _bridge() -> void:
    for z: float in [0.10,1.82]:
        # Stone edges follow the surface and leave the whole tactical corridor open.
        for index: int in 14:
            var x: float = -1.53 + float(index) * 0.235
            _box(Vector3(x,0.13,z),Vector3(0.228,0.87,0.15),_tint(STONE.darkened(0.13),0.08))
            _box(Vector3(x,0.641,z),Vector3(0.225,0.103,0.205),_tint(STONE.lightened(0.09),0.07))
    for row: int in 5:
        for column: int in 10:
            var x: float = (float(column)-4.5)*0.31
            var z: float = 0.31 + float(row)*0.325
            _box(Vector3(x,0.509,z),Vector3(0.304,0.10,0.319),_tint(STONE.lightened(0.18),0.10))
    _bridge_ramp(-1.0)
    _bridge_ramp(1.0)
    for x: float in [-1.47,1.47]:
        for z: float in [0.10,1.82]:
            _box(Vector3(x,0.585,z),Vector3(0.22,0.34,0.23),STONE.darkened(0.06))
            _box(Vector3(x,0.76,z),Vector3(0.27,0.075,0.28),STONE.lightened(0.14))

func _bridge_ramp(side: float) -> void:
    for step: int in 5:
        var a: float = (1.43+float(step)*0.19)*side
        var b: float = (1.43+float(step+1)*0.19)*side
        var left: float = minf(a,b)
        var right: float = maxf(a,b)
        var h_left: float = layout.height_at(Vector2(left/UNIT,96))
        var h_right: float = layout.height_at(Vector2(right/UNIT,96))
        _quad(Vector3(left,h_left,0.27),Vector3(right,h_right,0.27),
            Vector3(right,h_right,1.65),Vector3(left,h_left,1.65),_tint(STONE.lightened(0.14),0.05))
        var edge: Color = STONE.darkened(0.13)
        _quad(Vector3(left,0,0.27),Vector3(right,0,0.27),Vector3(right,h_right,0.27),Vector3(left,h_left,0.27),edge)
        _quad(Vector3(right,0,1.65),Vector3(left,0,1.65),Vector3(left,h_left,1.65),Vector3(right,h_right,1.65),edge)

func _ford() -> void:
    _box(Vector3(0.0,-0.13,-3.25),Vector3(2.78,0.21,0.76),Color("817d64"))
    for row: int in 3:
        for column: int in 9:
            var x: float = (float(column)-4.0)*0.32 + random.randf_range(-0.048,0.048)
            var z: float = -3.52 + float(row)*0.27 + random.randf_range(-0.05,0.05)
            _rock(Vector3(x,-0.047,z),Vector3(random.randf_range(0.15,0.23),0.09,0.14),_tint(Color("8f9480"),0.09))
    for x: float in [-1.42,1.42]:
        for z: float in [-3.69,-2.81]:
            _rock(Vector3(x,-0.02,z),Vector3(0.19,0.19,0.14),STONE)

func _scatter() -> void:
    for point: Vector2 in ForestGround3D.TREES:
        _tree(point*UNIT,random.randf_range(0.78,1.23),random.randi_range(0,LEAVES.size()-1))
    for point: Vector2 in ForestGround3D.ROCKS:
        _rock(Vector3(point.x*UNIT,0.01,point.y*UNIT),Vector3(0.27,0.34,0.22),_tint(STONE,0.10))
    for index: int in 830:
        var x: float = random.randf_range(-13.0,13.0)
        var z: float = random.randf_range(-8.6,8.6)
        if absf(x) < 1.52 or absf(z-1.1) < 0.81 and absf(x) < 8.8 or absf(z+3.32)<0.55 and absf(x)<6.8:
            continue
        if sin(x*3.1 + z*1.5)+cos(z*2.4-x*0.4)< -0.2:
            continue
        var hue: Color = _tint(Color("a0a55e"),0.12)
        for blade: int in 3:
            var b: Vector3 = Vector3(x+random.randf_range(-0.10,0.1),0.017,z+random.randf_range(-0.12,0.12))
            var a: Vector3 = b + Vector3(0.024,0,0.009)
            var end: Vector3 = b + Vector3(random.randf_range(-0.054,0.061),random.randf_range(0.05,0.15),0.015)
            _tri(b,end,a,hue)
            _tri(a,end,b,hue)

func _dwellings() -> void:
    _house(Vector2(-7.65,-4.20),Color("96725d"),Color("466d73"))
    _house(Vector2(7.90,-2.15),Color("a48165"),Color("98604b"))
    _house(Vector2(6.65,-4.05),Color("a58a6b"),Color("6d6c51"))
    _box(Vector3(5.11,0.23,-4.10),Vector3(0.53,0.46,0.35),STONE.darkened(0.19))
    _box(Vector3(5.11,0.50,-4.17),Vector3(0.35,0.18,0.24),STONE.darkened(0.11))
    for point: Vector2 in [Vector2(-6.49,-4.16),Vector2(-5.92,3.69),Vector2(7.55,-3.65),Vector2(6.20,-3.10),Vector2(-7.20,-3.10)]:
        _box(Vector3(point.x,0.11,point.y),Vector3(0.29,0.22,0.23),_tint(WOOD.lightened(0.14),0.11))
        _box(Vector3(point.x,0.226,point.y),Vector3(0.30,0.035,0.24),WOOD.lightened(0.24))
    _gable(Vector3(-7.0,0.03,3.50),Vector2(1.13,0.76),0.74,Color("b38b56"),Color("a9804b"))
    for x: float in [-7.55,-6.45]:
        for z: float in [3.10,3.90]:
            _box(Vector3(x,0.24,z),Vector3(0.045,0.48,0.045),WOOD)
    for i: int in 11:
        var x: float = 3.93 + float(i)*0.30
        _box(Vector3(x,0.25,-4.80),Vector3(0.095,0.5,0.11),_tint(WOOD,0.18))
    for y: float in [0.17,0.37]:
        _box(Vector3(5.44,y,-4.80),Vector3(3.08,0.07,0.09),WOOD.lightened(0.17))
    for x: float in [7.04,7.56]:
        for z: float in [3.20,3.60]:
            _box(Vector3(x,0.55,z),Vector3(0.075,1.1,0.075),WOOD)
    _box(Vector3(7.30,0.83,3.40),Vector3(0.70,0.26,0.58),WOOD.lightened(0.20))
    _gable(Vector3(7.30,1.13,3.40),Vector2(0.83,0.76),0.34,Color("8d674e"),WOOD)

func _house(point: Vector2, plaster: Color, roof: Color) -> void:
    _box(Vector3(point.x,0.08,point.y),Vector3(1.51,0.16,0.91),STONE.darkened(0.12))
    _box(Vector3(point.x,0.43,point.y),Vector3(1.43,0.72,0.83),plaster)
    _gable(Vector3(point.x,0.79,point.y),Vector2(1.67,1.04),0.61,roof,plaster)
    _box(Vector3(point.x,1.395,point.y),Vector3(0.09,0.055,1.11),roof.darkened(0.13))
    _box(Vector3(point.x-0.08,0.26,point.y+0.421),Vector3(0.21,0.51,0.025),WOOD.darkened(0.26))
    for x: float in [-0.51,0.46]:
        _box(Vector3(point.x+x,0.48,point.y+0.423),Vector3(0.18,0.20,0.028),WOOD.darkened(0.30))
        _box(Vector3(point.x+x,0.36,point.y+0.43),Vector3(0.24,0.035,0.05),WOOD)
    _box(Vector3(point.x+0.49,1.21,point.y-0.22),Vector3(0.17,0.55,0.19),plaster.darkened(0.22))
    _box(Vector3(point.x+0.49,1.50,point.y-0.22),Vector3(0.22,0.07,0.24),STONE.darkened(0.14))

func _gable(p: Vector3, size: Vector2, h: float, roof: Color, side: Color) -> void:
    var half: Vector2 = size*0.5
    var a: Vector3 = p+Vector3(-half.x,0,-half.y)
    var b: Vector3 = p+Vector3(half.x,0,-half.y)
    var c: Vector3 = p+Vector3(half.x,0,half.y)
    var d: Vector3 = p+Vector3(-half.x,0,half.y)
    var low_ridge: Vector3 = p+Vector3(0,h,-half.y)
    var high_ridge: Vector3 = p+Vector3(0,h,half.y)
    _quad(a,low_ridge,high_ridge,d,roof)
    _quad(low_ridge,b,c,high_ridge,roof.darkened(0.14))
    _tri(a,b,low_ridge,side)
    _tri(d,high_ridge,c,side.darkened(0.08))

func _tree(point: Vector2, scale_factor: float, palette: int) -> void:
    var p: Vector3 = Vector3(point.x,0.0,point.y)
    var color: Color = LEAVES[palette]
    var trunk_width: float = 0.15 * scale_factor
    _box(p + Vector3.UP*0.37*scale_factor,Vector3(trunk_width,0.77*scale_factor,trunk_width),WOOD)
    _rock(p+Vector3(-0.10,0.49,0)*scale_factor,Vector3(0.51,0.72,0.44)*scale_factor,color)
    _rock(p+Vector3(0.24,0.66,0.03)*scale_factor,Vector3(0.37,0.56,0.38)*scale_factor,color.darkened(0.09))
    _rock(p+Vector3(-0.12,0.90,-0.07)*scale_factor,Vector3(0.36,0.62,0.31)*scale_factor,color.lightened(0.09))

func _rock(point: Vector3, size: Vector3, base: Color) -> void:
    var lower: PackedVector3Array
    var upper: PackedVector3Array
    var yaw: float = random.randf_range(0.0,TAU)
    for k: int in 6:
        var angle: float = yaw + TAU * float(k)/6.0
        var next: float = angle + 0.24
        lower.append(point + Vector3(cos(angle)*size.x,0.0,sin(angle)*size.z) * random.randf_range(0.79,1.12))
        upper.append(point + Vector3(cos(next)*size.x*0.72,size.y*0.67,sin(next)*size.z*0.70) * random.randf_range(0.83,1.10))
    var crest: Vector3 = point + Vector3(-0.23*size.x,size.y,-0.14*size.z)
    for k: int in 6:
        var next: int = (k+1)%6
        var facet: Color = _tint(base,0.14)
        _tri(lower[next],upper[k],lower[k],facet.darkened(0.11))
        _tri(lower[next],upper[next],upper[k],facet)
        _tri(upper[next],crest,upper[k],facet.lightened(0.08))

func _box(center: Vector3, size: Vector3, color: Color) -> void:
    var h: Vector3 = size * 0.5
    var a: Vector3 = center + Vector3(-h.x,-h.y,-h.z)
    var b: Vector3 = center + Vector3(h.x,-h.y,-h.z)
    var c: Vector3 = center + Vector3(h.x,-h.y,h.z)
    var d: Vector3 = center + Vector3(-h.x,-h.y,h.z)
    var up: Vector3 = Vector3.UP * size.y
    _quad(a+up,b+up,c+up,d+up,color)
    _quad(a,b,b+up,a+up,color.darkened(0.09))
    _quad(b,c,c+up,b+up,color.darkened(0.13))
    _quad(c,d,d+up,c+up,color.darkened(0.06))
    _quad(d,a,a+up,d+up,color.darkened(0.18))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
    _tri(a,b,c,color)
    _tri(a,c,d,color)

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
    var normal: Vector3 = (c-a).cross(b-a).normalized()
    for point: Vector3 in [a,b,c]:
        surface.set_normal(normal)
        surface.set_color(color)
        surface.add_vertex(point)

func _tint(color: Color, amount: float) -> Color:
    var jitter: float = random.randf_range(-amount,amount)
    return color.lightened(jitter) if jitter > 0.0 else color.darkened(-jitter)