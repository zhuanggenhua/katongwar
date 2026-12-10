extends "res://tools/build_battlefield.gd"
## 渡溪村的生活入口、守村地形与建筑在同一场景内搭建。

const RESIDENT_SCENE: PackedScene = preload("res://scenes/units/village_resident.tscn")
const SENTRY_SCENE: PackedScene = preload("res://scenes/units/village_sentry.tscn")
const CLOTHING_DIR: String = "res://assets/character_maker/sprites/Extenstions/Parts Pack Base/Parts/Chest/"
const StreetTiles = preload("res://tools/creek_street_tiles.gd")
const GATE_CENTER: Vector2 = Vector2(-1250,115)
var earth: StreetTiles = StreetTiles.new(11.0)
var paving: StreetTiles = StreetTiles.new(10.0)

func build() -> void:
    var village: LegionBattlefield = LegionBattlefield.new()
    map_root = village
    village.name = "CreekVillage"
    village.layout = load("res://data/creek_village.tres")
    village.draw_river_ripples = false
    village.y_sort_enabled = true
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256,256)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Field.png"),0)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Road.png"),1)
    var bounds: Rect2 = village.layout.bounds.grow(96.0)
    ground_tiles(tiles,bounds)
    var meadow: TileMapLayer = village.get_node("MeadowTiles") as TileMapLayer
    var meadow_paint: ShaderMaterial = ShaderMaterial.new()
    meadow_paint.shader = preload("res://assets/village/creek_meadow.gdshader")
    meadow.material = meadow_paint
    _creek_banks(village.layout,bounds)
    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    own(scenery,village)
    _streets()
    _village_bridge(village.layout.crossings[0])
    _landings(village.layout)
    _shallow_water(tiles,village.layout.crossings[1])
    _village_lots()
    _stone_gate_approach()
    _stone_city_gate()
    own(earth.layer(load("res://assets/world/tiles/Forest_Road.png"),false,"ConnectedVillageStreets",-103),village)
    own(paving.layer(load("res://assets/world/tiles/Cobblestone.png"),true,"CobbledThresholds",-99),village)
    _river_verge(village.layout)
    _grassy_margins(village.layout)
    _visit_markers(village)
    _village_residents(village)

    var packed: PackedScene = PackedScene.new()
    var error: Error = packed.pack(village)
    if error == OK:
        error = ResourceSaver.save(packed,"res://scenes/creek_village.tscn")
    print("Creek village: ",error)
    village.free()
    quit(error)

func _streets() -> void:
    road("SouthApproach",PackedVector2Array([
        Vector2(-1365,1140),Vector2(-1339,702),Vector2(-1284,484),
        Vector2(-1250,317),GATE_CENTER,Vector2(-1250,-102),
    ]),151.0)
    road("FirstStreet",PackedVector2Array([
        GATE_CENTER,Vector2(-1250,-84),Vector2(-1144,-157),Vector2(-972,-142),
        Vector2(-797,-71),Vector2(-705,30),Vector2(-595,90),Vector2(-157,96),
    ]),174.0)
    road("Bridgehead",PackedVector2Array([
        Vector2(149,96),Vector2(251,96),Vector2(396,98),Vector2(572,124),
        Vector2(788,122),Vector2(1020,100),Vector2(1280,93),Vector2(1500,120),Vector2(1790,178),
    ]),137.0)
    road("OutsideWallTrack",PackedVector2Array([
        Vector2(-1262,396),Vector2(-1504,416),Vector2(-1740,382),
        Vector2(-1963,341),Vector2(-2330,328),
    ]),52.0)
    road("NorthBankApproach",PackedVector2Array([
        Vector2(-675,92),Vector2(-566,-77),Vector2(-573,-283),Vector2(-499,-426),
        Vector2(-341,-490),Vector2(-105,-490),
    ]),54.0)
    road("NorthOuterStreet",PackedVector2Array([
        Vector2(105,-490),Vector2(326,-490),Vector2(515,-401),Vector2(790,-348),
        Vector2(1119,-398),Vector2(1400,-371),Vector2(1787,-351),Vector2(1972,-288),Vector2(2166,-238),
        Vector2(2305,-144),Vector2(2338,96),
    ]),65.0)
    road("EastVillageExit",PackedVector2Array([
        Vector2(1956,180),Vector2(2152,177),Vector2(2338,163),Vector2(2619,179),Vector2(2960,201),
    ]),86.0)
    road("SouthHayRoad",PackedVector2Array([
        Vector2(1595,128),Vector2(1510,284),Vector2(1587,408),Vector2(1652,504),Vector2(1794,560),
        Vector2(1937,589),Vector2(2096,622),Vector2(2208,681),Vector2(2316,781),
        Vector2(2456,886),Vector2(2584,1200),
    ]),49.0)
    road("InnDoor",PackedVector2Array([Vector2(1540,-6),Vector2(1534,37),Vector2(1539,95)]),44.0)
    road("MarketStalls",PackedVector2Array([Vector2(1760,75),Vector2(1846,88),Vector2(1975,99),Vector2(2080,121)]),63.0)
    road("ApothecaryWalk",PackedVector2Array([Vector2(1970,-82),Vector2(1978,-34),Vector2(1995,20),Vector2(1995,74)]),39.0)
    road("FarmyardGate",PackedVector2Array([Vector2(1737,538),Vector2(1747,492),Vector2(1775,452),Vector2(1775,407)]),31.0)
    road("NorthYardEntrance",PackedVector2Array([Vector2(2129,-337),Vector2(2136,-244),Vector2(2166,-238)]),50.0)
    earth.court(PackedVector2Array([
        Vector2(1732,412),Vector2(1826,396),Vector2(1874,382),Vector2(1955,379),
        Vector2(2032,366),Vector2(2107,385),Vector2(2204,401),Vector2(2267,415),
        Vector2(2289,463),Vector2(2224,481),Vector2(2138,472),Vector2(2088,437),
        Vector2(2027,412),Vector2(1929,401),Vector2(1862,417),Vector2(1815,457),Vector2(1754,465),
    ]))
    road("TimberYardGate",PackedVector2Array([Vector2(-359,92),Vector2(-351,63),Vector2(-340,24),Vector2(-314,-29)]),31.0)
    earth.court(PackedVector2Array([
        Vector2(-338,-46),Vector2(-315,-83),Vector2(-225,-101),Vector2(-159,-91),
        Vector2(-176,-61),Vector2(-223,-46),Vector2(-256,-21),Vector2(-305,-14),
    ]))
    earth.court(PackedVector2Array([
        Vector2(1526,-4),Vector2(1580,-15),Vector2(1633,-9),Vector2(1675,5),Vector2(1678,56),
        Vector2(1662,98),Vector2(1613,116),Vector2(1564,101),Vector2(1525,78),
    ]))
    earth.court(PackedVector2Array([
        Vector2(149,40),Vector2(227,39),Vector2(307,22),Vector2(340,45),Vector2(357,79),
        Vector2(420,95),Vector2(398,147),Vector2(253,144),Vector2(173,159),
    ]))
    earth.court(PackedVector2Array([
        Vector2(1598,147),Vector2(1660,86),Vector2(1725,58),Vector2(1797,45),Vector2(1824,62),
        Vector2(1935,63),Vector2(2035,78),Vector2(2101,87),Vector2(2159,99),Vector2(2169,136),
        Vector2(2211,173),Vector2(2158,224),Vector2(2026,214),Vector2(1955,269),Vector2(1854,261),
        Vector2(1813,219),Vector2(1719,226),Vector2(1712,199),
    ]))
    paving.court(PackedVector2Array([
        Vector2(1726,74),Vector2(1789,51),Vector2(1834,75),Vector2(1933,82),Vector2(1966,100),
        Vector2(2074,103),Vector2(2105,137),Vector2(2022,155),Vector2(2004,184),Vector2(1941,190),
        Vector2(1913,143),Vector2(1797,129),Vector2(1735,149),Vector2(1754,104),
    ]))
    paving.lane(PackedVector2Array([Vector2(2128,-352),Vector2(2151,-305),Vector2(2220,-296),Vector2(2280,-301)]),55.0)

func road(_node_name: String, points: PackedVector2Array, width: float) -> void:
    earth.lane(soften_outline(points,false),width)

func paving_patch(_node_name: String, center: Vector2, patch_scale: Vector2, _opacity: float) -> void:
    var half: Vector2 = patch_scale * Vector2(290,288)
    var side: float = signf(center.x)
    paving.court(PackedVector2Array([
        center+Vector2(-side*half.x,-half.y),center+Vector2(side*half.x*0.32,-half.y*0.88),
        center+Vector2(side*half.x*0.90,-half.y*0.36),center+Vector2(side*half.x*0.57,half.y*0.28),
        center+Vector2(side*half.x*0.13,half.y*0.88),center+Vector2(-side*half.x,half.y),
    ]))

func _grassy_margins(layout: BattlefieldLayout) -> void:
    var growth: Node2D = Node2D.new()
    growth.name = "WaysideGrowth"
    growth.z_index = -3
    own(growth,map_root)
    var patches: Array[Vector2] = [
        Vector2(-1264,89),Vector2(-1110,207),Vector2(-920,39),Vector2(-765,170),
        Vector2(-424,26),Vector2(-279,166),Vector2(-167,-128),Vector2(-172,257),
        Vector2(170,19),Vector2(251,-52),Vector2(264,195),Vector2(346,230),
        Vector2(374,-35),Vector2(437,317),Vector2(555,279),Vector2(540,-109),
        Vector2(735,33),Vector2(744,299),Vector2(932,36),Vector2(984,267),
        Vector2(1140,93),Vector2(1285,242),Vector2(1447,88),Vector2(1544,254),
        Vector2(507,489),Vector2(744,639),Vector2(968,491),Vector2(1202,487),
        Vector2(356,-428),Vector2(516,-311),Vector2(716,-427),Vector2(932,-238),
        Vector2(1248,-177),Vector2(-305,-530),Vector2(144,-555),Vector2(181,-433),
    ]
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 34071
    for index: int in patches.size():
        for tuft: int in rng.randi_range(4,8):
            var p: Vector2 = patches[index]+Vector2(rng.randf_range(-36,38),rng.randf_range(-15,17))
            var cell: Vector2i = Vector2i((p/earth.step).round())
            if earth.distances.get(cell,-30.0)>-8.0 or layout.river_contains(p):
                continue
            var flowers: bool = index%4 == 1 and tuft%3 == 0
            var stem: Sprite2D = prop("Plant_Flower_02_Yellow" if flowers else "Grass_04_YellowGreen",
                p,rng.randf_range(10.0,17.0) if flowers else rng.randf_range(8.0,16.0),Vector2.ZERO,growth)
            stem.flip_h = rng.randf() < 0.5

func _creek_banks(layout: BattlefieldLayout, bounds: Rect2) -> void:
    # 两岸各自有浅滩与沙砾堆积，水边跟随通行数据中的河床。
    var sand: PackedVector2Array = PackedVector2Array()
    var shallows: PackedVector2Array = PackedVector2Array()
    var channel: PackedVector2Array = PackedVector2Array()
    for side: int in [-1,1]:
        var samples: int = ceili(bounds.size.y/15.0)
        for index: int in range(samples+1):
            var along: float = float(index)/float(samples)
            var y: float = lerpf(bounds.position.y,bounds.end.y,along if side == -1 else 1.0-along)
            var edges: Vector2 = layout.river_edges(y)
            var edge: float = edges.x if side == -1 else edges.y
            var bend: float = sin(y*0.009+side*1.7)*0.5 + 0.5
            var gravel: float = pow(bend,2.5)*20.0
            var uneven: float = sin(y*0.051+side)*2.6 + sin(y*0.119)*1.8
            sand.append(Vector2(edge+side*(4.0+gravel+uneven),y))
            shallows.append(Vector2(edge+side*(2.0+uneven),y))
            channel.append(Vector2(edge-side*(8.0+19.0*bend+2.0*uneven),y))
    surface("AlluvialBank",sand,Color("a8946b"),-102)
    surface("StreamFringe",shallows,Color("6aafb0"),-102)
    surface("StreamChannel",channel,Color("3f9ab1"),-102)
    var current: ShaderMaterial = ShaderMaterial.new()
    current.shader = preload("res://assets/village/creek_current.gdshader")
    (map_root.get_node("StreamChannel") as Polygon2D).material = current

func _shallow_water(_tiles: TileSet, area: Rect2) -> void:
    var y: float = area.get_center().y
    var shoal: PackedVector2Array = PackedVector2Array([
        Vector2(-109,y-48),Vector2(-83,y-33),Vector2(-55,y-42),Vector2(-20,y-21),
        Vector2(24,y-29),Vector2(65,y-51),Vector2(109,y-39),Vector2(110,y+37),
        Vector2(76,y+25),Vector2(41,y+47),Vector2(8,y+31),Vector2(-29,y+22),
        Vector2(-77,y+34),Vector2(-111,y+46),
    ])
    surface("FordShoal",soften_outline(shoal,true),Color("6ba9ad"),-101)
    var rock_texture: Texture2D = load("res://assets/world/tiles/Forest_Road.png")
    var banks: Array[Vector2] = [Vector2(-84,-7),Vector2(-48,12),Vector2(-8,-6),Vector2(26,3),Vector2(64,-16),Vector2(92,6)]
    for index: int in banks.size():
        var stone: Sprite2D = Sprite2D.new()
        var piece: AtlasTexture = AtlasTexture.new()
        piece.atlas = rock_texture
        piece.region = Rect2((2+index%3)*256,7*256,256,256)
        stone.name = "FordStones%d" % index
        stone.texture = piece
        stone.position = Vector2(banks[index].x,y+banks[index].y)
        stone.scale = Vector2.ONE * (0.13 + float(index%3)*0.018)
        stone.flip_h = index%2 == 0
        stone.modulate = Color(0.90,0.97,0.98,0.83)
        stone.z_index = -100
        own(stone,map_root)

func _village_bridge(crossing: Rect2) -> void:
    var bridge: Node2D = Node2D.new()
    bridge.name = "StoneBridge"
    bridge.position = crossing.get_center()
    own(bridge,map_root)
    var span: float = crossing.size.x * 0.5 + 40.0
    var half: float = crossing.size.y * 0.5
    for side: float in [-1.0,1.0]:
        var apron: PackedVector2Array = PackedVector2Array()
        for edge: Vector2 in [
            Vector2(-22,-half-23),Vector2(14,-half-21),Vector2(39,-half-12),
            Vector2(72,-half+7),Vector2(97,-half+29),Vector2(104,half-23),
            Vector2(75,half-10),Vector2(39,half+4),Vector2(16,half+15),Vector2(-22,half+19),
        ]:
            apron.append(bridge.position+Vector2(side*(span+edge.x),edge.y))
        earth.court(soften_outline(apron,true))
        paving_patch("BridgeThreshold",bridge.position+Vector2(side*(span+28.0),0),Vector2(0.16,0.17),0.60)
    # 保留原图集的石板端头、桥栏和桥洞，把前栏单独放在过桥角色之前。
    bridge_piece(bridge,"BridgeDeck",Rect2(520,1548,740,172),
        Rect2(-span-3.0,-half-23.0,2.0*span+6.0,2.0*half+18.0),-95)
    bridge_piece(bridge,"BridgeFront",Rect2(520,1720,740,68),
        Rect2(-span-3.0,half-6.0,2.0*span+6.0,43.0),1)
    (bridge.get_node("BridgeDeck") as Sprite2D).self_modulate = Color(1.08,1.08,1.00)
    (bridge.get_node("BridgeFront") as Sprite2D).self_modulate = Color(1.03,1.01,0.94)

func _landings(layout: BattlefieldLayout) -> void:
    for platform: Rect2 in layout.shore_platforms:
        var bank_edge: float = layout.river_edges(platform.get_center().y).y
        var path_end: Vector2 = Vector2(platform.end.x+22.0,platform.get_center().y)
        road("LandingTrack",PackedVector2Array([Vector2(bank_edge+4.0,path_end.y),path_end,
            Vector2(216,-132),Vector2(254,-80),Vector2(286,73)]),34.0)
        var wooden_deck: Rect2 = Rect2(platform.position-Vector2(3,14),platform.size+Vector2(6,28))
        bridge_piece(map_root,"UnloadingLanding",Rect2(1312,1548,720,240),wooden_deck,-94)
        prop("Box_03",path_end+Vector2(6,-40),29,Vector2(23,16))
        prop("Ork_01_Close",path_end+Vector2(28,-38),28,Vector2(20,14))

func _chimney_smoke(point: Vector2) -> void:
    var smoke: CPUParticles2D = CPUParticles2D.new()
    smoke.name = "HearthSmoke"
    smoke.position = point
    smoke.texture = load("res://assets/world/particles/HearthSmoke.png")
    smoke.z_index = 2
    smoke.amount = 11
    smoke.lifetime = 3.7
    smoke.preprocess = 2.8
    smoke.direction = Vector2(0.65,-1.0)
    smoke.spread = 14.0
    smoke.gravity = Vector2(3.0,-6.0)
    smoke.initial_velocity_min = 9.0
    smoke.initial_velocity_max = 15.0
    smoke.scale_amount_min = 0.22
    smoke.scale_amount_max = 0.41
    var fade: Gradient = Gradient.new()
    fade.offsets = PackedFloat32Array([0.0,0.2,0.65,1.0])
    fade.colors = PackedColorArray([Color(0.89,0.86,0.79,0.0),Color(0.87,0.83,0.71,0.28),
        Color(0.90,0.87,0.80,0.13),Color(0.91,0.88,0.81,0.0)])
    smoke.color_ramp = fade
    own(smoke,scenery)

func _stone_gate_approach() -> void:
    place_woods(Vector2(-1904,485),"WestApproachWoodline",Vector2(383,272))
    place_woods(Vector2(-747,567),"EastApproachWoodline",Vector2(350,252))
    _shade_tree("Tree_08_Green",Vector2(-1478,351),155)
    _shade_tree("Tree_13_Green",Vector2(-1512,384),140)
    _shade_tree("Tree_03_Green",Vector2(-1039,384),134)
    _shade_tree("Tree_08_Green",Vector2(-961,527),150)
    prop("Bush_02_Green",Vector2(-1488,363),37)
    prop("Bush_02_Green",Vector2(-1047,400),35)
    prop("Stone_02_Gray",Vector2(-1382,462),29)
    prop("Stone_05_Gray",Vector2(-1109,354),25)
    prop("Lamp_02",Vector2(-1377,245),64,Vector2(11,11))
    prop("Lamp_02",Vector2(-1128,240),63,Vector2(11,11))
    for patch: Vector2 in [Vector2(-1388,328),Vector2(-1339,451),Vector2(-1179,361),
        Vector2(-1149,468),Vector2(-1459,188),Vector2(-1033,256)]:
        prop("Grass_04_YellowGreen",patch,18)
        prop("Grass_04_YellowGreen",patch+Vector2(13,8),12)
        prop("Plant_Flower_02_Yellow",patch+Vector2(22,11),16)
    # 房屋的门面对内街，围墙内侧留出短巷和后院。
    house(Vector2(-1427,-196),HousePreset.BROWN_WOOD,0.87)
    _premises("thatch_house",Vector2(-1289,-252),0.71,Vector2(0,-45),Vector2(174,81))
    house(Vector2(-1097,-271),HousePreset.GREEN,0.78)
    house(Vector2(-927,-272),HousePreset.BROWN_WOOD,0.83)
    road("FirstStreetDoorways",PackedVector2Array([
        Vector2(-1440,-143),Vector2(-1370,-125),Vector2(-1289,-167),
        Vector2(-1192,-170),Vector2(-1093,-206),Vector2(-1066,-143),
    ]),48.0)
    road("NorthDoorway",PackedVector2Array([Vector2(-927,-224),Vector2(-938,-150)]),38.0)
    prop("DryingRack_02",Vector2(-1462,-133),35)
    prop("Ork_01_Close",Vector2(-1398,-131),31,Vector2(23,15))
    prop("Bucket_01_Water",Vector2(-1255,-235),21)
    prop("Lamp_02",Vector2(-1130,-208),67,Vector2(9,9))
    _shade_tree("Tree_03_Green",Vector2(-1478,-196),114)
    _shade_tree("Tree_13_Green",Vector2(-836,-240),124)
    _premises("timber_shed",Vector2(-971,0),0.67,Vector2(0,-29),Vector2(265,84))
    prop("Carriage_01",Vector2(-837,-48),75,Vector2(44,29))
    prop("Box_03",Vector2(-877,1),28,Vector2(23,15))
    prop("StockTank_01",Vector2(-1075,-16),31,Vector2(55,20))
    road("SideYardAccess",PackedVector2Array([Vector2(-840,-46),Vector2(-840,-94)]),43.0)
    paving.lane(PackedVector2Array([GATE_CENTER+Vector2(0,28),
        Vector2(-1250,-80),Vector2(-1144,-158),Vector2(-974,-142),Vector2(-865,-103)]),137.0)

func _stone_city_gate() -> void:
    var gate_texture: Texture2D = load("res://assets/village/stone_city_gate.png")
    var gate: Node2D = Node2D.new()
    gate.name = "StoneTownGate"
    gate.position = GATE_CENTER
    own(gate,scenery)

    # 原图底部与门洞中心共同定义落脚点，门洞透明区域保留后街和角色。
    var art_scale: float = 0.44
    var footing: Vector2 = Vector2(887,784)
    var facade: Sprite2D = Sprite2D.new()
    facade.name = "GateFacade"
    facade.texture = gate_texture
    facade.centered = false
    # 避开立绘两端的封边描线，让左右延伸段在石缝位置接上。
    var wing_trim: Rect2 = Rect2(116,104,1538,681)
    facade.region_enabled = true
    facade.region_rect = wing_trim
    facade.region_filter_clip_enabled = true
    facade.offset = wing_trim.position-footing
    facade.scale = Vector2.ONE*art_scale
    own(facade,gate)
    var wall: AtlasTexture = AtlasTexture.new()
    wall.atlas = gate_texture
    # 裁用同一石墙面上轮廓与砖缝相接的一段，城墙能连续延伸。
    wall.region = Rect2(1546,476,107,308)
    wall.filter_clip = true
    var wall_width: float = wall.get_width()*art_scale
    var left_join: float = (wing_trim.position.x-footing.x)*art_scale
    var right_join: float = (wing_trim.end.x-footing.x)*art_scale
    var left_pieces: int = 14
    var right_pieces: int = 4
    for index: int in left_pieces:
        _curtain_wall(gate,wall,left_join-(index+1)*wall_width,art_scale,index)
    for index: int in right_pieces:
        _curtain_wall(gate,wall,right_join+index*wall_width,art_scale,index+left_pieces)
    gate.move_child(facade,-1)

    var opening: Vector2 = Vector2(719.0-footing.x,1053.0-footing.x)*art_scale
    var left_edge: float = left_join-left_pieces*wall_width
    var right_edge: float = right_join+right_pieces*wall_width
    _house_footprint(GATE_CENTER+Vector2((left_edge+opening.x)*0.5,0),Vector2(opening.x-left_edge,56))
    _house_footprint(GATE_CENTER+Vector2((right_edge+opening.y)*0.5,0),Vector2(right_edge-opening.y,56))

    paving.lane(PackedVector2Array([
        GATE_CENTER+Vector2(0,71),GATE_CENTER+Vector2(0,22),GATE_CENTER+Vector2(0,-80),
    ]),104.0)
    prop("Stone_05_Gray",GATE_CENTER+Vector2(-162,23),24)
    prop("Stone_02_Gray",GATE_CENTER+Vector2(238,40),27)
    prop("Bush_02_Green",GATE_CENTER+Vector2(-496,38),41)
    prop("Bush_02_Green",GATE_CENTER+Vector2(521,21),41)
    _shade_tree("Tree_13_Green",GATE_CENTER+Vector2(537,39),150)
    prop("Bush_02_Green",GATE_CENTER+Vector2(560,55),34)

func _curtain_wall(gate: Node2D, wall: Texture2D, x: float, art_scale: float, index: int) -> void:
    var segment: Sprite2D = Sprite2D.new()
    segment.name = "CurtainWall%d" % index
    segment.texture = wall
    segment.centered = false
    segment.position = Vector2(x,-wall.get_height()*art_scale)
    segment.scale = Vector2.ONE*art_scale
    var shade: float = 0.95+float(index%4)*0.01
    segment.self_modulate = Color(shade,shade,shade)
    own(segment,gate)

func _village_lots() -> void:
    _bridge_timber_yard()
    _market_lots()
    _workshop_lots()
    _farm_lots()
    house(Vector2(2536,12),HousePreset.BROWN_WOOD,0.92)
    _premises("thatch_house",Vector2(2691,-97),0.80,Vector2(0,-44),Vector2(176,84))
    road("EastDoorstep",PackedVector2Array([Vector2(2537,65),Vector2(2522,106),Vector2(2488,161)]),35.0)
    road("OrchardCottageDoor",PackedVector2Array([Vector2(2681,-95),Vector2(2661,18),Vector2(2588,138)]),31.0)
    prop("DryingRack_02",Vector2(2658,49),43,Vector2(92,11))
    prop("StockTank_01",Vector2(2447,59),33,Vector2(62,21))
    _shade_tree("Tree_03_Green",Vector2(2411,41),145)
    _shade_tree("Tree_08_Green",Vector2(2669,117),119)
    prop("Bush_02_Green",Vector2(2650,127),33)
    fence_run("OrchardWall",Vector2(2608,-177),4)

# 门面、屋顶和翼楼使用原厂预制体里的相对位置与透视。碰撞落在地面层。
func _premises(scene_name: String, origin: Vector2, factor: float, center: Vector2, footprint: Vector2) -> void:
    var building_scene: PackedScene = load("res://scenes/village/"+scene_name+".tscn")
    var building: Node2D = building_scene.instantiate() as Node2D
    building.position = origin
    building.scale = Vector2.ONE*factor
    own(building,scenery)
    _house_footprint(origin+center*factor,footprint*factor)

func _shade_tree(species: String, point: Vector2, height: float) -> void:
    var shadow: Sprite2D = Sprite2D.new()
    shadow.name = species+"Shade"
    shadow.texture = load("res://assets/world/shadows/Shadow.png")
    shadow.position = point+Vector2(height*0.09,-height*0.016)
    shadow.scale = Vector2(height*0.58,height*0.19)/shadow.texture.get_size()
    shadow.modulate = Color(0.23,0.31,0.17,0.27)
    shadow.z_index = -2
    own(shadow,scenery)
    prop(species,point,height,Vector2(25,18))

func _bridge_timber_yard() -> void:
    _premises("timber_shed",Vector2(-328,-64),0.72,Vector2(0,-29),Vector2(265,84))
    prop("Log_Pile_01",Vector2(-210,-72),56,Vector2(39,31))
    prop("Log_Pile_02",Vector2(-189,-51),36,Vector2(38,25))
    prop("Stump_Axe_01",Vector2(-269,-12),42,Vector2(28,20))
    prop("Log_Pile_02",Vector2(-410,-9),44,Vector2(42,27))
    prop("Carriage_01",Vector2(-517,7),86,Vector2(52,36))
    prop("Lamp_02",Vector2(-175,22),71,Vector2(10,10))
    prop("Ork_01_Close",Vector2(-390,-23),37,Vector2(27,20))
    _shade_tree("Tree_13_Green",Vector2(-458,-61),166)
    prop("Bush_02_Green",Vector2(-473,-48),38)
    fence_run("TimberFence",Vector2(-411,-145),4)

func _market_lots() -> void:
    _premises("wayside_inn",Vector2(1574,-64),0.86,Vector2(2,-47),Vector2(296,94))
    _chimney_smoke(Vector2(1537,-211))
    _house_footprint(Vector2(1537,-48),Vector2(121,74))
    prop("Lamp_02",Vector2(349,0),74,Vector2(11,11))
    prop("Ork_01_Close",Vector2(1670,-52),37,Vector2(25,18))
    prop("Ork_01",Vector2(1697,-44),36,Vector2(24,18))
    prop("Table_01",Vector2(1628,-2),43,Vector2(46,20))
    prop("Chair_01_Brown",Vector2(1595,-6),24)
    prop("Table_02",Vector2(1667,18),23)
    prop("Lamp_01",Vector2(1673,56),53,Vector2(10,8))
    _shade_tree("Tree_03_Green",Vector2(276,-31),154)
    prop("Bush_02_Green",Vector2(245,-21),38)
    _shade_tree("Tree_13_Green",Vector2(1782,-89),171)
    prop("Log_Pile_01",Vector2(1716,-79),40,Vector2(26,21))
    _premises("herbalist",Vector2(1987,-124),0.70,Vector2(-17,-53),Vector2(204,110))
    prop("DryingRack_02",Vector2(1867,-69),39,Vector2(82,10))
    prop("Plant_Flower_02_Yellow",Vector2(2076,-75),26)
    prop("Bush_02_Green",Vector2(2099,-84),32)
    _market_stall(Vector2(1759,58),"PopUpTent_03","PopUpTable_03",0.64)
    prop("Box_02_Open",Vector2(1821,48),32,Vector2(23,16))
    prop("Straw_02",Vector2(1820,26),36,Vector2(27,17))
    prop("Box_03",Vector2(1703,31),32,Vector2(23,16))
    _market_stall(Vector2(2127,119),"PopUpTent_04","PopUpTable_01",0.56)
    road("MarketCartPullout",PackedVector2Array([Vector2(2258,79),Vector2(2264,111),Vector2(2287,162)]),53.0)
    prop("Carriage_01",Vector2(2258,81),77,Vector2(43,31))
    prop("Box_02_Open",Vector2(2226,104),28,Vector2(23,16))
    prop("Well_01",Vector2(1954,100),78,Vector2(51,32))
    prop("Bucket_01_Water",Vector2(1921,108),22)
    prop("Board_01",Vector2(2016,72),46,Vector2(39,13))

func _market_stall(feet: Vector2, canopy: String, counter: String, factor: float) -> void:
    var stand: Node2D = Node2D.new()
    stand.name = counter+"Stand"
    stand.position = feet
    stand.scale = Vector2.ONE*factor
    own(stand,scenery)
    for part: String in [counter,canopy]:
        var art: Sprite2D = Sprite2D.new()
        art.name = part
        art.texture = world_texture(part)
        art.position.y = -91.0 if part == counter else -177.0
        own(art,stand)
    _house_footprint(feet+Vector2(0,-27)*factor,Vector2(140,53)*factor)

func _workshop_lots() -> void:
    _premises("forge",Vector2(2167,-388),0.79,Vector2(0,-47),Vector2(189,102))
    _chimney_smoke(Vector2(2167,-582))
    house(Vector2(2435,-469),HousePreset.BROWN_WOOD,0.81)
    fence_run("WorkshopNorthernFence",Vector2(2230,-490),4)
    fence_run("WorkshopYardEdge",Vector2(2475,-319),2)
    road("WorkshopLoadingCourt",PackedVector2Array([Vector2(2411,-409),Vector2(2331,-325),Vector2(2241,-293),Vector2(2161,-250)]),55.0)
    prop("Furnace_01",Vector2(2249,-334),72,Vector2(46,30))
    prop("Anvil_01",Vector2(2196,-304),37,Vector2(25,18))
    prop("Table_04",Vector2(2297,-318),40,Vector2(48,23))
    prop("Box_02_Open",Vector2(2388,-405),33,Vector2(23,17))
    prop("Log_Pile_02",Vector2(2316,-386),44,Vector2(36,24))
    _village_prop("grain_cart",Vector2(2386,-290),75,Vector2(80,33))

func _farm_lots() -> void:
    _premises("thatch_house",Vector2(1777,402),0.81,Vector2(0,-45),Vector2(174,81))
    _premises("timber_shed",Vector2(2177,412),0.74,Vector2(0,-28),Vector2(264,78))
    prop("DryingRack_02",Vector2(1869,424),32,Vector2(65,10))
    prop("StockTank_01",Vector2(1714,433),34,Vector2(60,20))
    prop("Straw_02",Vector2(2289,398),63,Vector2(45,31))
    prop("Straw_02",Vector2(2308,415),46,Vector2(33,22))
    prop("Ork_01_Close",Vector2(2128,454),33,Vector2(24,17))
    _shade_tree("Tree_08_Green",Vector2(1637,392),142)
    _shade_tree("Tree_03_Green",Vector2(2060,507),122)
    prop("Bush_02_Green",Vector2(2084,514),33)
    prop("Bush_02_Green",Vector2(1640,410),35)
    field_rows("KitchenPlots",Vector2(1945,465),Vector2(90,50),-0.09,Color("8d754d"),Color("b49a68"))
    field_rows("HayMeadow",Vector2(1976,721),Vector2(177,70),-0.08,Color("a59350"),Color("c3ac64"))
    fence_run("KitchenPlotFence",Vector2(1893,516),3)
    fence_run("OrchardFence",Vector2(2141,488),2)
    fence_run("FarmCourtyardHedge",Vector2(1880,369),3)
    prop("Bush_02_Green",Vector2(1925,371),33)
    prop("Bush_02_Green",Vector2(1963,375),40)
    prop("Bush_03_YellowGreen",Vector2(2005,371),29)
    for patch: Vector2 in [Vector2(1889,451),Vector2(1925,446),Vector2(1959,443),Vector2(1995,439),
        Vector2(1894,481),Vector2(1930,476),Vector2(1964,473),Vector2(1999,469)]:
        _village_prop("cabbage_patch",patch,25,Vector2.ZERO)
    for bale: Vector2 in [Vector2(1861,724),Vector2(1898,726),Vector2(1880,745),Vector2(2085,698)]:
        prop("Straw_02",bale,42)

func _village_prop(name: String, position: Vector2, height: float, footprint: Vector2) -> void:
    prop(name,position,height,footprint,null,"res://assets/village/"+name+".png")

func _river_verge(layout: BattlefieldLayout) -> void:
    place_woods(Vector2(-835,-325),"NorthWestWoods",Vector2(270,189))
    place_woods(Vector2(-204,-615),"UpperWestWoods",Vector2(190,130))
    place_woods(Vector2(233,-740),"UpperEastWoods",Vector2(250,190))
    place_woods(Vector2(1207,-666),"EastWoodline",Vector2(390,244))
    place_woods(Vector2(-856,418),"WestOrchard",Vector2(295,208))
    place_woods(Vector2(-256,349),"WestRiverWoods",Vector2(185,119))
    place_woods(Vector2(279,487),"SouthRiverWoods",Vector2(211,155))
    place_woods(Vector2(2644,-501),"NortheastWoodline",Vector2(387,305))
    place_woods(Vector2(2650,680),"SouthOrchard",Vector2(369,265))
    place_woods(Vector2(1528,773),"FarmShelter",Vector2(251,203))
    # 溪边受冲刷的外弯留石，内弯的缓水湾长芦苇，桥孔处留水面。
    var reed_index: int = 0
    for y: float in [-690.0,-660.0,-582.0,-316.0,-281.0,-262.0,-151.0,-133.0,235.0,246.0,286.0,431.0,451.0,723.0]:
        reed_index += 1
        var edge: float = layout.river_edges(y).x
        prop("Plant_Aquatic_Reed_01" if reed_index%3 == 0 else "Plant_Aquatic_Reed_03",
            Vector2(edge+8.0*sin(y),y),29.0+7.0*cos(y))
    for y: float in [-722.0,-700.0,-340.0,-309.0,-288.0,-43.0,232.0,401.0,430.0,461.0,765.0]:
        var edge: float = layout.river_edges(y).y
        prop("Stone_02_Gray",Vector2(edge+sin(y)*7.0,y),22.0+8.0*cos(y))
    for y: float in [-278.0,-252.0,256.0,273.0,434.0,447.0]:
        prop("Plant_Aquatic_Lily-Pad_02",Vector2(layout.river_edges(y).x+22.0+11.0*sin(y),y),17.0)
    _shade_tree("Tree_13_Green",Vector2(210,-94),150)
    prop("Bush_02_Green",Vector2(172,-90),32)
    _shade_tree("Tree_08_Green",Vector2(264,338),157)
    prop("Bush_02_Green",Vector2(298,315),31)
    prop("Stone_01_Gray",Vector2(-316,194),37,Vector2(30,22))

func _visit_markers(village: LegionBattlefield) -> void:
    var markers: Node2D = Node2D.new()
    markers.name = "VillagePoints"
    own(markers,village)
    var coordinates: Dictionary[StringName,Vector2] = {
        &"Arrival": Vector2(-1275,413),
        &"Well": Vector2(1926,152),
        &"Guard": Vector2(770,263),
        &"ApproachBend": Vector2(-1253,291),
        &"BridgeWest": Vector2(-225,96),
        &"BridgeEast": Vector2(214,96),
        &"GateApron": GATE_CENTER+Vector2(0,119),
        &"TownGate": GATE_CENTER,
        &"FirstStreet": Vector2(-1210,-170),
        &"Merchant": Vector2(1754,99),
    }
    for label: StringName in coordinates:
        var point: Marker2D = Marker2D.new()
        point.name = label
        point.position = coordinates[label]
        own(point,markers)

func _village_residents(village: LegionBattlefield) -> void:
    var neighbors: Node2D = Node2D.new()
    neighbors.name = "Residents"
    neighbors.y_sort_enabled = true
    own(neighbors,village)
    var shop_cap: Texture2D = load("res://assets/village/merchant_kerchief.png")
    var smith_cap: Texture2D = load("res://assets/village/smith_bandana.png")
    var straw_hat: Texture2D = load("res://assets/village/farm_straw_hat.png")
    var shopkeeper: VillageResident = _resident(neighbors,"Shopkeeper",Vector2(1702,75),shop_cap,Color("f0d6ad"),
        PackedVector2Array([Vector2(1702,75)]),Vector2(1861,196),1.5)
    shopkeeper.clothes = load(CLOTHING_DIR+"FA_Chest_013_Orange.png")
    var smith: VillageResident = _resident(neighbors,"Smith",Vector2(2224,-277),smith_cap,Color("a1b8ca"),
        PackedVector2Array([Vector2(2224,-277),Vector2(2284,-280),Vector2(2264,-353)]),Vector2(2456,-344),2.8)
    smith.clothes = load(CLOTHING_DIR+"FA_Chest_013_Navy.png")
    var farmer: VillageResident = _resident(neighbors,"Farmer",Vector2(1869,561),straw_hat,Color("c5dbc0"),
        PackedVector2Array([Vector2(1869,561),Vector2(1946,554),Vector2(1843,493),Vector2(1794,475)]),Vector2(2228,555),1.4)
    farmer.clothes = load(CLOTHING_DIR+"FA_Chest_013_Green.png")
    _resident(neighbors,"WaterCarrier",Vector2(1859,147),straw_hat,Color("d0a18b"),
        PackedVector2Array([Vector2(1866,145),Vector2(1919,138),Vector2(1853,194),Vector2(1813,286)]),Vector2(2228,553),2.1)
    var host: VillageResident = _resident(neighbors,"Innkeeper",Vector2(1606,26),shop_cap,Color("c79f80"),
        PackedVector2Array([Vector2(1606,26),Vector2(1556,29),Vector2(1601,35)]),Vector2(1544,23),3.2)
    host.clothes = load(CLOTHING_DIR+"FA_Chest_013_Orange.png")
    var woodcutter: VillageResident = _resident(neighbors,"Woodcutter",Vector2(-299,7),smith_cap,Color("c4b79a"),
        PackedVector2Array([Vector2(-299,7),Vector2(-230,8),Vector2(-307,27)]),Vector2(221,172),2.4)
    woodcutter.clothes = load(CLOTHING_DIR+"FA_Chest_013_Green.png")
    var gate_watch: VillageResident = SENTRY_SCENE.instantiate() as VillageResident
    gate_watch.name = "TownGateWatch"
    gate_watch.position = GATE_CENTER+Vector2(185,90)
    gate_watch.work_route = PackedVector2Array([gate_watch.position])
    gate_watch.alarm_destination = Vector2(-1166,-82)
    own(gate_watch,neighbors)
    var guard: VillageResident = SENTRY_SCENE.instantiate() as VillageResident
    guard.name = "Sentry"
    guard.position = Vector2(770,263)
    guard.work_route = PackedVector2Array([guard.position])
    guard.alarm_destination = Vector2(531,311)
    own(guard,neighbors)

func _resident(parent: Node2D, resident_name: String, point: Vector2, hat: Texture2D,
    tint: Color, route: PackedVector2Array, refuge: Vector2, wait: float) -> VillageResident:
    var resident: VillageResident = RESIDENT_SCENE.instantiate() as VillageResident
    resident.name = resident_name
    resident.position = point
    resident.headwear = hat
    resident.clothing_tint = tint
    resident.work_route = route
    resident.alarm_destination = refuge
    resident.pause_seconds = wait
    own(resident,parent)
    return resident
