extends "res://scripts/march_river.gd"
## 固定草原。网格、下令射线、脚底和贴地投影共用同一份顶点高度。
const FIELD := preload("res://scripts/march_battle.gd").ARENA
const EXTENT := 112
const STRIDE := 2 * EXTENT + 1
const ORIGIN := FIELD.position + FIELD.size * 0.5
# 迎坡和坡脚的少量低草，不沿战区围边。
const TUFTS := [
    Vector2(-13.2,-5.5), Vector2(-12.7,-5.4), Vector2(-11.9,-5.6),
    Vector2(-10.2,7.9), Vector2(-9.7,8.1), Vector2(3.1,-8.6),
    Vector2(4.3,-8.9), Vector2(12.3,6.2), Vector2(12.7,6.1),
    Vector2(22.4,3.5), Vector2(22.8,3.55), Vector2(-23.6,12.1),
]
@export var tuft: Texture2D
@export var blades: Texture2D
@export var foliage: Shader
@export var grove: Array[Texture2D]
@onready var verge: Node3D = $Verge
@onready var skyline: Node3D = $Skyline
var _heights := PackedFloat32Array()

func _ready() -> void:
    _build_sward()
    var groups := placements()
    for texture: Texture2D in groups:
        _batch(texture, groups[texture])
    _groves()

static func _landform(p: Vector2) -> float:
    # 交战面朝镜头缓倾，东侧肩峰和西侧缓坳贯穿整条阵线。
    var sweep := 1.15 * sin(.143 * p.x - .038 * p.y) - 1.47 * tanh(.17 * p.y)
    var shoulder := Vector2((p.x + 14.) / 10., (p.y + 13. - .20 * p.x) / 6.7)
    var bank := Vector2((p.x - 7.) / 14., (p.y - 13. + .28 * p.x) / 5.8)
    var slope := sweep + 3.6 * exp(-shoulder.length_squared()) + 1.9 * exp(-bank.length_squared())
    # 坡后留出低地，使林线间出现下一层草丘和远山。
    var distance := p.length()
    var hills := .5 + 1.6 * sin(.107 * p.x + .077 * p.y) + 1.7 * cos(.18 * p.y - .061 * p.x)
    var ridge := 3.35 + 2.2 * sin(.113 * p.x + .043 * p.y) + 1.7 * cos(.135 * p.y - .057 * p.x)
    ridge += 1.1 * cos(.31 * p.x + .18 * p.y) + .57 * sin(.58 * p.x - .23 * p.y)
    return lerpf(lerpf(slope, hills, smoothstep(17., 33., distance)), ridge, smoothstep(42., 68., distance))

func surface_y(x: float, z: float) -> float:
    # 每格以 (1,0)—(0,1) 为对角线。在命中的三角面内插值，坡顶也与实际网格一致。
    var u := clampf(x - ORIGIN.x + EXTENT, 0., STRIDE - 1.)
    var v := clampf(z - ORIGIN.y + EXTENT, 0., STRIDE - 1.)
    var row := mini(int(u), STRIDE - 2)
    var col := mini(int(v), STRIDE - 2)
    var k := row * STRIDE + col
    u -= row
    v -= col
    var b := _heights[k + STRIDE]
    var c := _heights[k + 1]
    if u + v <= 1.:
        return (1. - u - v) * _heights[k] + u * b + v * c
    return (u + v - 1.) * _heights[k + STRIDE + 1] + (1. - v) * b + (1. - u) * c

func pick(eye: Vector3, ray: Vector3) -> Vector2:
    # 网格的三组边是 x、z、x+z 为整数的直线。逐段检查射线与三角面的
    # 高差，每段内高差线性变化，低角度穿过多重山坡时只返回第一个交点。
    var p := Vector2(eye.x, eye.z)
    var dir := Vector2(ray.x, ray.z)
    var local := p - ORIGIN
    var grid := Vector3(local.x, local.y, local.x + local.y)
    var speed := Vector3(dir.x, dir.y, dir.x + dir.y)
    var next := Vector3.INF
    var step := Vector3.INF
    for axis in 3:
        if absf(speed[axis]) < .000001: continue
        step[axis] = 1. / absf(speed[axis])
        var phase := grid[axis] * signf(speed[axis])
        next[axis] = (floorf(phase) + 1. - phase) * step[axis]
    var t := 0.
    var above := eye.y - surface_y(p.x, p.y)
    while t < 240.:
        var axis := next.min_axis_index()
        var end := minf(next[axis], 240.)
        var at := p + end * dir
        if maxf(absf(at.x - ORIGIN.x), absf(at.y - ORIGIN.y)) > EXTENT: break
        var gap := eye.y + end * ray.y - surface_y(at.x, at.y)
        if gap <= 0. and above > 0.:
            return p + dir * lerpf(t, end, above / (above - gap))
        next[axis] += step[axis]
        t = end
        above = gap
    return Vector2.INF

func _build_sward() -> void:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    _heights.resize(STRIDE * STRIDE)
    var center := _landform(Vector2.ZERO)
    for row in STRIDE:
        for column in STRIDE:
            var p := Vector2(row - EXTENT, column - EXTENT)
            var k := row * STRIDE + column
            _heights[k] = _landform(p) - center
            surface.add_vertex(Vector3(ORIGIN.x + p.x, _heights[k], ORIGIN.y + p.y))
            if column == 0 or row == 0: continue
            surface.add_index(k - STRIDE - 1)
            surface.add_index(k - 1)
            surface.add_index(k - STRIDE)
            surface.add_index(k - STRIDE)
            surface.add_index(k - 1)
            surface.add_index(k)
    surface.generate_normals()
    mesh = surface.commit()

func placements() -> Dictionary:
    var groups := {tuft: [], blades: []}
    for i in TUFTS.size():
        var p: Vector2 = ORIGIN + TUFTS[i]
        groups[tuft if i % 3 else blades].append(Vector3(p.x, .14 + .03 * (i % 3), p.y))
    # 草丛沿背坡的等高线断续分布，阵形之间保持开阔。
    var rng := RandomNumberGenerator.new()
    rng.seed = 2748
    for strip in 34:
        var side := -1. if strip % 3 else 1.
        var center := Vector2(rng.randf_range(-27., 27.), side * rng.randf_range(7.5, 19.))
        for i in 11:
            var off := rng.randfn(0., 1.35)
            var p := center + Vector2(off, rng.randfn(0., .6) + off * .17)
            if absf(p.y) < 6.: continue
            var size := rng.randf_range(.14, .37) * smoothstep(4., 11., absf(p.y))
            groups[tuft if i % 4 else blades].append(Vector3(ORIGIN.x + p.x, size, ORIGIN.y + p.y))
    for fringe: Vector2 in [Vector2(-9., 6.), Vector2(-5., 6.7), Vector2(8.3, 6.8), Vector2(12., 4.5)]:
        for i in 17:
            var p := ORIGIN + fringe + Vector2(rng.randfn(0., 1.3), rng.randfn(0., .52))
            groups[blades if i % 3 == 0 else tuft].append(Vector3(p.x, rng.randf_range(.12, .30), p.y))
    return groups

func _groves() -> void:
    # 离开可行走区之后才出现林地。各小林带独立留白，避免围出竞技场。
    var groups := {}
    for tree in grove: groups[tree] = []
    var rng := RandomNumberGenerator.new()
    rng.seed = 9341
    for copse: Vector3 in [Vector3(-16., -15., 4.7), Vector3(20., -21., 4.2),
            Vector3(-32., -19., 5.), Vector3(-5., -39., 3.35), Vector3(28., -34., 4.),
            Vector3(-39., 9., 4.8), Vector3(-24., 32., 5.), Vector3(21., 29., 5.)]:
        var count := 5 if copse.y > -23. else 28
        for i in count:
            var x := copse.x + rng.randfn(0., 2.8 if count == 6 else 6.5)
            var z := copse.y + rng.randfn(0., 1.55)
            var p := Vector2(x, z) + ORIGIN
            if FIELD.grow(3.).has_point(p): continue
            var height := copse.z * rng.randf_range(.52, 1.18)
            var art := rng.randi_range(0, grove.size() - 1)
            if count == 5: art = (art + i) % grove.size()
            groups[grove[art]].append(Vector3(p.x, height, p.y))
    for art: Texture2D in groups:
        _batch(art, groups[art], true)

func _batch(texture: Texture2D, plants: Array, trees := false) -> void:
    var foot := float(texture.get_image().get_used_rect().end.y - 1) / texture.get_height() - .5
    var mat := ShaderMaterial.new()
    mat.shader = foliage
    mat.set_shader_parameter("art", texture)
    mat.set_shader_parameter("foot_ratio", foot)
    var plane := QuadMesh.new()
    plane.material = mat
    var mm := MultiMesh.new()
    mm.transform_format = MultiMesh.TRANSFORM_3D
    mm.use_custom_data = true
    mm.mesh = plane
    mm.instance_count = plants.size()
    for i in plants.size():
        var p: Vector3 = plants[i]
        var basis := Basis.from_scale(Vector3(p.y * texture.get_width() / texture.get_height(), p.y, 1.))
        var color := Color(.78, .88, .94, float(i % 2)) if trees else Color(1.4, 1.6, 1.25, float(i % 2))
        mm.set_instance_custom_data(i, color)
        var anchor := Vector3(p.x, surface_y(p.x, p.z) + p.y * (foot - (.025 if trees else .0)), p.z)
        mm.set_instance_transform(i, Transform3D(basis, anchor))
    var node := MultiMeshInstance3D.new()
    node.name = texture.resource_path.get_file().get_basename()
    node.multimesh = mm
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if trees else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    (skyline if trees else verge).add_child(node)
