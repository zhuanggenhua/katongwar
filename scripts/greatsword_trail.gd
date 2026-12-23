class_name GreatswordTrail
extends Node2D
## 采样实际剑刃，仅表现过去的刀路；不参与命中或改变骨骼姿势。

## 正式前后景分层界线，连续预览导出读取同一来源。
const SPLIT_DEPTH: float = -24.0

@export_range(0.02, 0.2) var lifetime: float = 0.12

var _ages: PackedFloat32Array = PackedFloat32Array()
var _inside: PackedVector2Array = PackedVector2Array()
var _outside: PackedVector2Array = PackedVector2Array()
var _behind: PackedByteArray = PackedByteArray()

@onready var rear: MeshInstance2D = $Rear
@onready var front: MeshInstance2D = $Front

func clear() -> void:
    _ages.clear()
    _inside.clear()
    _outside.clear()
    _behind.clear()
    rear.mesh = null
    front.mesh = null

func advance(delta: float, inner_world: Vector2, outer_world: Vector2, cutting: bool) -> void:
    for index: int in range(_ages.size()):
        _ages[index] += delta
    while not _ages.is_empty() and _ages[0] >= lifetime:
        _ages.remove_at(0)
        _inside.remove_at(0)
        _outside.remove_at(0)
        _behind.remove_at(0)
    if cutting:
        var inner: Vector2 = to_local(inner_world)
        var outer: Vector2 = to_local(outer_world)
        _ages.append(0.0)
        # 世界坐标保留已走过的轨迹，收招后移动不会拖走旧刀光。
        _inside.append(inner_world)
        _outside.append(outer_world)
        _behind.append(int((inner.y + outer.y) * 0.5 < SPLIT_DEPTH))
    rear.mesh = _build_mesh(true)
    front.mesh = _build_mesh(false)

func _build_mesh(back_half: bool) -> ArrayMesh:
    var vertices: PackedVector3Array = PackedVector3Array()
    var colors: PackedColorArray = PackedColorArray()
    var uv: PackedVector2Array = PackedVector2Array()
    var indices: PackedInt32Array = PackedInt32Array()
    for index: int in range(1, _ages.size()):
        if bool(_behind[index]) != back_half:
            continue
        var base: int = vertices.size()
        for sample_index: int in [index - 1, index]:
            var strength: float = clampf(1.0 - _ages[sample_index] / lifetime, 0.0, 1.0)
            for edge: int in range(2):
                var point: Vector2 = to_local(_inside[sample_index] if edge == 0 else _outside[sample_index])
                vertices.append(Vector3(point.x, point.y, 0.0))
                uv.append(Vector2(strength, float(edge)))
                colors.append(Color(1.0, 1.0, 1.0, 0.82 * strength))
        indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
    if vertices.is_empty():
        return null
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh: ArrayMesh = ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh
