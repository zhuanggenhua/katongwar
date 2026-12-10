extends "res://tools/build_battlefield.gd"
## 东门首段：沿横向道路由城内展开到城外。场景由本工具和布局资源重建。

const LAYOUT: BattlefieldLayout = preload("res://data/walled_town.tres")
const STREETS: GDScript = preload("res://tools/creek_street_tiles.gd")
const OCCUPATION: GDScript = preload("res://scripts/arrow_tower.gd")
const RESIDENT: PackedScene = preload("res://scenes/units/village_resident.tscn")
const SENTRY: PackedScene = preload("res://scenes/units/village_sentry.tscn")
const INN: PackedScene = preload("res://scenes/village/wayside_inn.tscn")
const FORGE: PackedScene = preload("res://scenes/village/forge.tscn")
const HERBALIST: PackedScene = preload("res://scenes/village/herbalist.tscn")
const HOUSE: PackedScene = preload("res://scenes/village/thatch_house.tscn")
const SHED: PackedScene = preload("res://scenes/village/timber_shed.tscn")
const GATE_POINT: Vector2 = Vector2(-938,0)
const WALL_X: float = -938.0
const WALL_SCALE: float = 0.3
const WALL_TILE_START: int = 98
const WALL_TILE_HEIGHT: int = 238
## 九个驻位的半幅164，加52高度投影和20端部净距，需要至少472长的实体墙段。
const WALL_TILE_COUNT: int = 7
const WALL_SPAN: float = WALL_TILE_HEIGHT*WALL_SCALE*WALL_TILE_COUNT

var dirt: STREETS = STREETS.new(12.0)
var stone: STREETS = STREETS.new(13.0)

func build() -> void:
    var gate_scene: PackedScene = _pack_component(_gate_component(),"res://scenes/fortifications/city_gate.tscn")
    var wall_scene: PackedScene = _pack_component(_wall_component(),"res://scenes/fortifications/east_curtain.tscn")
    var town: LegionBattlefield = LegionBattlefield.new()
    town.name = "WalledTown"
    town.layout = LAYOUT
    town.draw_river_ripples = false
    town.y_sort_enabled = true
    map_root = town
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256,256)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Field.png"),0)
    ground_tiles(tiles,LAYOUT.bounds.grow(128.0))
    scenery = _container("Scenery",town,true)
    _streets()
    _defenses(gate_scene,wall_scene)
    _town_edge()
    _approach_country()
    _visitors()
    var packed: PackedScene = PackedScene.new()
    var error: Error = packed.pack(town)
    if error == OK:
        error = ResourceSaver.save(packed,"res://scenes/walled_town.tscn")
    town.free()
    quit(error)

func _pack_component(component: Node2D, path: String) -> PackedScene:
    for child: Node in component.find_children("*","",true,false):
        child.owner = component
    var scene: PackedScene = PackedScene.new()
    assert(scene.pack(component) == OK,"城防部件无法打包")
    assert(ResourceSaver.save(scene,path) == OK,"城防部件无法保存")
    component.free()
    # 重新从正式路径取得PackedScene，使地图保存为可编辑的部件实例。
    return ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_REPLACE) as PackedScene

func _gate_component() -> SiegeGate:
    var gate: SiegeGate = SiegeGate.new()
    gate.name = "CityGate"
    gate.passable_size = Vector2(164,144)
    gate.passage_direction = Vector2.RIGHT
    gate.interaction_area = Rect2(-110,-170,220,340)
    var masonry: Sprite2D = Sprite2D.new()
    masonry.name = "StaticMasonry"
    var sheet: Texture2D = load("res://assets/fortifications/east_gate_masonry.png")
    var body: AtlasTexture = AtlasTexture.new()
    body.atlas = sheet
    body.region = Rect2(0,98,724,1892)
    body.filter_clip = true
    masonry.texture = body
    masonry.scale = Vector2.ONE*WALL_SCALE
    masonry.position.y = 0.9
    gate.add_child(masonry)
    var opened: AtlasTexture = AtlasTexture.new()
    opened.atlas = sheet
    # 母图透明边缘作收起状态；石体始终保留同一个节点与贴图。
    opened.region = Rect2(0,0,1,1)
    opened.filter_clip = true
    var closed: Texture2D = load("res://assets/fortifications/east_gate_barrier.png")
    var appearance: Sprite2D = Sprite2D.new()
    appearance.name = "Appearance"
    appearance.position = Vector2(35,0)
    appearance.scale = Vector2.ONE*0.1
    appearance.texture = opened
    gate.add_child(appearance)
    gate.appearance = appearance
    gate.open_texture = opened
    gate.closed_texture = closed
    for side: int in [-1,1]:
        var pier: Sprite2D = Sprite2D.new()
        pier.name = "NorthPier" if side < 0 else "SouthPier"
        pier.position = Vector2(0,-177.9 if side < 0 else 178.8)
        pier.set_meta(&"footprint",Vector2(164,210.0 if side < 0 else 211.8))
        pier.add_to_group(&"map_obstacle",true)
        gate.add_child(pier)
    return gate

func _wall_component() -> Sprite2D:
    var wall: OCCUPATION = OCCUPATION.new()
    wall.name = "EastCurtain"
    wall.deck_height = 52.0
    wall.entrance_offset = Vector2(-108,0)
    wall.staging_offset = Vector2(-195,0)
    wall.interaction_area = Rect2(-82,-WALL_SPAN*0.5,164,WALL_SPAN)
    wall.set_meta(&"footprint",Vector2(154,WALL_SPAN+1.0))
    wall.set_meta(&"fortification_name","城墙")
    wall.add_to_group(&"map_obstacle",true)
    var seats: PackedVector2Array = PackedVector2Array()
    for index: int in 9:
        seats.append(Vector2(-14,float(index-4)*41.0+wall.deck_height))
    wall.deck_slots = seats
    var strip: AtlasTexture = AtlasTexture.new()
    strip.atlas = load("res://assets/fortifications/east_gate_masonry.png")
    # 与门体共用母图，切口位于同相位石块内部，避免另图拼接的尺度变化。
    strip.region = Rect2(0,WALL_TILE_START,724,WALL_TILE_HEIGHT)
    strip.filter_clip = true
    for index: int in WALL_TILE_COUNT:
        var art: Sprite2D = Sprite2D.new()
        art.name = "MasonryAndWalkway"+str(index)
        art.texture = strip
        art.scale = Vector2.ONE*WALL_SCALE
        art.position.y = -WALL_SPAN*0.5+(float(index)+0.5)*float(WALL_TILE_HEIGHT)*WALL_SCALE
        wall.add_child(art)
    return wall

func _streets() -> void:
    dirt.lane(PackedVector2Array([Vector2(-3400,0),Vector2(-2200,0),GATE_POINT,Vector2(900,0),Vector2(2300,-55),Vector2(3700,35),Vector2(5350,20)]),210.0)
    for entrance: Vector2 in [Vector2(-2800,-230),Vector2(-2370,-230),Vector2(-1960,-185),Vector2(-1540,-230)]:
        dirt.lane(PackedVector2Array([entrance,Vector2(entrance.x,-55)]),66.0)
    dirt.lane(PackedVector2Array([Vector2(-2820,-120),Vector2(-2820,-375),Vector2(-1550,-375),Vector2(-1550,-120)]),82.0)
    dirt.lane(PackedVector2Array([Vector2(-2550,100),Vector2(-2450,590),Vector2(-1780,590),Vector2(-1430,180)]),96.0)
    dirt.lane(PackedVector2Array([Vector2(2700,-35),Vector2(3120,-430),Vector2(4050,-490)]),108.0)
    dirt.court(PackedVector2Array([Vector2(-1670,-230),Vector2(-1150,-230),Vector2(-1090,190),Vector2(-1660,240)]))
    dirt.court(PackedVector2Array([Vector2(-780,-190),Vector2(-370,-200),Vector2(-230,200),Vector2(-760,230)]))
    stone.lane(PackedVector2Array([Vector2(-1170,0),GATE_POINT,Vector2(-650,0)]),155.0)
    stone.court(PackedVector2Array([Vector2(-2450,-193),Vector2(-2110,-193),Vector2(-2090,-118),Vector2(-2470,-118)]))
    own(dirt.layer(load("res://assets/world/tiles/Forest_Road.png"),false,"TownAndCountryRoad",-101),map_root)
    var paving: MeshInstance2D = stone.layer(load("res://assets/world/tiles/Cobblestone.png"),true,"GatePaving",-99)
    (paving.material as ShaderMaterial).set_shader_parameter("paved_opacity",0.78)
    own(paving,map_root)

func _defenses(gate_scene: PackedScene, wall_scene: PackedScene) -> void:
    var walls: Node2D = _container("Fortifications",scenery,true)
    var gate: SiegeGate = gate_scene.instantiate() as SiegeGate
    gate.name = "MainGate"
    gate.position = GATE_POINT
    own(gate,walls)
    for side: int in [-1,1]:
        var remaining: float = -282.9-LAYOUT.bounds.position.y if side < 0 else LAYOUT.bounds.end.y-284.7
        for index: int in ceili(remaining/WALL_SPAN):
            var wall: Sprite2D = wall_scene.instantiate() as Sprite2D
            wall.name = ("NorthCurtain" if side < 0 else "SouthCurtain")+str(index)
            wall.position = Vector2(WALL_X,(-282.9-WALL_SPAN*0.5-float(index)*WALL_SPAN) if side < 0 else (284.7+WALL_SPAN*0.5+float(index)*WALL_SPAN))
            # 地图边缘的截断段只作城墙；可交互驻段必须整段位于实际地图内。
            var footprint: Rect2 = Rect2(wall.position-Vector2(77,WALL_SPAN*0.5),Vector2(154,WALL_SPAN))
            if LAYOUT.bounds.encloses(footprint):
                wall.add_to_group(&"arrow_tower",true)
            own(wall,walls)

func _town_edge() -> void:
    _building(Vector2(-2800,-264),INN,1.0)
    _building(Vector2(-2370,-266),HOUSE,1.0)
    house(Vector2(-1960,-266),HousePreset.FRONT_BLUE,1.0)
    _building(Vector2(-1540,-264),FORGE,1.0)
    _building(Vector2(-2520,-870),HERBALIST,1.0)
    _building(Vector2(-2070,-870),HOUSE,1.0)
    _building(Vector2(-1710,460),SHED,1.0)
    prop("TownWell",Vector2(-2155,-166),71.0,Vector2(54,40),scenery,"res://assets/world/props/Well_01.png")
    prop("MerchantCanopy",Vector2(-2340,-166),85.0,Vector2(66,42),scenery,"res://assets/world/buildings/PopUpTent_04.png")
    prop("SmithCasks",Vector2(-1455,-215),39.0,Vector2(27,19),scenery,"res://assets/world/props/Ork_01_Close.png")
    prop("YardCart",Vector2(-1830,453),58.0,Vector2(40,24),scenery,"res://assets/world/props/Carriage_01.png")
    prop("YardCrates",Vector2(-1640,495),43.0,Vector2(34,26),scenery,"res://assets/world/props/Box_03.png")
    field_rows("TownGarden",Vector2(-2350,540),Vector2(280,116),0.0,Color("887654"),Color("a89d67"))
    fence_run("GardenBack",Vector2(-2350,423),5)
    for point: Vector2 in [Vector2(-3010,-1020),Vector2(-1250,-1100),Vector2(-2940,1090),Vector2(-1440,1030)]:
        place_woods(point,"TownGrove"+str(serial),Vector2(230,170))

func _approach_country() -> void:
    for point: Vector2 in [Vector2(-230,-1110),Vector2(800,-1210),Vector2(1760,-1170),Vector2(2810,-1160),Vector2(3780,-1160),Vector2(4860,-1170),Vector2(-150,1140),Vector2(960,1190),Vector2(2030,1130),Vector2(3240,1160),Vector2(4370,1190)]:
        place_woods(point,"CountryGrove"+str(serial),Vector2(300,200))
    place_woods(Vector2(2700,610),"FieldCopse",Vector2(280,190))
    field_rows("OuterCrops",Vector2(3430,-780),Vector2(520,180),0.0,Color("96815d"),Color("b8a868"))
    prop("WaysideTent",Vector2(4140,-510),140.0,Vector2(106,68),scenery,"res://assets/world/buildings/PopUpTent_04.png")
    prop("WaysideCart",Vector2(4350,-480),65.0,Vector2(44,27),scenery,"res://assets/world/props/Carriage_01.png")
    for point: Vector2 in [Vector2(760,730),Vector2(1940,-790),Vector2(3740,660),Vector2(4670,-700)]:
        prop("FieldStone",point,29.0,Vector2(24,16),scenery,"res://assets/world/nature/Stone_02_Gray.png")

func _building(point: Vector2, scene: PackedScene, size: float) -> void:
    var lot: Node2D = scene.instantiate() as Node2D
    lot.position = point
    lot.scale = Vector2.ONE*size
    lot.name = str(lot.name)+str(serial)
    serial += 1
    own(lot,scenery)
    var footprint: Rect2 = Rect2(-88,-87,176,84)
    match scene:
        INN: footprint = Rect2(-146,-94,296,94)
        FORGE: footprint = Rect2(-94.5,-98,189,102)
        HERBALIST: footprint = Rect2(-119,-108,204,110)
        SHED: footprint = Rect2(-132,-67,264,78)
    _house_footprint(footprint.get_center(),footprint.size,lot)

func _container(node_name: String, parent: Node2D, sorted: bool = false) -> Node2D:
    var node: Node2D = Node2D.new()
    node.name = node_name
    node.y_sort_enabled = sorted
    own(node,parent)
    return node

func _visitors() -> void:
    var points: Node2D = _container("VillagePoints",map_root)
    var positions: Dictionary[StringName,Vector2] = {&"Arrival":Vector2(-640,20),&"Guard":Vector2(-475,210),&"Merchant":Vector2(-2340,-116),&"Well":Vector2(-2155,-116)}
    for point_name: StringName in positions:
        var marker: Marker2D = Marker2D.new()
        marker.name = point_name
        marker.position = positions[point_name]
        own(marker,points)
    var people: Node2D = _container("Residents",map_root,true)
    _resident(people,"Guard",SENTRY,positions[&"Guard"],positions[&"Guard"],Vector2(-1350,90))
    _resident(people,"Merchant",RESIDENT,positions[&"Merchant"],Vector2(-2290,-116),Vector2(-2400,-340))
    _resident(people,"Smith",RESIDENT,Vector2(-1500,-185),Vector2(-1440,-185),Vector2(-1540,-380))
    _resident(people,"WaterCarrier",RESIDENT,Vector2(-2070,-120),Vector2(-2020,-120),Vector2(-2070,-460))
    _resident(people,"GateWatch",SENTRY,Vector2(-1230,220),Vector2(-1160,220),Vector2(-1410,80))

func _resident(parent: Node2D, node_name: String, scene: PackedScene, point: Vector2, stop: Vector2, refuge: Vector2) -> void:
    var resident: VillageResident = scene.instantiate() as VillageResident
    resident.name = node_name
    resident.position = point
    resident.work_route = PackedVector2Array([point,stop]) if point != stop else PackedVector2Array([point])
    resident.alarm_destination = refuge
    own(resident,parent)
