extends SceneTree
## 作者入口：只实例化原KayKit场景，保存可编辑的正式3D关卡。

const SOURCE: String = "res://assets/full3d/medieval/Assets/gltf/"
const OUTPUT: String = "res://experiments/full3d/battlefield.tscn"
const GATE_SCRIPT: Script = preload("res://experiments/full3d/full_3d_gate.gd")
const TERRAIN_SCALE: float = 2.0
const STRUCTURE_SCALE: float = 8.0

var scene: Node3D
var region: NavigationRegion3D

func _initialize() -> void:
    call_deferred(&"build")

func build() -> void:
    scene = Node3D.new()
    scene.name = "Battlefield3D"
    root.add_child(scene)
    region = NavigationRegion3D.new()
    region.name = "NavigationRegion3D"
    scene.add_child(region)
    var navigation: NavigationMesh = NavigationMesh.new()
    navigation.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    navigation.geometry_collision_mask = 1
    # 导入场景的子节点owner不同；显式物理组保证保存再载入后仍解析全部原碰撞。
    navigation.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_EXPLICIT
    navigation.geometry_source_group_name = &"full3d_battlefield_geometry"
    navigation.cell_size = 0.25
    navigation.cell_height = 0.25
    navigation.agent_height = 2.0
    navigation.agent_radius = 0.5
    navigation.agent_max_climb = 0.25
    navigation.agent_max_slope = 35.0
    navigation.filter_baking_aabb = AABB(Vector3(-60,-2,-36),Vector3(120,20,72))
    region.navigation_mesh = navigation
    _ground()
    _structures()
    var units: Node3D = Node3D.new()
    units.name = "UnitsRoot"
    scene.add_child(units)
    _environment()
    _own(scene)
    # 物理碰撞进入场景树后同步烘焙，保存的导航资源即可直接消费。
    await physics_frame
    region.bake_navigation_mesh(false)
    await process_frame
    _own(scene)
    var packed: PackedScene = PackedScene.new()
    assert(packed.pack(scene)==OK,"无法打包3D关卡")
    assert(ResourceSaver.save(packed,OUTPUT)==OK,"无法保存3D关卡")
    print("BUILT ",OUTPUT," polygons ",navigation.get_polygon_count())
    quit()

func _ground() -> void:
    var ground: Node3D = Node3D.new()
    ground.name = "Ground"
    region.add_child(ground)
    # 大片原草地顶面覆盖战场，边沿在镜头之外，避免把瓦片接缝变成棋盘。
    var grass: Node3D = _model("tiles/base/hex_grass",ground,Vector3(0,-0.03,0),1.0)
    grass.name = "ContinuousGrass"
    grass.scale = Vector3(95,1,95)
    # 六角草地和道路仅是原模型的美术组织；不定义格子玩法。
    for column: int in range(-15,16):
        # 原路床是Y=-.05、草边是0。浅层缩放后把路床放在物理地面之上2mm，
        # 不能只按AABB最高点铺路，否则连续草面会盖住真正的凹陷土路。
        var tile: Node3D = _model("tiles/roads/hex_road_A",ground,Vector3(float(column)*4.0,0.012,0),TERRAIN_SCALE)
        tile.scale = Vector3(2.0,0.2,8.0)
        tile.name = "Road_%d" % column
        _use_original_road_top(tile)
    # 平地只接收建筑/人物阴影；厘米级瓦片倒角不向同面投影，避免阴影精度形成三角网纹。
    for child: Node in ground.find_children("*","MeshInstance3D",true,false):
        (child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 原瓦片顶面都是Y=0；合并为一块等高物理地面，避免七百份同面接缝碰撞。
    var floor_body: StaticBody3D = StaticBody3D.new()
    floor_body.name = "TerrainCollision"
    floor_body.collision_layer = 1
    floor_body.add_to_group(&"full3d_battlefield_geometry",true)
    ground.add_child(floor_body)
    var collision: CollisionShape3D = CollisionShape3D.new()
    var box: BoxShape3D = BoxShape3D.new()
    box.size = Vector3(120,1,72)
    collision.shape = box
    collision.position.y = -0.5
    floor_body.add_child(collision)

func _use_original_road_top(tile: Node3D) -> void:
    # 原六角体含草边和凹路。连续平地只消费作者的土路顶面原三角形，
    # 不重新画路、不改UV/材质，也不修改缓存中的第三方ArrayMesh。
    var instance: MeshInstance3D = tile.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
    var original: Mesh = instance.mesh
    var arrays: Array = original.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var top_indices: PackedInt32Array = PackedInt32Array()
    for triangle: int in range(0,source_indices.size(),3):
        var is_road: bool = true
        for corner: int in 3:
            var vertex: int = source_indices[triangle+corner]
            if not is_equal_approx(vertices[vertex].y,-0.05) or normals[vertex].y < 0.99:
                is_road = false
        if is_road:
            top_indices.append_array(source_indices.slice(triangle,triangle+3))
    assert(not top_indices.is_empty(),"原道路缺少已核实的Y=-.05土路顶面")
    arrays[Mesh.ARRAY_INDEX] = top_indices
    var surface: ArrayMesh = ArrayMesh.new()
    surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    surface.surface_set_material(0,original.surface_get_material(0))
    instance.mesh = surface

func _structures() -> void:
    var structures: Node3D = Node3D.new()
    structures.name = "Structures"
    region.add_child(structures)
    var gate: Node3D = Node3D.new()
    gate.name = "MainGate"
    gate.set_script(GATE_SCRIPT)
    gate.set("navigation_region",region)
    var gate_model: Node3D = _model("buildings/neutral/wall_straight_gate",gate,Vector3.ZERO,STRUCTURE_SCALE)
    gate_model.name = "OriginalGateModel"
    gate_model.rotation.y = PI*0.5
    var left: Node3D = gate_model.find_child("wall_straight_gate_door_left",true,false) as Node3D
    var right: Node3D = gate_model.find_child("wall_straight_gate_door_right",true,false) as Node3D
    gate.set("left_leaf",left)
    gate.set("right_leaf",right)
    left.rotation.y = PI*0.5
    right.rotation.y = -PI*0.5
    _mesh_collisions(gate_model)
    structures.add_child(gate)
    # 墙端延伸到±120m，超出可移动镜头最大远景；可走/烘焙范围仍是120×72m。
    for index: int in range(-7,8):
        if index == 0:
            continue
        var wall: Node3D = _model("buildings/neutral/wall_straight",structures,Vector3(0,0,float(index)*16.0),STRUCTURE_SCALE)
        wall.name = "CurtainWall_%d" % index
        wall.rotation.y = PI*0.5
        _mesh_collisions(wall)
    # 建筑沿远端街沿，门内外的大块战斗地面不塞房屋。
    for point: Vector3 in [Vector3(-47,0,-17),Vector3(-47,0,17),Vector3(-35,0,-25)]:
        var house: Node3D = _model("buildings/blue/building_home_A_blue",structures,point,STRUCTURE_SCALE)
        house.rotation.y = 0.0 if point.z < 0.0 else PI
        _mesh_collisions(house)
    var tavern: Node3D = _model("buildings/blue/building_tavern_blue",structures,Vector3(-47,0,30),STRUCTURE_SCALE)
    tavern.rotation.y = PI
    _mesh_collisions(tavern)
    for point: Vector3 in [Vector3(34,0,-30),Vector3(47,0,28),Vector3(50,0,-24)]:
        var trees: Node3D = _model("decoration/nature/trees_A_large",structures,point,5.0)
        _mesh_collisions(trees)

func _model(source: String,parent: Node3D,point: Vector3,model_scale: float) -> Node3D:
    var original: PackedScene = load(SOURCE+source+".gltf") as PackedScene
    assert(original != null,"找不到原模型：%s" % source)
    var model: Node3D = original.instantiate() as Node3D
    # 输出完整可编辑作者节点；不把同一导入实例及其子网格同时重复序列化。
    # 原模型引用只由此工具维护，原网格/材质不修改。
    model.scene_file_path = ""
    parent.add_child(model)
    model.position = point
    model.scale = Vector3.ONE*model_scale
    return model

func _mesh_collisions(model: Node3D) -> void:
    # 原网格生成凹面静态碰撞，门框洞口不使用整个AABB堵住。
    for child: Node in model.find_children("*","MeshInstance3D",true,false):
        var mesh: MeshInstance3D = child as MeshInstance3D
        mesh.create_trimesh_collision()
        var body: StaticBody3D = mesh.get_child(mesh.get_child_count()-1) as StaticBody3D
        body.collision_layer = 1
        body.collision_mask = 2
        body.add_to_group(&"full3d_battlefield_geometry",true)

func _environment() -> void:
    var environment: WorldEnvironment = WorldEnvironment.new()
    environment.name = "WorldEnvironment"
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color("93bcc5")
    environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.environment.ambient_light_color = Color("fff5de")
    environment.environment.ambient_light_energy = 0.15
    scene.add_child(environment)
    var sun: DirectionalLight3D = DirectionalLight3D.new()
    sun.name = "Sun"
    sun.rotation_degrees = Vector3(-52,-28,0)
    sun.light_energy = 0.35
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 110.0
    scene.add_child(sun)

func _own(node: Node) -> void:
    for child: Node in node.get_children():
        child.owner = scene
        _own(child)
