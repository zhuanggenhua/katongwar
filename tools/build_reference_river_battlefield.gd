extends "res://tools/build_battlefield.gd"
## 地点沿用构图参考的相对位置，场景由项目原有美术组件搭建。

const SCENE_PATH: String = "res://scenes/reference_river_battlefield.tscn"
const ORIGIN: Vector2 = Vector2(490,570)
const SCALE: float = 2.5

func build() -> void:
    var map: LegionBattlefield = LegionBattlefield.new()
    map_root = map
    map_root.name = "ReferenceRiverBattlefield"
    map_root.y_sort_enabled = true
    var layout: BattlefieldLayout = _layout()
    map.layout = layout
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256,256)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Field.png"),0)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Road.png"),1)
    dirt_texture = load("res://assets/world/tiles/RoadSurface.png")
    if dirt_texture == null:
        push_error("缺少本地道路纹理，请先运行 tools/setup_local_assets.py")
        map_root.free()
        quit(ERR_FILE_NOT_FOUND)
        return

    var painting_bounds: Rect2 = layout.bounds.grow(96.0)
    ground_tiles(tiles,painting_bounds)
    riverbank(layout,painting_bounds)
    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    own(scenery,map_root)
    _roads(layout)
    stone_bridge(layout.crossings[0])
    _ford(tiles,layout.crossings[layout.ford_index])
    _village()
    _farms_and_woods()

    var packed: PackedScene = PackedScene.new()
    var error: Error = packed.pack(map_root)
    if error == OK:
        error = ResourceSaver.save(packed,SCENE_PATH)
    print("Reference river battlefield: ",error)
    map_root.free()
    quit(error)

func _world(pixel: Vector2) -> Vector2:
    return (pixel - ORIGIN) * SCALE + Vector2(0,96)

func _bounds(area: Rect2) -> Rect2:
    return Rect2(_world(area.position), area.size * SCALE)

func _layout() -> BattlefieldLayout:
    var layout: BattlefieldLayout = BattlefieldLayout.new()
    layout.bounds = _bounds(Rect2(Vector2.ZERO,Vector2(1672,941)))
    layout.river_half_width = 284.0
    for row: Vector3 in PackedVector3Array([
        Vector3(0,519,688), Vector3(58,492,656), Vector3(117,457,638),
        Vector3(158,421,637), Vector3(194,412,634), Vector3(236,389,598),
        Vector3(291,373,577), Vector3(345,379,546), Vector3(395,390,559),
        Vector3(446,404,572), Vector3(497,401,577), Vector3(535,404,594),
        Vector3(585,385,618), Vector3(633,373,632), Vector3(679,384,749),
        Vector3(725,414,772), Vector3(772,446,791), Vector3(820,471,816),
        Vector3(891,499,831), Vector3(941,519,847),
    ]):
        var left: Vector2 = _world(Vector2(row.y,row.x))
        var right: Vector2 = _world(Vector2(row.z,row.x))
        layout.river_banks.append(Vector3(left.y,left.x,right.x))
    layout.crossings = [_bounds(Rect2(360,547,260,53)),_bounds(Rect2(409,153,237,44))]
    layout.crossing_files = PackedInt32Array([3,2])
    layout.ford_index = 1
    layout.ford_approach = _world(Vector2(715,185))
    layout.deployment_zones = [_bounds(Rect2(662,209,634,384)), _bounds(Rect2(70,192,316,484))]
    for pixel: Vector2 in [
        Vector2(704,573),Vector2(757,224),Vector2(971,553),Vector2(1106,560),
        Vector2(290,554),Vector2(219,608),Vector2(191,560),Vector2(339,219),
    ]:
        layout.spawn_points.append(_world(pixel))
    layout.retreat_zones = [_bounds(Rect2(1535,473,113,72)),_bounds(Rect2(42,547,102,73))]
    layout.village_square = _bounds(Rect2(988,477,146,111))
    layout.capture_seconds = 20.0
    return layout

func _road(label: String, plan: PackedVector2Array, width: float) -> void:
    var points: PackedVector2Array = PackedVector2Array()
    for pixel: Vector2 in plan:
        points.append(_world(pixel))
    road(label,points,width)

func _roads(layout: BattlefieldLayout) -> void:
    _road("WestApproach",PackedVector2Array([Vector2(-40,594),Vector2(155,580),Vector2(270,567),Vector2(365,573)]),139.0)
    _road("VillageHighStreet",PackedVector2Array([Vector2(615,573),Vector2(710,573),Vector2(836,553),Vector2(955,544),Vector2(1061,531),Vector2(1190,500),Vector2(1405,506),Vector2(1698,506)]),146.0)
    _road("UpstreamWestTrack",PackedVector2Array([Vector2(120,586),Vector2(141,456),Vector2(187,367),Vector2(255,255),Vector2(340,202),Vector2(426,174)]),64.0)
    _road("UpstreamEastTrack",PackedVector2Array([Vector2(634,174),Vector2(710,176),Vector2(770,188),Vector2(777,272),Vector2(792,335),Vector2(866,373),Vector2(972,380),Vector2(971,460),Vector2(969,537)]),72.0)
    _road("EastFarmTrack",PackedVector2Array([Vector2(1405,507),Vector2(1385,453),Vector2(1384,399),Vector2(1369,344),Vector2(1362,306)]),57.0)
    _road("SouthCottageLane",PackedVector2Array([Vector2(1173,519),Vector2(1254,570),Vector2(1274,619),Vector2(1274,749),Vector2(1166,812),Vector2(908,813)]),58.0)
    _road("WestOrchardGate",PackedVector2Array([Vector2(197,570),Vector2(228,626),Vector2(241,673)]),63.0)
    _road("KitchenGardenLane",PackedVector2Array([Vector2(771,234),Vector2(837,247),Vector2(949,245),Vector2(1100,197),Vector2(1190,177),Vector2(1275,106)]),50.0)

    var terrace: PackedVector2Array = PackedVector2Array()
    for pixel: Vector2 in [Vector2(599,540),Vector2(689,524),Vector2(939,506),Vector2(998,482),
        Vector2(1138,459),Vector2(1243,489),Vector2(1247,558),Vector2(1206,601),Vector2(1020,618),
        Vector2(837,609),Vector2(746,601),Vector2(611,605)]:
        terrace.append(_world(pixel))
    surface("BridgeheadMarketApron",soften_outline(terrace,true),Color("bb9f79"),-98)
    var plaza: Vector2 = layout.village_square.get_center()
    for pixel: Vector2 in [Vector2(660,565),Vector2(756,555),Vector2(858,551),Vector2(952,539)]:
        paving_patch("StreetCobbles",_world(pixel),Vector2(0.34,0.18),0.39)
    paving_patch("MarketCobbles",plaza,Vector2(0.48,0.32),0.68)

func _ford(tiles: TileSet, area: Rect2) -> void:
    var center: Vector2 = area.get_center()
    road_stroke("FordGravel",PackedVector2Array([
        Vector2(area.position.x,center.y),center+Vector2(0,5),Vector2(area.end.x,center.y),
    ]),area.size.y-16.0,Color("77a7a9"),-101)
    var stones: TileMapLayer = TileMapLayer.new()
    stones.name = "FordStones"
    stones.tile_set = tiles
    stones.scale = Vector2.ONE * 0.25
    stones.position = Vector2(0,center.y-32.0)
    stones.z_index = -97
    own(stones,map_root)
    for col: int in range(ceili(area.position.x/64.0),floori(area.end.x/64.0)):
        stones.set_cell(Vector2i(col,0),1,Vector2i(2+posmod(col,4),7))

func _village() -> void:
    house(_world(Vector2(613,491)),HousePreset.BROWN_WOOD,0.90)
    house(_world(Vector2(688,478)),HousePreset.RED,1.08)
    house(_world(Vector2(765,485)),HousePreset.FRONT_BLUE,0.96)
    house(_world(Vector2(845,473)),HousePreset.BROWN_WOOD,0.96)
    house(_world(Vector2(921,484)),HousePreset.RED,0.89)
    for x: float in [614.0,688.0,765.0,845.0,921.0]:
        _road("Doorstep",PackedVector2Array([Vector2(x,504),Vector2(x,538)]),37.0)
    fence_run("RiversideBackGarden",_world(Vector2(627,404)),5)
    fence_run("VillageBackGarden",_world(Vector2(829,408)),5)
    prop("Tree_10_Green",_world(Vector2(709,419)),91,Vector2(25,20))
    prop("Tree_07_YellowGreen",_world(Vector2(881,425)),87,Vector2(23,20))
    for pixel: Vector2 in [Vector2(642,519),Vector2(731,520),Vector2(805,519),Vector2(890,511)]:
        prop("Bush_03_YellowGreen",_world(pixel),24.0)
        prop("Plant_Flower_02_Yellow",_world(pixel+Vector2(5,3)),13.0)
    house(_world(Vector2(1038,428)),HousePreset.GREEN,1.16)
    house(_world(Vector2(1138,421)),HousePreset.FRONT_BLUE,1.08)
    house(_world(Vector2(1224,411)),HousePreset.BROWN_WOOD,0.94)
    _road("MarketFrontLane",PackedVector2Array([Vector2(1007,451),Vector2(1095,457),Vector2(1170,443),Vector2(1228,435)]),54.0)
    for point: Vector2 in [Vector2(1021,465),Vector2(1091,453),Vector2(1161,461)]:
        prop("PopUpTent_02",_world(point),78,Vector2(68,34))
        prop("Box_03",_world(point+Vector2(13,10)),24)
    prop("Well_01",_world(Vector2(1205,548)),81,Vector2(57,42))
    prop("Sign_04",_world(Vector2(974,500)),47)
    prop("Box_03",_world(Vector2(1209,568)),28,Vector2(22,19))
    prop("Campfire_01",_world(Vector2(1174,585)),36)

    house(_world(Vector2(1333,325)),HousePreset.BROWN_WOOD,1.18)
    house(_world(Vector2(1429,321)),HousePreset.GREEN,1.08)
    house(_world(Vector2(1517,385)),HousePreset.RED,1.03)
    prop("Furnace_01",_world(Vector2(1356,356)),77,Vector2(54,34))
    prop("Anvil_01",_world(Vector2(1341,369)),37,Vector2(30,22))
    prop("WeaponRack_01",_world(Vector2(1438,371)),51,Vector2(40,21))
    fence_run("WorksWestGate",_world(Vector2(1300,434)),4)
    fence_run("WorksEastGate",_world(Vector2(1427,434)),5)
    paving_patch("SmithYardPaving",_world(Vector2(1405,381)),Vector2(0.42,0.25),0.42)
    _road("YardDrive",PackedVector2Array([Vector2(1345,345),Vector2(1378,380),Vector2(1435,375),Vector2(1514,407)]),60.0)

    house(_world(Vector2(935,743)),HousePreset.GREEN,0.99)
    house(_world(Vector2(1030,739)),HousePreset.RED,1.05)
    house(_world(Vector2(1121,743)),HousePreset.BROWN_WOOD,0.93)
    house(_world(Vector2(1382,710)),HousePreset.FRONT_BLUE,0.92)
    house(_world(Vector2(1479,736)),HousePreset.GREEN,1.04)
    for x: float in [935.0,1030.0,1121.0]:
        _road("SouthDoorstep",PackedVector2Array([Vector2(x,762),Vector2(x,806)]),35.0)
    _road("EastCottagesEntry",PackedVector2Array([Vector2(1382,733),Vector2(1427,783),Vector2(1494,788),Vector2(1536,818),Vector2(1680,848)]),52.0)

func _farms_and_woods() -> void:
    var woodland: Array[Rect2] = [
        Rect2(32,48,164,132),Rect2(232,20,140,104),Rect2(101,393,171,119),
        Rect2(11,736,183,132),Rect2(294,697,139,123),Rect2(263,898,176,82),
        Rect2(690,39,177,90),Rect2(893,34,237,117),Rect2(1084,254,168,111),
        Rect2(1558,111,144,118),Rect2(1463,555,211,132),Rect2(861,852,186,122),
        Rect2(1212,859,199,135),Rect2(1489,868,191,98),
    ]
    for index: int in woodland.size():
        var area: Rect2 = _bounds(woodland[index])
        place_woods(area.get_center(),"Woodland%d" % index,area.size)

    for area: Rect2 in [Rect2(598,268,125,100),Rect2(865,276,106,74),Rect2(1215,78,169,99),
        Rect2(1425,54,111,102),Rect2(1549,221,99,110),Rect2(1037,840,150,80)]:
        var field_area: Rect2 = _bounds(area)
        field_rows("GardenPlot",field_area.get_center(),field_area.size*0.40,-0.07,Color("92934f"),Color("b7a96a"))
        fence_run("PlotFence",_world(area.position),ceili(area.size.x*SCALE/50.0))

    var camp: Vector2 = _world(Vector2(167,299))
    paving_patch("CampGround",camp,Vector2(0.42,0.34),0.44)
    prop("PopUpTent_02",_world(Vector2(118,277)),121,Vector2(104,54))
    prop("PopUpTent_02",_world(Vector2(197,283)),103,Vector2(89,46))
    prop("Campfire_01",_world(Vector2(161,328)),44)
    prop("Box_03",_world(Vector2(195,318)),33,Vector2(29,24))
    fence_run("CampRearFence",_world(Vector2(85,244)),8)
    fence_run("CampFrontFence",_world(Vector2(55,355)),4)
    _road("CampEntrance",PackedVector2Array([Vector2(252,258),Vector2(208,323),Vector2(178,346)]),65.0)

    for y: float in [112.0,205.0,254.0,358.0,438.0,510.0,645.0,704.0,783.0,873.0,914.0]:
        var pos_y: float = _world(Vector2(0,y)).y
        var edges: Vector2 = (map_root as LegionBattlefield).layout.river_edges(pos_y)
        for x: float in [edges.x-15.0,edges.y+17.0]:
            prop("Plant_Aquatic_Reed_03",Vector2(x,pos_y),34.0)
            prop("Stone_05_Gray",Vector2(x+14.0,pos_y-22.0),23.0)
