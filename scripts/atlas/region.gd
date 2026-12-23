extends "res://scripts/march_borough.gd"
## Atlas terrain. Every public position uses local X/Z in world units.

const MAP_LIMIT := Vector2(124.0, 128.0)
const WALK_LIMIT := Vector2(58.0, 42.0)
const RIVER_LEVEL := -0.60
const BRIDGES := [7.0, -18.0]
const BRIDGE_WIDTH := 3.7
const BRIDGE_LENGTH := 4.5
const LEVEL_SITES := [
    Vector3(-8.0, -5.0, 8.1),
    Vector3(17.0, -10.0, 3.6),
    Vector3(-22.0, 10.0, 3.0),
    Vector3(22.0, 14.0, 2.5),
    Vector3(0.0, 9.0, 2.3),
]
const RIDGES := [
    Vector4(-58.0, -61.0, 35.0, 23.0),
    Vector4(-44.0, -41.0, 25.0, 12.0),
    Vector4(-73.0, -28.0, 33.0, 19.0),
    Vector4(-26.0, -55.0, 31.0, 13.0),
    Vector4(9.0, -77.0, 39.0, 15.0),
    Vector4(42.0, -49.0, 28.0, 18.0),
    Vector4(64.0, -69.0, 36.0, 27.0),
    Vector4(55.0, -13.0, 24.0, 10.0),
    Vector4(67.0, 26.0, 37.0, 14.0),
    Vector4(-68.0, 24.0, 35.0, 13.0),
]
const GROVES := [
    Vector4(-37.0, -12.0, 7.5, 6.0),
    Vector4(-26.0, -22.0, 6.5, 7.5),
    Vector4(-10.0, -23.0, 6.0, 5.5),
    Vector4(-34.0, 19.0, 8.5, 5.5),
    Vector4(-17.0, 20.5, 4.0, 2.4),
    Vector4(25.0, -21.0, 6.5, 7.0),
    Vector4(32.0, 1.0, 7.5, 7.0),
    Vector4(37.0, 21.0, 8.0, 7.0),
    Vector4(-8.0, -44.0, 10.0, 6.0),
    Vector4(17.0, -41.0, 9.0, 8.0),
    Vector4(32.0, -39.0, 10.0, 7.0),
    Vector4(-48.0, -28.0, 9.5, 9.0),
    Vector4(58.0, -24.0, 10.0, 10.0),
    Vector4(-55.0, 6.0, 10.0, 10.0),
]
const FIELD_PLOTS := [
    Vector4(-16.5, 5.9, 3.65, 2.0),
    Vector4(-16.0, 10.3, 3.9, 1.72),
    Vector4(-21.0, 15.2, 4.8, 1.72),
    Vector4(-25.9, 3.9, 4.0, 2.10),
    Vector4(-23.0, -1.1, 4.55, 2.04),
    Vector4(19.5, -5.9, 3.6, 1.37),
    Vector4(21.1, -2.65, 4.0, 1.47),
    Vector4(23.0, -12.0, 3.0, 2.05),
    Vector4(21.4, 19.6, 3.75, 2.00),
    Vector4(26.1, 17.1, 2.9, 1.55),
]
const FIELD_ANGLES := [-0.12, -0.10, 0.08, 0.20, 0.15, 0.19, 0.19, -0.31, 0.19, 0.22]
const GROVE_COLORS := [Color("81ad37"), Color("77ab38"), Color("339567"), Color("5d9838"), Color("9fbd42"), Color("358643"), Color("3bad76")]

var terrain_material:ShaderMaterial
var exits:=PackedVector2Array()
var roads := PackedVector4Array()
var road_widths := PackedFloat32Array()
var tree_roots := PackedVector2Array()
var trunk_cells: Dictionary[Vector2i,bool] = {}

func _ready() -> void:
    _plan_roads()
    _build_ground()
    _build_water()
    for bridge_z: float in BRIDGES:
        _build_bridge(bridge_z)
    _finish_detail("StoneAndTimberBridges")
    _trail_ends()
    _plant_woodlands()
    _scatter_banks_and_meadow()
    _harvest()
    _finish_detail("WoodlandsAndVerge")

func height_at(p: Vector2) -> float:
    for bridge_z: float in BRIDGES:
        var offset_x := p.x - _river_center(bridge_z)
        if absf(p.y - bridge_z) <= BRIDGE_WIDTH * 0.5 and absf(offset_x) <= BRIDGE_LENGTH:
            return _deck_height(offset_x)
    return _ground_height(p)

static func outside(p:Vector2) -> bool:
    return absf(p.x)>WALK_LIMIT.x or absf(p.y)>WALK_LIMIT.y

func walkable(p: Vector2) -> bool:
    if outside(p):
        return false
    for bridge_z: float in BRIDGES:
        if absf(p.x - _river_center(bridge_z)) <= BRIDGE_LENGTH and absf(p.y-bridge_z)<=BRIDGE_WIDTH*.5+.36:
            return absf(p.y-bridge_z)<=BRIDGE_WIDTH*.5-.49
    if absf(p.x - _river_center(p.y)) <= _river_width(p.y) + 0.33:
        return false
    return not trunk_cells.has(Vector2i((p*2).round())) and _ground_height(p) < 7.5

func _river_center(z: float) -> float:
    return 9.2 + 2.6 * sin((z + 1.7) * 0.106) + 1.4 * sin(z * 0.226 - 0.5)

func _river_width(z: float) -> float:
    return 2.46 + 0.34 * sin(z * 0.16 + 0.5) + 0.15 * sin(z * 0.44)

func _ground_height(p: Vector2) -> float:
    var broad := 0.48 * sin(p.x * 0.19 + p.y * 0.12) + 0.37 * cos(p.y * 0.185 - p.x * 0.065)
    var outer := smoothstep(12.0, 37.0, absf(p.x) * 0.72 + absf(p.y) * 0.58)
    var y := broad * (0.37 + outer * 0.65) + 2.18 * outer
    for ridge: Vector4 in RIDGES:
        var local := (p - Vector2(ridge.x, ridge.y)) / Vector2(ridge.z, ridge.z * 0.73)
        var distance := local.length() + 0.075 * sin(local.x * 16.0) * sin(local.y * 13.0)
        y += pow(maxf(0.0, 1.0 - distance), 1.65) * ridge.w
    for site: Vector3 in LEVEL_SITES:
        y *= smoothstep(site.z, site.z + 3.0, p.distance_to(Vector2(site.x, site.y)))
    # The two outer roads lead through passes at the rising edge of the valley.
    if p.x < -40.0 or p.x > 38.0:
        var west := p.x < 0.0
        var road_level := 3.8 + clampf((absf(p.x) - 40.0) * 0.15, 0.0, 2.8)
        var route_z := 17.2 + (-p.x - 50.0) * 0.293 if west else -14.5 - (p.x - 38.0) * 0.0435
        var road_blend := 1.0 - smoothstep(1.8, 6.2, absf(p.y - route_z))
        y = lerpf(y, minf(y, road_level), road_blend * smoothstep(38.0, 47.0, absf(p.x)))
    var bank := absf(p.x - _river_center(p.y)) - _river_width(p.y)
    y *= smoothstep(0.4, 5.3, bank)
    return y - 1.62 * (1.0 - smoothstep(-0.65, 0.58, bank))

func _deck_height(x: float) -> float:
    return 0.065 + 0.32 * cos(clampf(x / BRIDGE_LENGTH, -1.0, 1.0) * PI * 0.5)

func _plan_roads() -> void:
    var near_x := _river_center(BRIDGES[0])
    var far_x := _river_center(BRIDGES[1])
    _path([Vector2(-8.0, 2.1), Vector2(-7.6, 4.65), Vector2(-5.2, 7.3), Vector2(0.0, 9.0), Vector2(4.6, 7.85), Vector2(near_x - BRIDGE_LENGTH + 0.35, 7.0)], 1.36)
    _path([Vector2(near_x + BRIDGE_LENGTH - 0.35, 7.0), Vector2(near_x + 6.1, 8.2), Vector2(20.0, 10.25), Vector2(22.0, 14.0), Vector2(27.0, 23.0)], 1.12)
    _path([Vector2(-6.2, 6.27), Vector2(-11.1, 8.5), Vector2(-17.1, 9.5), Vector2(-22.0, 10.0), Vector2(-28.0, 11.9), Vector2(-36.0, 13.1), Vector2(-50.0, 17.2), Vector2(-63.0, 21.0)], 1.02)
    _path([Vector2(-4.0, 7.8), Vector2(1.24, 2.2), Vector2(4.2, -4.6), Vector2(2.1, -10.8), Vector2(0.85, -15.6), Vector2(far_x - BRIDGE_LENGTH + 0.35, -18.0)], 1.04)
    _path([Vector2(far_x + BRIDGE_LENGTH - 0.35, -18.0), Vector2(14.2, -17.4), Vector2(17.0, -14.0), Vector2(17.0, -10.0), Vector2(16.0, -3.2), Vector2(16.6, 3.3), Vector2(near_x + BRIDGE_LENGTH - 0.1, 7.05)], 1.0)
    _path([Vector2(17.0, -10.0), Vector2(22.0, -9.0), Vector2(29.0, -10.2), Vector2(38.0, -14.5), Vector2(61.0, -15.5)], 1.13)
    _path([Vector2(0.0, 9.0), Vector2(1.9, 14.1), Vector2(4.5, 18.25), Vector2(3.9, 26.2), Vector2(3.6, 37.2), Vector2(0.0, 48.0)], 0.90)

func _path(points: Array[Vector2], width: float) -> void:
    for i in points.size() - 1:
        roads.append(Vector4(points[i].x, points[i].y, points[i + 1].x, points[i + 1].y))
        road_widths.append(width)

func _build_ground() -> void:
    var dimensions := Vector2i(310, 320)
    var positions := PackedVector3Array()
    var normals := PackedVector3Array()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()
    var count := (dimensions.x + 1) * (dimensions.y + 1)
    positions.resize(count)
    normals.resize(count)
    uv.resize(count)
    var index := 0
    for z in dimensions.y + 1:
        for x in dimensions.x + 1:
            var p := Vector2(float(x) / dimensions.x, float(z) / dimensions.y) * MAP_LIMIT * 2.0 - MAP_LIMIT
            positions[index] = Vector3(p.x, _ground_height(p), p.y)
            normals[index] = Vector3(
                _ground_height(p - Vector2(0.39, 0.0)) - _ground_height(p + Vector2(0.39, 0.0)),
                0.78,
                _ground_height(p - Vector2(0.0, 0.39)) - _ground_height(p + Vector2(0.0, 0.39))
            ).normalized()
            uv[index] = Vector2(absf(p.x - _river_center(p.y)) - _river_width(p.y), 0.0)
            if x < dimensions.x and z < dimensions.y:
                var next_row := index + dimensions.x + 1
                indices.append_array([index, index + 1, next_row, index + 1, next_row + 1, next_row])
            index += 1
    var material := ShaderMaterial.new()
    terrain_material=material
    material.shader = preload("res://scripts/atlas/region_ground.gdshader")
    material.set_shader_parameter("road_count", roads.size())
    var shader_roads := roads.duplicate()
    var shader_widths := road_widths.duplicate()
    shader_roads.resize(40)
    shader_widths.resize(40)
    material.set_shader_parameter("roads", shader_roads)
    material.set_shader_parameter("road_widths", shader_widths)
    material.set_shader_parameter("plots", PackedVector4Array(FIELD_PLOTS))
    material.set_shader_parameter("plot_angles", PackedFloat32Array(FIELD_ANGLES))
    _surface("SculptedValley", material, positions, normals, uv, indices).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_water() -> void:
    var positions := PackedVector3Array()
    var normals := PackedVector3Array()
    var uv := PackedVector2Array()
    var indices := PackedInt32Array()
    for row in 257:
        var z := float(row) - 128.0
        for col in 3:
            var across := float(col - 1)
            positions.append(Vector3(_river_center(z) + (_river_width(z) + 0.27) * across, RIVER_LEVEL, z))
            normals.append(Vector3.UP)
            uv.append(Vector2(across, z))
        if row < 256:
            var first := row * 3
            indices.append_array([first, first + 1, first + 3, first + 1, first + 4, first + 3])
            indices.append_array([first + 1, first + 2, first + 4, first + 2, first + 5, first + 4])
    var material := ShaderMaterial.new()
    material.shader = preload("res://scripts/atlas/region_river.gdshader")
    _surface("RibbonRiver", material, positions, normals, uv, indices).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _surface(label: String, material: Material, positions: PackedVector3Array, normals: PackedVector3Array, uv: PackedVector2Array, indices: PackedInt32Array) -> MeshInstance3D:
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = positions
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mesh.surface_set_material(0, material)
    var instance := MeshInstance3D.new()
    instance.name = label
    instance.mesh = mesh
    add_child(instance)
    return instance

# 在路网实际穿出河谷的位置立横木，放在最后一个可走格之外。
func _trail_ends() -> void:
    for i in roads.size():
        var line:=roads[i]
        var a:=Vector2(line.x,line.y)
        var b:=Vector2(line.z,line.w)
        if outside(a) or not outside(b): continue
        var along_x:=absf(b.x)>WALK_LIMIT.x
        var fraction:=(signf(b.x)*WALK_LIMIT.x-a.x)/(b.x-a.x) if along_x else (signf(b.y)*WALK_LIMIT.y-a.y)/(b.y-a.y)
        var edge:=a.lerp(b,fraction)
        exits.append(edge)
        var side:=Vector2.DOWN if along_x else Vector2.RIGHT
        var center:=edge+a.direction_to(b)*.76
        var width:=road_widths[i]+.42
        var height:=_ground_height(center)
        for sign_side:float in [-1.,1.]:
            var at:=center+side*sign_side*width
            var bottom:=minf(_ground_height(at),height)-.24
            var top:=height+1.52
            _box(Vector3(at.x,(bottom+top)*.5,at.y),Vector3(.25,top-bottom,.25),Color("75472e"))
            _box(Vector3(at.x,top,at.y),Vector3(.31,.16,.31),Color("d6a657"))
        for h:float in [.50,1.08]:
            var dims:=Vector3(.19,.23,width*2.) if along_x else Vector3(width*2.,.23,.19)
            _box(Vector3(center.x,height+h,center.y),dims,Color("a56a38"))
        var board:=Vector3(.26,.63,.86) if along_x else Vector3(.86,.63,.26)
        _box(Vector3(center.x,height+.90,center.y),board,Color("a33c29"))
        _box(Vector3(center.x,height+.90,center.y),Vector3(.29,.13,.57) if along_x else Vector3(.57,.13,.29),Color("ffe7ab"))
    _finish_detail("ValleyRoadEnds")

func _build_bridge(z: float) -> void:
    var center := _river_center(z)
    var stone := Color("b9aca0")
    var beam := Color("775038")
    var board := Color("be8b51")
    for i in 30:
        var x := -BRIDGE_LENGTH + (i + 0.5) * (2.0 * BRIDGE_LENGTH / 30.0)
        var y := _deck_height(x)
        _box(Vector3(center + x, y - 0.085, z), Vector3(0.298, 0.17, BRIDGE_WIDTH + 0.21), board.lightened(0.13 * sin(i * 2.42)))
    for side: float in [-1.0, 1.0]:
        for end: float in [-1.0, 1.0]:
            var x := center + end * 3.47
            _box(Vector3(x, -0.65, z), Vector3(0.92, 1.45, BRIDGE_WIDTH + 0.54), stone)
            _box(Vector3(x, 0.075, z), Vector3(0.99, 0.16, BRIDGE_WIDTH + 0.62), stone.lightened(0.14))
        var rail_z := z + side * (BRIDGE_WIDTH * 0.5 + 0.04)
        for i in 8:
            var x0 := -BRIDGE_LENGTH + i * 2.0 * BRIDGE_LENGTH / 8.0
            var x1 := x0 + 2.0 * BRIDGE_LENGTH / 8.0
            var start := Vector3(center + x0, _deck_height(x0), rail_z)
            var finish := Vector3(center + x1, _deck_height(x1), rail_z)
            _box(start + Vector3.UP * 0.37, Vector3(0.17, 0.74, 0.17), beam)
            _box(start + Vector3.UP * 0.72, Vector3(0.23, 0.09, 0.23), board.lightened(0.16))
            _quad(start + Vector3.UP * 0.47, finish + Vector3.UP * 0.47, finish + Vector3.UP * 0.62, start + Vector3.UP * 0.62, beam.lightened(0.09))
            _quad(start + Vector3.UP * 0.17, finish + Vector3.UP * 0.17, finish + Vector3.UP * 0.28, start + Vector3.UP * 0.28, beam)
        _box(Vector3(center + BRIDGE_LENGTH, _deck_height(BRIDGE_LENGTH) + 0.37, rail_z), Vector3(0.17, 0.74, 0.17), beam)

func _plant_woodlands() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 817529
    for group: Vector4 in GROVES:
        var center := Vector2(group.x, group.y)
        var conifers := group.y < -23.0 or absf(group.x) > 45.0
        for attempt in 144:
            var angle := rng.randf_range(0.0, TAU)
            var radius := sqrt(rng.randf())
            var p := center + Vector2(cos(angle) * group.z, sin(angle) * group.w) * radius
            var scale := rng.randf_range(0.78, 1.26)
            if not _clear_for_decor(p, 1.0 * scale, true):
                continue
            var near_tree := false
            for root: Vector2 in tree_roots:
                if p.distance_squared_to(root) < 2.17 * scale * scale:
                    near_tree = true
                    break
            if near_tree:
                continue
            tree_roots.append(p)
            # Rasterize once so navigation never scans a forest for each grid cell.
            var cell := Vector2i((p*2).round())
            for dx in range(-2,3):
                for dz in range(-2,3):
                    var id := cell+Vector2i(dx,dz)
                    if (Vector2(id)*.5).distance_squared_to(p)<.79:
                        trunk_cells[id]=true
            var tint: Color = GROVE_COLORS[rng.randi_range(0, GROVE_COLORS.size() - 1)]
            _tree(Vector3(p.x, _ground_height(p) - 0.10, p.y), scale, angle, tint, (conifers and attempt % 4 != 0) or (not conifers and attempt % 3 == 0))

func _clear_for_decor(p: Vector2, radius: float, avoid_fields: bool) -> bool:
    for site: Vector3 in LEVEL_SITES:
        if p.distance_to(Vector2(site.x, site.y)) < site.z + radius + 0.75:
            return false
    for i in roads.size():
        var road := roads[i]
        var closest := Geometry2D.get_closest_point_to_segment(p, Vector2(road.x, road.y), Vector2(road.z, road.w))
        if p.distance_to(closest) < road_widths[i] + radius + 0.43:
            return false
    if avoid_fields:
        for i in FIELD_PLOTS.size():
            var plot: Vector4 = FIELD_PLOTS[i]
            var local := (p - Vector2(plot.x, plot.y)).rotated(-FIELD_ANGLES[i]).abs()
            if local.x < plot.z + radius + 0.28 and local.y < plot.w + radius + 0.28:
                return false
    return absf(p.x - _river_center(p.y)) > _river_width(p.y) + radius + 0.60

func _tree(p: Vector3, scale: float, angle: float, tint: Color, pine: bool) -> void:
    var bark := Color("71563b")
    _box(p + Vector3.UP * 0.64 * scale, Vector3(0.24, 1.36, 0.26) * scale, bark)
    if pine:
        _facets(p + Vector3.UP * 0.68 * scale, Vector3(0.97, 1.35, 0.96) * scale, angle, tint.darkened(0.06), true)
        _facets(p + Vector3.UP * 1.41 * scale, Vector3(0.73, 1.22, 0.74) * scale, angle + 0.23, tint.lightened(0.03), true)
        _facets(p + Vector3.UP * 2.10 * scale, Vector3(0.49, 1.05, 0.49) * scale, angle - 0.40, tint.lightened(0.10), true)
    else:
        var offset := Vector3(cos(angle), 0.0, sin(angle)) * 0.47 * scale
        _facets(p - offset + Vector3.UP * 0.80 * scale, Vector3(0.75, 1.29, 0.74) * scale, angle, tint.darkened(0.09), false)
        _facets(p + offset + Vector3.UP * 1.05 * scale, Vector3(0.81, 1.29, 0.72) * scale, angle + 0.4, tint, false)
        _facets(p + Vector3.UP * 1.34 * scale, Vector3(0.89, 1.53, 0.90) * scale, angle + 0.31, tint.lightened(0.09), false)

func _facets(p: Vector3, size: Vector3, angle: float, tint: Color, pointed: bool) -> void:
    var corners := 7
    var lower := PackedVector3Array()
    var upper := PackedVector3Array()
    for i in corners:
        var a := angle + TAU * i / corners
        var bulge := 0.91 + 0.12 * sin(a * 3.9 + angle)
        var direction := Vector3(cos(a) * size.x, 0.0, sin(a) * size.z)
        lower.append(p + direction * bulge + Vector3.UP * (0.10 + 0.08 * sin(a * 2.6)) * size.y)
        upper.append(p + direction * (0.29 if pointed else 0.84) + Vector3.UP * 0.67 * size.y)
    var crown := p + Vector3(cos(angle) * size.x * 0.12, size.y, sin(angle) * size.z * 0.18)
    var foot := p - Vector3.UP * 0.10 * size.y
    for i in corners:
        var next := (i + 1) % corners
        _tri(foot, lower[i], lower[next], tint.darkened(0.24))
        _quad(lower[next], lower[i], upper[i], upper[next], tint.darkened(0.044 * (i % 3)))
        _tri(upper[next], upper[i], crown, tint.lightened(0.044 * (i % 4)))

func _scatter_banks_and_meadow() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 503018
    for i in 460:
        var z := rng.randf_range(-85.0, 66.0)
        var side := -1.0 if i % 2 == 0 else 1.0
        var x := _river_center(z) + side * (_river_width(z) + rng.randf_range(0.86, 2.37))
        var p := Vector2(x, z)
        if not _clear_for_decor(p, 0.16, false):
            continue
        if absf(z - BRIDGES[0]) < 2.44 or absf(z - BRIDGES[1]) < 2.44:
            continue
        var ground := Vector3(x, _ground_height(p), z)
        if i % 5 == 0:
            var s := rng.randf_range(0.20, 0.53)
            _facets(ground - Vector3.UP * 0.12, Vector3(s, s * 0.64, s * 0.66), rng.randf() * TAU, Color("a9ad87"), false)
        else:
            _grass(ground, rng, Color("91aa46"), rng.randf_range(0.29, 0.58))
    for i in 465:
        var p := Vector2(rng.randf_range(-42.0, 45.0), rng.randf_range(-35.0, 34.0))
        if not _clear_for_decor(p, 0.13, true):
            continue
        var tint := Color("aeba52") if i % 3 == 0 else Color("779e45")
        _grass(Vector3(p.x, _ground_height(p) + 0.023, p.y), rng, tint, rng.randf_range(0.21, 0.38))

func _harvest() -> void:
    # Short irregular tufts follow the planted rows, leaving every road clear.
    var rng := RandomNumberGenerator.new()
    rng.seed=4108
    for index in FIELD_PLOTS.size():
        var plot: Vector4=FIELD_PLOTS[index]
        var base := Vector2(plot.x,plot.y)
        var tint: Color=[Color("ffce55"),Color("a3cc4a"),Color("df9d43")][index%3]
        var rows := int(plot.w*2.15)
        for j in range(-rows,rows):
            for k in int(plot.z*6.7):
                var x := -plot.z+.26+k*.272+rng.randf_range(-.07,.07)
                var point := base+Vector2(x,(j+.5)/2.15).rotated(FIELD_ANGLES[index])
                if not _clear_for_decor(point,.025,false): continue
                var p := Vector3(point.x,_ground_height(point),point.y)
                _grass(p,rng,tint,rng.randf_range(.093,.168))

func _grass(p: Vector3, rng: RandomNumberGenerator, tint: Color, height: float) -> void:
    for i in 4:
        var a := rng.randf_range(0.0, TAU)
        var reach := Vector3(cos(a), 0.0, sin(a))
        var width := Vector3(-reach.z, 0.0, reach.x) * (height * 0.16)
        var tip := p + reach * height * 0.54 + Vector3.UP * height * rng.randf_range(0.55, 1.16)
        _tri(p - width, p + width, tip, tint.lightened(0.053 * i))

func _finish_detail(label: String) -> void:
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = norms
    arrays[Mesh.ARRAY_COLOR] = cols
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var material := ShaderMaterial.new()
    material.shader = preload("res://scripts/march_toon.gdshader")
    mesh.surface_set_material(0, material)
    verts.clear()
    norms.clear()
    cols.clear()
    var instance := MeshInstance3D.new()
    instance.name = label
    instance.mesh = mesh
    add_child(instance)
