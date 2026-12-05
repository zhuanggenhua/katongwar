extends RefCounted
## 以世界坐标把所有院坪、门径和路口合成一道地表，边界在渲染时按距离插值。
## 地表只负责绘制，通行、涉水和部署仍由战场布局资源负责。

const GROUND_SHADER: Shader = preload("res://assets/village/creek_street.gdshader")
const EDGE_RANGE: float = 24.0

var step: float
var distances: Dictionary[Vector2i,float] = {}

func _init(world_sample_step: float) -> void:
    step = world_sample_step

func lane(points: PackedVector2Array, width: float) -> void:
    var radius: float = width * 0.5
    for index: int in range(1,points.size()):
        var a: Vector2 = points[index-1]
        var b: Vector2 = points[index]
        var area: Rect2 = Rect2(a,Vector2.ZERO).expand(b).grow(radius + EDGE_RANGE)
        var first: Vector2i = Vector2i((area.position/step).floor())
        var last: Vector2i = Vector2i((area.end/step).ceil())
        for x: int in range(first.x,last.x+1):
            for y: int in range(first.y,last.y+1):
                var cell: Vector2i = Vector2i(x,y)
                var point: Vector2 = Vector2(cell)*step
                var distance: float = Geometry2D.get_closest_point_to_segment(point,a,b).distance_to(point)
                var widening: float = sin(point.x*0.016+point.y*0.011)*3.4 + cos(point.y*0.024-point.x*0.008)*2.3
                _cover(cell,radius + widening - distance)

func court(points: PackedVector2Array) -> void:
    var area: Rect2 = Rect2(points[0],Vector2.ZERO)
    for point: Vector2 in points:
        area = area.expand(point)
    area = area.grow(EDGE_RANGE)
    for x: int in range(floori(area.position.x/step),ceili(area.end.x/step)+1):
        for y: int in range(floori(area.position.y/step),ceili(area.end.y/step)+1):
            var cell: Vector2i = Vector2i(x,y)
            var point: Vector2 = Vector2(cell)*step
            var closest: float = INF
            for edge: int in points.size():
                var on_edge: Vector2 = Geometry2D.get_closest_point_to_segment(point,points[edge],points[(edge+1)%points.size()])
                closest = minf(closest,on_edge.distance_squared_to(point))
            var distance: float = sqrt(closest)
            _cover(cell,distance if Geometry2D.is_point_in_polygon(point,points) else -distance)

func _cover(cell: Vector2i, distance: float) -> void:
    if distance > -EDGE_RANGE:
        distances[cell] = maxf(distances.get(cell,-EDGE_RANGE),minf(distance,EDGE_RANGE))

func layer(texture: Texture2D, stone: bool, label: String, depth: int) -> MeshInstance2D:
    var vertices: PackedVector2Array = PackedVector2Array()
    var uvs: PackedVector2Array = PackedVector2Array()
    var colors: PackedColorArray = PackedColorArray()
    var indices: PackedInt32Array = PackedInt32Array()
    var cells: Dictionary[Vector2i,bool] = {}
    var corners: Dictionary[Vector2i,int] = {}
    for cell: Vector2i in distances:
        for offset: Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP,Vector2i(-1,-1)]:
            cells[cell+offset] = true
    for cell: Vector2i in cells:
        var face: PackedInt32Array = PackedInt32Array()
        for offset: Vector2i in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]:
            var corner: Vector2i = cell+offset
            if not corners.has(corner):
                corners[corner] = vertices.size()
                var point: Vector2 = Vector2(corner)*step
                var distance: float = distances.get(corner,-EDGE_RANGE)
                vertices.append(point)
                uvs.append(point)
                colors.append(Color(inverse_lerp(-EDGE_RANGE,EDGE_RANGE,distance),1,1,1))
            face.append(corners[corner])
        indices.append_array(PackedInt32Array([face[0],face[1],face[2],face[0],face[2],face[3]]))
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh: ArrayMesh = ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
    var paint: ShaderMaterial = ShaderMaterial.new()
    paint.shader = GROUND_SHADER
    paint.set_shader_parameter("paved",stone)
    var result: MeshInstance2D = MeshInstance2D.new()
    result.name = label
    result.mesh = mesh
    result.texture = texture
    result.material = paint
    result.z_index = depth
    return result
