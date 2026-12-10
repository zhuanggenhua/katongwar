extends SceneTree
## 唯一地图作者源。UV来自官方map-maker可见画布的图面测量，非作者世界坐标。

const DEST: String = "res://experiments/smm_reference/"
const WORLD: Rect2 = Rect2(-90,-60,180,120)
const GROUP: StringName = &"smm_reference_static_geometry"
const RIVER: Array[Vector2] = [Vector2(0.32,0.10),Vector2(0.37,0.25),Vector2(0.29,0.42),Vector2(0.22,0.61),Vector2(0.27,0.76),Vector2(0.36,0.96),Vector2(0.34,1.15)]
const RIVER_CAP: Vector2 = Vector2(-32.4,-48.0)
var scene: Node3D
var region: NavigationRegion3D
var objects: Node3D
var dirt_polygons: Array[PackedVector2Array] = []
var stone_material: ShaderMaterial

func _initialize() -> void:
    call_deferred(&"build")

func build() -> void:
    scene = Node3D.new()
    scene.name = "ReferenceBattlefield"
    scene.set_meta(&"reference_image","https://sendmoremen.com/assets/ui/map-maker.jpg")
    scene.set_meta(&"layout_contract","画布x328..1919/y0..1027的UV到XZ线性近似；不是作者世界坐标")
    root.add_child(scene)
    region = NavigationRegion3D.new()
    region.name = "NavigationRegion3D"
    scene.add_child(region)
    var nav: NavigationMesh = NavigationMesh.new()
    nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    nav.geometry_collision_mask = 1
    nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
    nav.geometry_source_group_name = GROUP
    nav.cell_size = 0.25
    nav.cell_height = 0.25
    nav.agent_height = 2.0
    nav.agent_radius = 0.5
    nav.agent_max_climb = 0.25
    nav.agent_max_slope = 36.0
    nav.filter_baking_aabb = AABB(Vector3(-90,-7,-60),Vector3(180,20,120))
    region.navigation_mesh = nav
    _ground_layout()
    _terrain()
    _river()
    objects = Node3D.new()
    objects.name = "ReferenceObjects"
    region.add_child(objects)
    _props()
    _ruins()
    var units: Node3D = Node3D.new()
    units.name = "UnitsRoot"
    scene.add_child(units)
    _environment()
    _own(scene)
    await physics_frame
    await process_frame
    region.bake_navigation_mesh(false)
    await process_frame
    _own(scene)
    var packed: PackedScene = PackedScene.new()
    assert(packed.pack(scene)==OK)
    assert(ResourceSaver.save(packed,DEST+"battlefield.tscn")==OK)
    print("BUILT ",DEST,"battlefield.tscn polygons ",nav.get_polygon_count())
    scene.queue_free()
    await process_frame
    await process_frame
    quit()

func _point(uv: Vector2) -> Vector3:
    var xz: Vector2 = WORLD.position+uv*WORLD.size
    return Vector3(xz.x,_height(xz.x,xz.y),xz.y)

func _center_x(z: float) -> float:
    var v: float = (z+60.0)/120.0
    if v < RIVER[0].y:
        return RIVER_CAP.x
    if v > RIVER[-1].y:
        return WORLD.position.x+(RIVER[-1].x+(v-RIVER[-1].y)*(RIVER[-1].x-RIVER[-2].x)/(RIVER[-1].y-RIVER[-2].y))*WORLD.size.x
    var segment: int = 0
    while segment < RIVER.size()-2 and v > RIVER[segment+1].y:
        segment += 1
    var t: float = clampf((v-RIVER[segment].y)/(RIVER[segment+1].y-RIVER[segment].y),0.0,1.0)
    var a: float = RIVER[maxi(0,segment-1)].x
    var b: float = RIVER[segment].x
    var c: float = RIVER[segment+1].x
    var d: float = RIVER[mini(RIVER.size()-1,segment+2)].x
    if segment == 0:
        a = c
    var u: float = 0.5*((2.0*b)+(-a+c)*t+(2.0*a-5.0*b+4.0*c-d)*t*t+(-a+3.0*b-3.0*c+d)*t*t*t)
    return WORLD.position.x+u*WORLD.size.x

func _half_width(z: float) -> float:
    return lerpf(8.4,8.2+0.8*sin(z*0.041+1.2),smoothstep(RIVER_CAP.y,RIVER_CAP.y+18.0,z))

func _river_distance(x: float,z: float) -> float:
    if z < RIVER_CAP.y:
        return Vector2(x-RIVER_CAP.x,z-RIVER_CAP.y).length()-_half_width(RIVER_CAP.y)
    return absf(x-_center_x(z))-_half_width(z)

func _height(x: float,z: float) -> float:
    var edge: float = maxf(absf(x)/90.0,absf(z)/60.0)
    var rise: float = smoothstep(0.76,1.0,edge)*(1.2+0.75*sin(x*0.042+z*0.037))
    var mound: float = 1.4*exp(-pow((x-8.0)/14.0,2.0)-pow((z-31.0)/10.0,2.0))
    var distance: float = _river_distance(x,z)
    var channel: float = 1.0-smoothstep(-2.7,0.3,distance)
    return lerpf(rise+mound,-4.0,channel)

func _ground_layout() -> void:
    # 大褐地区域按同一参考图的轮廓收口，细边扰动只作用于功能mask。
    dirt_polygons = [
        PackedVector2Array([Vector2(.41,-.03),Vector2(.98,-.03),Vector2(.99,.21),Vector2(.85,.25),Vector2(.86,.40),Vector2(.71,.39),Vector2(.64,.46),Vector2(.59,.40),Vector2(.62,.29),Vector2(.56,.22),Vector2(.49,.18)]),
        PackedVector2Array([Vector2(-.03,.45),Vector2(.10,.40),Vector2(.20,.48),Vector2(.16,.61),Vector2(.14,.78),Vector2(.05,.85),Vector2(-.03,.81)]),
        PackedVector2Array([Vector2(.02,-.02),Vector2(.18,-.02),Vector2(.17,.055),Vector2(.10,.075),Vector2(.035,.04)]),
        PackedVector2Array([Vector2(.47,.44),Vector2(.56,.43),Vector2(.57,.49),Vector2(.50,.50),Vector2(.44,.47)]),
        PackedVector2Array([Vector2(.68,.43),Vector2(.88,.43),Vector2(.95,.56),Vector2(.88,.67),Vector2(.78,.64),Vector2(.76,.52)]),
        PackedVector2Array([Vector2(.41,.67),Vector2(.45,.65),Vector2(.48,.74),Vector2(.45,.83),Vector2(.42,.79)]),
        PackedVector2Array([Vector2(.60,.72),Vector2(.67,.70),Vector2(.72,.83),Vector2(.70,.92),Vector2(.65,.89)]),
        PackedVector2Array([Vector2(.90,.72),Vector2(1.03,.71),Vector2(1.03,.92),Vector2(.95,.96),Vector2(.89,.87)])
    ]
    var image: Image = Image.create(512,384,false,Image.FORMAT_RGB8)
    for y: int in image.get_height():
        for x: int in image.get_width():
            var uv: Vector2 = Vector2(float(x)/511.0,float(y)/383.0)
            var ground: Vector2 = WORLD.position+uv*WORLD.size
            var waviness: float = sin(ground.x*.47+sin(ground.y*.36))*0.7+sin(ground.y*.91+ground.x*.31)*0.35
            var dirt: float = 0.0
            for polygon: PackedVector2Array in dirt_polygons:
                var distance: float = INF
                for edge: int in polygon.size():
                    var a: Vector2 = polygon[edge]*WORLD.size
                    var b: Vector2 = polygon[(edge+1)%polygon.size()]*WORLD.size
                    distance = minf(distance,(uv*WORLD.size).distance_to(Geometry2D.get_closest_point_to_segment(uv*WORLD.size,a,b)))
                if not Geometry2D.is_point_in_polygon(uv,polygon):
                    distance = -distance
                dirt = maxf(dirt,smoothstep(-0.8,0.8,distance+waviness))
            var bank_distance: float = _river_distance(ground.x,ground.y)
            var bank: float = 1.0-smoothstep(-0.3,1.6,absf(bank_distance+0.8))
            var shade: float = (0.5+0.5*sin(ground.x*.08+sin(ground.y*.11)))*0.6
            image.set_pixel(x,y,Color(dirt,shade,bank))
    assert(image.save_png(DEST+"layout_mask.png")==OK)

func _terrain() -> void:
    var terrain: MeshInstance3D = MeshInstance3D.new()
    terrain.name = "SculptedTerrain"
    var surface: SurfaceTool = SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for row: int in 60:
        for column: int in 90:
            var x: float = -90.0+float(column)*2.0
            var z: float = -60.0+float(row)*2.0
            var a: Vector3 = Vector3(x,_height(x,z),z)
            var b: Vector3 = Vector3(x+2.0,_height(x+2.0,z),z)
            var c: Vector3 = Vector3(x,_height(x,z+2.0),z+2.0)
            var d: Vector3 = Vector3(x+2.0,_height(x+2.0,z+2.0),z+2.0)
            for vertex: Vector3 in [a,b,c,b,d,c]:
                surface.add_vertex(vertex)
    surface.generate_normals()
    terrain.mesh = surface.commit()
    var material: ShaderMaterial = ShaderMaterial.new()
    material.shader = load(DEST+"ground.gdshader")
    material.set_shader_parameter("field_atlas",load("res://assets/world/tiles/Forest_Field.png"))
    material.set_shader_parameter("road_atlas",load("res://assets/world/tiles/Forest_Road.png"))
    material.set_shader_parameter("layout_mask",ImageTexture.create_from_image(Image.load_from_file(DEST+"layout_mask.png")))
    terrain.material_override = material
    terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    region.add_child(terrain)
    terrain.create_trimesh_collision()
    var body: StaticBody3D = terrain.get_child(0) as StaticBody3D
    body.add_to_group(GROUP,true)
    body.collision_layer = 1
    body.collision_mask = 2
    _terrain_buffer(material)

func _terrain_buffer(material: ShaderMaterial) -> void:
    # 非战术远景裙边。参考区内的2m节点完整保留，外侧降细分且共边，不留地平直断口。
    var xs: PackedFloat32Array = PackedFloat32Array()
    var zs: PackedFloat32Array = PackedFloat32Array()
    for x: int in range(-360,-90,12):
        xs.append(float(x))
    for x: int in range(-90,91,2):
        xs.append(float(x))
    for x: int in range(96,361,12):
        xs.append(float(x))
    for z: int in range(-300,-60,12):
        zs.append(float(z))
    for z: int in range(-60,61,2):
        zs.append(float(z))
    for z: int in range(72,301,12):
        zs.append(float(z))
    var surface: SurfaceTool = SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for row: int in zs.size()-1:
        for column: int in xs.size()-1:
            var x: float = xs[column]
            var next_x: float = xs[column+1]
            var z: float = zs[row]
            var next_z: float = zs[row+1]
            if x >= -90.0 and next_x <= 90.0 and z >= -60.0 and next_z <= 60.0:
                continue
            for vertex: Vector3 in [Vector3(x,_height(x,z),z),Vector3(next_x,_height(next_x,z),z),Vector3(x,_height(x,next_z),next_z),Vector3(next_x,_height(next_x,z),z),Vector3(next_x,_height(next_x,next_z),next_z),Vector3(x,_height(x,next_z),next_z)]:
                surface.add_vertex(vertex)
    surface.generate_normals()
    var skirt: MeshInstance3D = MeshInstance3D.new()
    skirt.name = "DistantTerrainBuffer"
    skirt.mesh = surface.commit()
    skirt.material_override = material
    skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    skirt.set_meta(&"scope","真实低细分远景地表X±360/Z±300；不是可行走战术区域，不含新增设施")
    region.add_child(skirt)

func _river() -> void:
    var water: MeshInstance3D = MeshInstance3D.new()
    water.name = "S_RiverWater"
    region.add_child(water)
    var surface: SurfaceTool = SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var left: PackedVector3Array = PackedVector3Array()
    var right: PackedVector3Array = PackedVector3Array()
    var sections: Array[PackedVector3Array] = _river_sections(0.5)
    left = sections[0]
    right = sections[1]
    for index: int in left.size()-1:
        if index > 0:
            for vertex: Vector3 in [left[index],right[index],left[index+1]]:
                surface.add_vertex(vertex)
        for vertex: Vector3 in [right[index],right[index+1],left[index+1]]:
            surface.add_vertex(vertex)
    surface.generate_normals()
    water.mesh = surface.commit()
    var material: ShaderMaterial = ShaderMaterial.new()
    material.shader = load(DEST+"water.gdshader")
    material.set_shader_parameter("field_atlas",load("res://assets/world/tiles/Forest_Field.png"))
    water.material_override = material
    water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var obstacle: NavigationObstacle3D = NavigationObstacle3D.new()
    obstacle.name = "UnwalkableRiver"
    obstacle.position.y = -5.0
    obstacle.height = 12.0
    obstacle.avoidance_enabled = false
    obstacle.affect_navigation_mesh = true
    obstacle.carve_navigation_mesh = true
    var polygon: PackedVector3Array = PackedVector3Array()
    var exclusion: Array[PackedVector3Array] = _river_sections(-0.9)
    for point: Vector3 in exclusion[0]:
        polygon.append(Vector3(point.x,0,point.z))
    var exclusion_right: PackedVector3Array = exclusion[1]
    exclusion_right.reverse()
    # 顶端共用圆弧尖点一次，不重复成退化边。
    for index: int in exclusion_right.size()-1:
        var point: Vector3 = exclusion_right[index]
        polygon.append(Vector3(point.x,0,point.z))
    obstacle.vertices = polygon
    obstacle.add_to_group(GROUP,true)
    region.add_child(obstacle)

func _river_sections(inset: float) -> Array[PackedVector3Array]:
    # 图内北端是真实圆头，不通向背景；地形距离场、水面及导航排除共用同一圆心/半径。
    var left: PackedVector3Array = PackedVector3Array()
    var right: PackedVector3Array = PackedVector3Array()
    var radius: float = _half_width(RIVER_CAP.y)-inset
    for index: int in 17:
        var angle: float = float(index)*PI/32.0
        var z: float = RIVER_CAP.y-radius*cos(angle)
        var width: float = radius*sin(angle)
        left.append(Vector3(RIVER_CAP.x-width,-0.9,z))
        right.append(Vector3(RIVER_CAP.x+width,-0.9,z))
    for index: int in range(1,291):
        var z: float = RIVER_CAP.y+float(index)*1.2
        var width: float = _half_width(z)-inset
        var center: float = _center_x(z)
        left.append(Vector3(center-width,-0.9,z))
        right.append(Vector3(center+width,-0.9,z))
    return [left,right]

func _props() -> void:
    _billboard("Watchtower","Tower_01",Vector2(.65,.39),6.0,1.4)
    # 原图右上四针叶、右中八阔叶，保持数量和职责。
    for uv: Vector2 in [Vector2(.778,.306),Vector2(.818,.31),Vector2(.849,.285),Vector2(.835,.381)]:
        _billboard("Pine","Tree_17_Green",uv,6.8,.65)
    var grove: Array[Vector2] = [Vector2(.738,.485),Vector2(.786,.501),Vector2(.842,.536),Vector2(.895,.559),Vector2(.749,.565),Vector2(.817,.623),Vector2(.775,.655),Vector2(.716,.617)]
    var styles: Array[String] = ["Tree_03_Green","Tree_10_Green","Tree_13_Green"]
    for index: int in grove.size():
        _billboard("EastGrove",styles[index%3],grove[index],6.5+float(index%3)*.45,.7)
    for uv: Vector2 in [Vector2(.066,.478),Vector2(.116,.527),Vector2(.059,.586),Vector2(.448,.289),Vector2(.494,.352),Vector2(.703,.778)]:
        _billboard("BankTree","Tree_03_Green",uv,6.3,.7)
    for uv: Vector2 in [Vector2(.171,.435),Vector2(.143,.839),Vector2(.453,.339)]:
        _billboard("Stone","Stone_01_Gray",uv,1.6,.65)
    # 上部短横障碍：从原Woodfence atlas截取已有水平段，不含大门。
    var fence_texture: AtlasTexture = AtlasTexture.new()
    fence_texture.atlas = load("res://assets/world/tiles/Woodfence.png")
    fence_texture.region = Rect2(512,128,256,96)
    for index: int in 5:
        var point: Vector3 = _point(Vector2(.455+float(index)*.019,.462-float(index)*.001))
        var sprite: Sprite3D = Sprite3D.new()
        sprite.name = "ShortHorizontalFence_%d" % index
        sprite.texture = fence_texture
        sprite.pixel_size = .014
        sprite.centered = false
        sprite.offset = Vector2(-128,0)
        sprite.set_meta(&"source_foot_pixel",Vector2(128,96))
        sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        sprite.shaded = false
        sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
        sprite.position = point
        objects.add_child(sprite)
        _box_collision(sprite,Vector3(3.4,1.1,.6))

func _billboard(label: String,source: String,uv: Vector2,height: float,radius: float) -> void:
    var texture: Texture2D = load("res://assets/world/"+source+".png")
    var used: Rect2i = texture.get_image().get_used_rect()
    var sprite: Sprite3D = Sprite3D.new()
    sprite.name = label+"_%d" % objects.get_child_count()
    sprite.texture = texture
    sprite.pixel_size = height/float(used.size.y)
    sprite.centered = false
    # Sprite3D的quad正Y朝上：centered=false时底边是offset.y，顶边是offset.y+H。
    # 源非透明脚缘在foot_y，故局部脚高=(offset.y+H-foot_y)*pixel_size，必须恰为0。
    sprite.offset = Vector2(-used.get_center().x,used.end.y-texture.get_height())
    sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sprite.shaded = false
    sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
    sprite.position = _point(uv)
    sprite.set_meta(&"reference_uv",uv)
    sprite.set_meta(&"source_foot_pixel",Vector2(used.get_center().x,used.end.y))
    objects.add_child(sprite)
    var body: StaticBody3D = StaticBody3D.new()
    body.name = "TrunkCollision" if label.contains("Tree") or label.contains("Grove") or label=="Pine" else "FootprintCollision"
    body.collision_layer = 1
    body.collision_mask = 2
    body.add_to_group(GROUP,true)
    sprite.add_child(body)
    var collision: CollisionShape3D = CollisionShape3D.new()
    var shape: CylinderShape3D = CylinderShape3D.new()
    shape.radius = radius
    shape.height = minf(2.4,height*.72)
    collision.shape = shape
    collision.position.y = shape.height*.5
    body.add_child(collision)

func _ruins() -> void:
    stone_material = ShaderMaterial.new()
    stone_material.shader = load(DEST+"stone.gdshader")
    stone_material.set_shader_parameter("source_stone",load("res://assets/world/nature/Stone_01_Gray.png"))
    var pieces: Array[PackedVector2Array] = [
        PackedVector2Array([Vector2(.482,.603),Vector2(.482,.659),Vector2(.511,.659)]),
        PackedVector2Array([Vector2(.502,.599),Vector2(.524,.599),Vector2(.524,.65)]),
        PackedVector2Array([Vector2(.536,.569),Vector2(.558,.569),Vector2(.558,.628),Vector2(.549,.628)]),
        PackedVector2Array([Vector2(.575,.59),Vector2(.601,.59),Vector2(.604,.646),Vector2(.579,.646)]),
        PackedVector2Array([Vector2(.532,.63),Vector2(.532,.665),Vector2(.506,.665)]),
        PackedVector2Array([Vector2(.492,.546),Vector2(.617,.681)])
    ]
    for line: PackedVector2Array in pieces:
        for index: int in line.size()-1:
            _stone_wall(_point(line[index]),_point(line[index+1]),1.25)
    # 原图此处是深绿低矮连续块列，只称绿篱式障碍，不擅自认定为石墙或附加战术效果。
    for index: int in 20:
        var t: float = float(index)/19.0
        _billboard("GreenHedge","Bush_02_Green",Vector2(.437+.027*t,.681+.275*t),1.6,.9)
    for index: int in 7:
        _billboard("RuinRubble","Stone_05_Gray",Vector2(.487+float(index%3)*.017,.62+float(index/3)*.02),.65,.25)

func _stone_wall(a: Vector3,b: Vector3,height: float) -> void:
    var wall: MeshInstance3D = MeshInstance3D.new()
    wall.name = "ReferenceRuinWall_%d" % objects.get_child_count()
    var mesh: BoxMesh = BoxMesh.new()
    mesh.size = Vector3(.62,height,Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z)))
    wall.mesh = mesh
    wall.material_override = stone_material
    wall.position = (a+b)*.5+Vector3.UP*height*.5
    wall.rotation.y = atan2(b.x-a.x,b.z-a.z)
    wall.set_meta(&"adaptation","官方残墙线段的简单真实几何；材质采LayerLab原Stone_01内部，非楼房替代")
    objects.add_child(wall)
    _box_collision(wall,mesh.size,false)

func _box_collision(parent: Node3D,size: Vector3,grounded: bool = true) -> void:
    var body: StaticBody3D = StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 2
    body.add_to_group(GROUP,true)
    parent.add_child(body)
    var collision: CollisionShape3D = CollisionShape3D.new()
    var shape: BoxShape3D = BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    collision.position.y = size.y*.5 if grounded else 0.0
    body.add_child(collision)

func _environment() -> void:
    var environment: WorldEnvironment = WorldEnvironment.new()
    environment.name = "WorldEnvironment"
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color("587c53")
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color.WHITE
    environment.environment.ambient_light_energy = .50
    scene.add_child(environment)
    var sun: DirectionalLight3D = DirectionalLight3D.new()
    sun.name = "Sun"
    sun.rotation_degrees = Vector3(-62,-32,0)
    sun.light_energy = .25
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 180.0
    scene.add_child(sun)

func _own(node: Node) -> void:
    for child: Node in node.get_children():
        child.owner = scene
        _own(child)
