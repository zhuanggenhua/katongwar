extends RefCounted
## 狩猎场的贴地投影。保留原阴影节点、材质和动画，只改变贴片表面的高度。
const Meadow := preload("res://scripts/atlas/hunt_meadow.gd")
const COLUMNS := 8
const ROWS := 4
const LIFT := .022

var _node: MeshInstance3D
var _ground: Meadow
var _mesh := ArrayMesh.new()
var _rest := PackedVector3Array()
var _vertices := PackedVector3Array()
var _last_pose := Transform3D.IDENTITY

func _init(node: MeshInstance3D, ground: Meadow) -> void:
    _node = node
    _ground = ground
    var source := node.mesh
    var arrays := source.surface_get_arrays(0)
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    # 卫兵用 XZ 三角片，巨蛙用 XY 四边形。按纹理四角配对，保留原朝向和镜像。
    var rect := Rect2(uv[0], Vector2.ZERO)
    for p: Vector2 in uv:
        rect = rect.expand(p)
    var corners := PackedVector3Array()
    corners.resize(4)
    for i in uv.size():
        var right := int(uv[i].x > rect.get_center().x)
        var bottom := int(uv[i].y > rect.get_center().y)
        corners[bottom * 2 + right] = points[i]
    var texcoords := PackedVector2Array()
    var indices := PackedInt32Array()
    for row in ROWS + 1:
        var v := float(row) / ROWS
        var left := corners[0].lerp(corners[2], v)
        var right := corners[1].lerp(corners[3], v)
        for col in COLUMNS + 1:
            var u := float(col) / COLUMNS
            _rest.append(left.lerp(right, u))
            texcoords.append(rect.position + rect.size * Vector2(u, v))
            if col == 0 or row == 0: continue
            var k := _rest.size() - 1
            var a := k - COLUMNS - 2
            indices.append_array(PackedInt32Array([a, a + 1, k, a, k, k - 1]))
    var grid := []
    grid.resize(Mesh.ARRAY_MAX)
    grid[Mesh.ARRAY_VERTEX] = _rest
    grid[Mesh.ARRAY_TEX_UV] = texcoords
    grid[Mesh.ARRAY_INDEX] = indices
    # 卫兵的颜色写在原贴片的顶点上，巨蛙的透明度由原材质逐帧控制。
    if arrays[Mesh.ARRAY_COLOR] != null:
        var colors := PackedColorArray()
        colors.resize(_rest.size())
        colors.fill(arrays[Mesh.ARRAY_COLOR][0])
        grid[Mesh.ARRAY_COLOR] = colors
    _mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, grid, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
    _mesh.surface_set_material(0, source.surface_get_material(0))
    _mesh.custom_aabb = source.get_aabb().grow(1.)
    node.mesh = _mesh
    refresh()

func refresh() -> void:
    if not _node.visible: return
    var pose := _ground.global_transform.affine_inverse() * _node.global_transform
    if not _vertices.is_empty() and pose == _last_pose: return
    _last_pose = pose
    var inverse := pose.affine_inverse()
    _vertices.resize(_rest.size())
    for i in _rest.size():
        var p := pose * _rest[i]
        # 覆写高度，避免把卫兵网格或巨蛙节点已有的离地偏移加两遍。
        p.y = _ground.surface_y(p.x, p.z) + LIFT
        _vertices[i] = inverse * p
    _mesh.surface_update_vertex_region(0, 0, _vertices.to_byte_array())
