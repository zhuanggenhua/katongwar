class_name RubyWeaponTransform
extends Node2D
## FBX机械层级投影到2D；原贴图材质映射，枪尾保留原始双形变。

const CLIP: StringName = &"FoldToRifle"

@export var pose_angle: float = 0.0
@export var aim_alignment: float = 0.0
@export var source_weapon: Sprite2D
@export var holding_bone: Bone2D
@export var edge_mesh: MeshInstance2D
@export var edge_border: MeshInstance2D
@export var edge_base: PackedVector2Array
@export var edge_shape_one: PackedVector2Array
@export var edge_shape_two: PackedVector2Array
@export var edge_uv: PackedVector2Array
@export var edge_indices: PackedInt32Array
@export var edge_contours: Array[PackedInt32Array] = []
@export var edge_weight_one: float = 0.0
@export var edge_weight_two: float = 0.0

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var pose: Node2D = $Pose

var _draw_layer: int = 0
var _absolute_layer_items: Array[CanvasItem] = []

func _ready() -> void:
    _collect_absolute_layers(self)
    player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    player.play(CLIP)
    player.advance(0.0)
    player.pause()
    _apply_edge_shapes()

func begin_preview() -> void:
    set_draw_layer(0)
    if source_weapon != null:
        source_weapon.hide()
    show()
    sample(0.0)

func duration() -> float:
    return player.get_animation(CLIP).length

func sample(seconds: float) -> void:
    var draw_layer: int = _draw_layer
    set_draw_layer(0)
    player.play(CLIP)
    player.seek(clampf(seconds, 0.0, duration()), true)
    player.pause()
    # 原持握骨不改；收纳末段平滑对齐人物正面，机构本身只转动和平移。
    var parent_heading: float = holding_bone.rotation if holding_bone != null else 0.0
    pose.rotation = pose_angle - parent_heading * aim_alignment
    _apply_edge_shapes()
    set_draw_layer(draw_layer)

func set_draw_layer(layer: int) -> void:
    # 机械分件用绝对Z保持内部遮挡；整把换绘制平面时同步平移这些Z。
    var difference: int = layer - _draw_layer
    if difference == 0:
        return
    z_index += difference
    for item: CanvasItem in _absolute_layer_items:
        item.z_index += difference
    _draw_layer = layer

func _collect_absolute_layers(parent: Node) -> void:
    for child: Node in parent.get_children():
        if child is CanvasItem and not (child as CanvasItem).z_as_relative:
            _absolute_layer_items.append(child as CanvasItem)
        _collect_absolute_layers(child)

func end_preview() -> void:
    # 第一版全时使用同一套机械部件；结束只回展开姿态，不换回整图。
    set_draw_layer(0)
    sample(0.0)

func _apply_edge_shapes() -> void:
    if edge_mesh == null:
        return
    assert(edge_base.size() == edge_shape_one.size() and edge_base.size() == edge_shape_two.size())
    var vertices: PackedVector2Array = []
    for index: int in edge_base.size():
        vertices.append(edge_base[index]
            + (edge_shape_one[index] - edge_base[index]) * edge_weight_one
            + (edge_shape_two[index] - edge_base[index]) * edge_weight_two)
    edge_mesh.mesh = textured_mesh(vertices, edge_uv, edge_indices)
    var contours: Array[PackedVector2Array] = []
    for indices: PackedInt32Array in edge_contours:
        var contour: PackedVector2Array = []
        for index: int in indices:
            contour.append(vertices[index])
        contours.append(contour)
    edge_border.mesh = stroke_mesh(contours)

static func textured_mesh(vertices: PackedVector2Array, uv: PackedVector2Array,
        indices: PackedInt32Array) -> ArrayMesh:
    var positions: PackedVector3Array = []
    for point: Vector2 in vertices:
        positions.append(Vector3(point.x, point.y, 0.0))
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = positions
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_INDEX] = indices
    var result: ArrayMesh = ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return result

static func stroke_mesh(contours: Array[PackedVector2Array]) -> ArrayMesh:
    # 顶点透明度形成局部抗锯齿边沿；不更改全局渲染设置。
    var vertices: PackedVector3Array = []
    var colors: PackedColorArray = []
    var indices: PackedInt32Array = []
    for raw: PackedVector2Array in contours:
        var ring: PackedVector2Array = raw.duplicate()
        if ring.size() > 2 and ring[0].is_equal_approx(ring[-1]):
            ring.remove_at(ring.size() - 1)
        if ring.size() < 3:
            continue
        var start: int = vertices.size()
        for index: int in ring.size():
            var previous: Vector2 = (ring[index] - ring[posmod(index - 1, ring.size())]).normalized()
            var next: Vector2 = (ring[(index + 1) % ring.size()] - ring[index]).normalized()
            var n1: Vector2 = Vector2(-previous.y, previous.x)
            var n2: Vector2 = Vector2(-next.y, next.x)
            var normal: Vector2 = (n1 + n2).normalized()
            if normal.is_zero_approx():
                normal = n2
            var denominator: float = maxf(absf(normal.dot(n2)), 0.5)
            for offset: float in [-0.95, -0.425, 0.425, 0.95]:
                var point: Vector2 = ring[index] + normal * offset / denominator
                vertices.append(Vector3(point.x, point.y, 0.0))
                colors.append(Color(0.015, 0.015, 0.02, 0.0 if absf(offset) > 0.9 else 1.0))
        for index: int in ring.size():
            var a: int = start + index * 4
            var b: int = start + ((index + 1) % ring.size()) * 4
            for layer: int in 3:
                indices.append_array(PackedInt32Array([a + layer, b + layer, a + layer + 1,
                    a + layer + 1, b + layer, b + layer + 1]))
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var result: ArrayMesh = ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return result
