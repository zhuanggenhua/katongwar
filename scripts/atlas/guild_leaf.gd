extends MeshInstance3D
## 卷边网格与其挂点各自在木板局部坐标下，拾取与制版沿用同一纸幅。
const PAPER := preload("res://scripts/atlas/notice_paper.gdshader")
const SIZE := Vector2(.588,.784)
const GRID := Vector2i(40,52)
var pin := Transform3D.IDENTITY
var ink := ShaderMaterial.new()
var sheet := 0
var shade: MeshInstance3D

func bind(index: int, viewport: SubViewport) -> void:
    sheet=index
    mesh=_paper()
    ink.shader=PAPER
    ink.set_shader_parameter("impression",viewport.get_texture())
    ink.set_shader_parameter("leaf",float(index))
    material_override=ink
    var side:=1. if index==1 else -1.
    pin=Transform3D(Basis(Vector3.BACK,-.055*side),Vector3(side*.333,-side*.029,.072))
    transform=pin
    shade=MeshInstance3D.new()
    get_parent().add_child(shade)
    shade.mesh=mesh
    shade.material_override=_color(Color("34181d"))
    shade.transform=pin
    shade.scale=Vector3(1.013,1.019,.045)
    shade.position+=Vector3(.017,-.021,-.023)
    var tack:=Node3D.new()
    get_parent().add_child(tack)
    tack.position=pin*Vector3(0,SIZE.y*.451,.003)
    _disc(tack,.024,.010,0.,Color("5f341d"))
    _disc(tack,.020,.017,.01,Color("d18a37"))
    _disc(tack,.014,.008,.022,Color("ffdb7b"))

func _color(tint: Color) -> StandardMaterial3D:
    var result:=StandardMaterial3D.new()
    result.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    result.albedo_color=tint
    return result

func _disc(parent: Node3D,r: float,h: float,z: float,tint: Color) -> void:
    var disk:=MeshInstance3D.new()
    var cylinder:=CylinderMesh.new()
    cylinder.radial_segments=14
    cylinder.rings=1
    cylinder.top_radius=r*.93
    cylinder.bottom_radius=r
    cylinder.height=h
    disk.mesh=cylinder
    disk.material_override=_color(tint)
    parent.add_child(disk)
    disk.position.z=z
    disk.rotation.x=PI*.5

func _point(uv: Vector2) -> Vector3:
    var p:=(uv-Vector2(.5,.5))*SIZE*Vector2(1,-1)
    var curl:=pow(uv.y,8.)*(.036+.022*cos(uv.x*7.+sheet))
    curl+=pow(absf(p.x)/.294,7.)*.034*pow(1.-uv.y,4.)
    var wave:=.006*sin(uv.x*11.+uv.y*2.)+.007*sin(uv.y*12.)*uv.y
    return Vector3(p.x,p.y+curl*.33,curl+wave)

func _paper() -> ArrayMesh:
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var rng:=RandomNumberGenerator.new()
    rng.seed=332+sheet
    for j in GRID.y+1:
        for i in GRID.x+1:
            var uv:=Vector2(i,j)/Vector2(GRID)
            var p:=_point(uv)
            if i==0 or i==GRID.x: p.x+=rng.randf_range(-.004,.004)
            if j==0 or j==GRID.y: p.y+=rng.randf_range(-.004,.004)
            if j==GRID.y and (i==5+sheet or i==26+sheet): p.y+=.015
            surface.set_uv(uv)
            surface.set_normal(Vector3.BACK)
            surface.add_vertex(p)
            if i>0 and j>0:
                var n:=j*(GRID.x+1)+i
                for index in [n-GRID.x-2,n-GRID.x-1,n,n,n-1,n-GRID.x-2]:
                    surface.add_index(index)
    return surface.commit()

func corners(view: Camera3D) -> PackedVector2Array:
    var points:=PackedVector2Array()
    for corner: Vector2 in [Vector2(-1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
        var p:=corner*SIZE*.5
        points.append(view.unproject_position(global_transform*Vector3(p.x,p.y,.008)))
    return points
