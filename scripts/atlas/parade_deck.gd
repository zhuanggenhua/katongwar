extends Node3D
## 检阅用的斜置阵台。边框与台面共用局部原点，站位直接用阵台的三维变换落地。
const TILE := preload("res://scripts/atlas/parade_tile.gdshader")
var _tile := ShaderMaterial.new()
var _rim := StandardMaterial3D.new()
var _width: float
var _depth: float
var _rows: int
var _columns: int
var members: Array[MeshInstance3D]=[]
var _inactive:=false

func build(w: float,d: float,cols: int,rows: int,men: int,shade: Material) -> void:
    _width=w
    _depth=d
    _rows=rows
    _columns=cols
    var base:=SurfaceTool.new()
    base.begin(Mesh.PRIMITIVE_TRIANGLES)
    var layers: Array[Vector2]=[Vector2(-.065,-.33),Vector2(.018,-.29),Vector2(.018,-.247),
        Vector2(0,-.22),Vector2(0,-.114),Vector2(.026,-.082),Vector2(.026,-.04),Vector2(-.025,-.008),Vector2(-.11,.0)]
    var colors: Array[Color]=[Color("173e3b"),Color("326051"),Color("285944"),Color("448560"),
        Color("6bb457"),Color("a8da68"),Color("68af54"),Color("dbf39f")]
    var last:=_edge(layers[0])
    for i in range(1,layers.size()):
        var next:=_edge(layers[i])
        for j in 8:
            var l: int=(j+1)%8
            var tint:=colors[i-1].darkened([.23,.14,.16,.04,.0,.18,.32,.3][j])
            for vertex: Vector3 in [last[j],last[l],next[l],next[l],next[j],last[j]]:
                base.set_color(tint)
                base.add_vertex(vertex)
        last=next
    _rim.vertex_color_use_as_albedo=true
    _rim.vertex_color_is_srgb=true
    _rim.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _rim.cull_mode=BaseMaterial3D.CULL_DISABLED
    _layer(base.commit(),_rim,0.)
    var top:=PlaneMesh.new()
    top.size=Vector2(w-.19,d-.19)
    _tile.shader=TILE
    _tile.set_shader_parameter("cells",Vector2(cols,rows))
    _tile.set_shader_parameter("soldiers",float(men))
    _layer(top,_tile,.002)
    var shadow:=PlaneMesh.new()
    shadow.size=Vector2(w+.99,d+1.1)
    _layer(shadow,shade,-.43)

func _layer(shape: Mesh,material: Material,y: float) -> void:
    var item:=MeshInstance3D.new()
    item.mesh=shape
    item.material_override=material
    item.position.y=y
    item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(item)

func _edge(layer: Vector2) -> PackedVector3Array:
    var x:=_width*.5+layer.x
    var z:=_depth*.5+layer.x
    var y:=layer.y
    var bevel:=.094
    return PackedVector3Array([Vector3(-x+bevel,y,-z),Vector3(x-bevel,y,-z),Vector3(x,y,-z+bevel),
        Vector3(x,y,z-bevel),Vector3(x-bevel,y,z),Vector3(-x+bevel,y,z),Vector3(-x,y,z-bevel),Vector3(-x,y,-z+bevel)])

func foot(column: float,row: int) -> Vector3:
    var x: float=((column+.5)/_columns-.5)*(_width-.19)
    var z: float=((row+.5)/_rows-.5)*(_depth-.19)
    return to_global(Vector3(x,.006,z))

func highlight(active: bool,hot: bool) -> void:
    _tile.set_shader_parameter("active",float(active))
    _tile.set_shader_parameter("hover",float(hot))
    if not _inactive:
        _rim.albedo_color=Color(3.25,1.34,.54) if active else Color(1.28,1.19,1.12) if hot else Color.WHITE

func dim(material: ShaderMaterial) -> void:
    var disabled:=material!=null
    if _inactive==disabled: return
    _inactive=disabled
    _tile.set_shader_parameter("inactive",float(disabled))
    _rim.albedo_color=Color("b7c7c1") if disabled else Color.WHITE
    for body in members:
        body.material_override=material
