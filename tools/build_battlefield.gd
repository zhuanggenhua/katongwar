extends SceneTree
## Rebuild editor-inspectable map from original atlases. Run with --headless --script.
var map_root: Node2D
var scenery: Node2D
var serial: int = 0
var dirt_texture: Texture2D
const TOWER_POSITION: Vector2 = Vector2(336,-132)
const HOUSE_UNIT: float = 64.0
const HOUSE_SPRITE_PPU: float = 100.0
enum HousePreset { RED, FRONT_BLUE, BROWN_WOOD, GREEN }

func _initialize() -> void:
    call_deferred(&"build")

func own(node: Node, parent: Node) -> void:
    parent.add_child(node)
    node.owner = map_root

func atlas(path: String) -> TileSetAtlasSource:
    var result: TileSetAtlasSource = TileSetAtlasSource.new()
    result.texture = load(path)
    result.texture_region_size = Vector2i(256,256)
    for x: int in range(8):
        for y: int in range(8):result.create_tile(Vector2i(x,y))
    return result

const WORLD_CATEGORIES: PackedStringArray = ["tiles", "nature", "buildings", "props", "shadows", "particles"]

func world_texture(asset_name: String) -> Texture2D:
    for category: String in WORLD_CATEGORIES:
        var candidate: String = "res://assets/world/%s/%s.png" % [category, asset_name]
        if ResourceLoader.exists(candidate):
            return load(candidate)
    push_error("缺少世界素材纹理：" + asset_name)
    return null

func prop(name: String, point: Vector2, size: float, obstacle: Vector2 = Vector2.ZERO, parent: Node = null, texture_path: String = "") -> Sprite2D:
    var sprite: Sprite2D = Sprite2D.new()
    sprite.name = name + "_%d" % serial
    serial += 1
    sprite.texture = world_texture(name) if texture_path.is_empty() else load(texture_path)
    sprite.position = point
    sprite.offset.y = -float(sprite.texture.get_height()) * 0.42
    sprite.scale = Vector2.ONE * size / float(sprite.texture.get_height())
    own(sprite, scenery if parent == null else parent)
    if obstacle != Vector2.ZERO:
        sprite.add_to_group(&"map_obstacle",true)
        sprite.set_meta(&"footprint",obstacle)
    return sprite

func house(point: Vector2, preset: HousePreset, building_scale: float = 1.0) -> void:
    var timber: bool = preset == HousePreset.BROWN_WOOD or preset == HousePreset.GREEN
    var wall_position: Vector2 = Vector2(0,-0.09) if timber else Vector2(-0.02,-0.02)
    var body_collision_center: Vector2 = wall_position + Vector2(0,0.8465)
    var building: Node2D = Node2D.new()
    building.name = ["House_Red","House_Front_Blue","House_Brown_Wood","House_Green"][preset] + str(serial)
    serial += 1
    building.position = point - _house_point(body_collision_center) * building_scale
    building.scale = Vector2.ONE * building_scale
    own(building,scenery)
    if timber:
        _house_shadow(building,Vector2(0.07,0.50),Vector2(2.97,1.62))
    else:
        _house_shadow(building,Vector2(0.03,0.62),Vector2(2.85,1.71))
    if preset == HousePreset.GREEN:
        _house_shadow(building,Vector2(-1.501,0.619),Vector2(1.09,1.38))
        _house_part(building,"Module_Side_02",Vector2(-1.09,0.05),Vector2(1,0))
    _house_part(building,"Down_02_Brown" if timber else "Down_01_Ivory",wall_position,Vector2(0.5,0))
    match preset:
        HousePreset.GREEN:
            _house_part(building,"Roof_03_Green",Vector2(-0.014,1.404),Vector2(0.5,0.273))
            _house_part(building,"Door_01",Vector2(0.02,-0.09),Vector2(0.5,0.06))
        HousePreset.BROWN_WOOD:
            _house_part(building,"Roof_02_Brown",Vector2(-0.005,1.37),Vector2(0.5,0.260))
            _house_part(building,"Door_03",Vector2(0.02,-0.09),Vector2(0.5,0.06))
        HousePreset.RED, HousePreset.FRONT_BLUE:
            var roof: String = "Roof_01_Red" if preset == HousePreset.RED else "Roof_01_Blue"
            _house_part(building,roof,Vector2(0,1.37),Vector2(0.5,0.257))
            _house_part(building,"Door_02",Vector2(-0.002,-0.052),Vector2(0.5,0.06))
            _house_part(building,"Chimney_01",Vector2(0.01,2.659),Vector2(0.5,0.0815))
    _house_footprint(point,Vector2(2.45,1.6816)*HOUSE_UNIT*building_scale)
    if preset == HousePreset.GREEN:
        var side_center: Vector2 = building.position + _house_point(Vector2(-1.45,0.63124))*building_scale
        _house_footprint(side_center,Vector2(0.72,1.16249)*HOUSE_UNIT*building_scale)

func _house_point(unity_point: Vector2) -> Vector2:
    return Vector2(unity_point.x,-unity_point.y)*HOUSE_UNIT

func _house_part(parent: Node2D, source: String, local_point: Vector2, pivot: Vector2) -> void:
    var sprite: Sprite2D = Sprite2D.new()
    sprite.name = source
    sprite.texture = world_texture(source)
    sprite.position = _house_point(local_point)
    sprite.scale = Vector2.ONE * (HOUSE_UNIT / HOUSE_SPRITE_PPU)
    # Unity's sprite pivot is normalized from the bottom left.
    sprite.offset = Vector2(0.5-pivot.x,pivot.y-0.5)*sprite.texture.get_size()
    own(sprite,parent)

func _house_shadow(parent: Node2D, local_point: Vector2, world_size: Vector2) -> void:
    var shadow: NinePatchRect = NinePatchRect.new()
    shadow.name = "HouseShadow"
    shadow.texture = load("res://assets/world/shadows/HouseShadow.png")
    shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
    # Opacity from Forest Village's Shadow.mat.
    shadow.modulate = Color(1,1,1,0.26666668)
    shadow.size = world_size*HOUSE_SPRITE_PPU
    shadow.position = _house_point(local_point)-world_size*HOUSE_UNIT*0.5
    shadow.scale = Vector2.ONE * (HOUSE_UNIT / HOUSE_SPRITE_PPU)
    shadow.patch_margin_left = 22
    shadow.patch_margin_right = 22
    shadow.patch_margin_top = 24
    shadow.patch_margin_bottom = 27
    own(shadow,parent)

func _house_footprint(point: Vector2, footprint: Vector2, lot: Node2D = null) -> void:
    var marker: Sprite2D = Sprite2D.new()
    marker.name = "HouseFootprint"
    marker.position = point
    marker.visible = false
    marker.set_meta(&"footprint",footprint)
    if lot != null:
        marker.set_meta(&"local_footprint",true)
    marker.add_to_group(&"map_obstacle",true)
    own(marker,scenery if lot == null else lot)

func arrow_tower() -> void:
    var tower: Sprite2D = Sprite2D.new()
    tower.name = "EastGateArrowTower"
    tower.position = TOWER_POSITION
    tower.set_script(load("res://scripts/arrow_tower.gd"))
    tower.add_to_group(&"arrow_tower",true)
    tower.add_to_group(&"map_obstacle",true)
    tower.set_meta(&"footprint",Vector2(184,98))
    tower.set(&"entrance_offset",Vector2(0,69))
    tower.set(&"staging_offset",Vector2(0,160))
    own(tower,scenery)

    var art: Sprite2D = Sprite2D.new()
    art.name = "OriginalTowerArt"
    art.texture = load("res://assets/world/props/Tower_01.png")
    art.centered = false
    var art_scale: float = 1.62
    art.scale = Vector2.ONE * art_scale
    # Anchor the original sprite at the bottom of its wooden posts.
    art.position = Vector2(0,59) - Vector2(91,260) * art_scale
    own(art,tower)

    var deck_height: float = -(art.position.y + 73.0 * art_scale)
    tower.set(&"deck_height",deck_height)
    tower.set(&"interaction_area",Rect2(art.position + Vector2(10,2) * art_scale,Vector2(163,262) * art_scale))
    # Feet are authored on the original platform, then converted to ground projections.
    var deck_slots: PackedVector2Array = PackedVector2Array()
    for y: float in [52.0,73.0,94.0]:
        for x: float in [55.0,91.0,127.0]:
            deck_slots.append((art.position + Vector2(x,y) * art_scale + Vector2(0.0,deck_height)).round())
    tower.set(&"deck_slots",deck_slots)

func surface(node_name: String, points: PackedVector2Array, color: Color, depth: int) -> void:
    var polygon: Polygon2D = Polygon2D.new()
    polygon.name = node_name
    polygon.polygon = points
    polygon.color = color
    polygon.z_index = depth
    own(polygon,map_root)

func road_stroke(node_name: String, points: PackedVector2Array, width: float, color: Color, depth: int) -> Line2D:
    var stroke: Line2D = Line2D.new()
    stroke.name = node_name
    stroke.points = points
    stroke.width = width
    stroke.default_color = color
    stroke.joint_mode = Line2D.LINE_JOINT_ROUND
    stroke.begin_cap_mode = Line2D.LINE_CAP_ROUND
    stroke.end_cap_mode = Line2D.LINE_CAP_ROUND
    stroke.round_precision = 8
    stroke.antialiased = true
    stroke.z_index = depth
    own(stroke,map_root)
    return stroke

func soften_outline(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
    for round_index: int in 2:
        var rounded: PackedVector2Array = PackedVector2Array()
        if not closed:
            rounded.append(points[0])
        for index: int in points.size() if closed else points.size()-1:
            var next: Vector2 = points[(index+1)%points.size()]
            rounded.append(points[index].lerp(next,0.17))
            rounded.append(points[index].lerp(next,0.83))
        if not closed:
            rounded.append(points[-1])
        points = rounded
    return points

func road(node_name: String, points: PackedVector2Array, width: float) -> void:
    points = soften_outline(points,false)
    road_stroke(node_name + "Verge",points,width+9.0,Color("a4916b"),-100)
    var fill: Line2D = road_stroke(node_name,points,width,Color.WHITE,-99)
    fill.texture = dirt_texture
    fill.texture_mode = Line2D.LINE_TEXTURE_TILE
    fill.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

func riverbank(layout: BattlefieldLayout, painting_bounds: Rect2) -> void:
    var lines: Array[PackedVector2Array] = [PackedVector2Array(),PackedVector2Array(),PackedVector2Array()]
    for layer: int in lines.size():
        var contour: PackedVector2Array = PackedVector2Array()
        for side: int in [-1,1]:
            var y: float = painting_bounds.position.y if side < 0 else painting_bounds.end.y
            while y <= painting_bounds.end.y and y >= painting_bounds.position.y:
                var ripples: float = sin(y*0.023+float(side)*1.2)*3.8+sin(y*0.055)*2.0
                var edges: Vector2 = layout.river_edges(y)
                var bank: float = edges.x if side < 0 else edges.y
                var trim: float = float([19.0,3.0,-15.0][layer])+ripples
                contour.append(Vector2(bank+float(side)*trim,y))
                y -= float(side)*32.0
        lines[layer] = contour
    surface("SandRiverbank",lines[0],Color("927a59"),-104)
    surface("ShallowRiverEdge",lines[1],Color("5f9ea4"),-103)
    surface("RiverWater",lines[2],Color("3d91ac"),-102)

func ground_routes(tiles: TileSet, layout: BattlefieldLayout) -> void:
    var bridge: Rect2 = layout.crossings[0]
    var ford: Rect2 = layout.crossings[layout.ford_index]
    var bridge_y: float = bridge.get_center().y
    var ford_y: float = ford.get_center().y
    var plaza: Vector2 = layout.village_square.get_center()
    road("WestApproach",PackedVector2Array([Vector2(-3240,195),Vector2(-2230,143),Vector2(-1910,138),Vector2(-1650,93),Vector2(-1390,68),Vector2(-1110,62),Vector2(-825,103),Vector2(-630,122),Vector2(-490,112),Vector2(-322,90),Vector2(bridge.position.x-62,bridge_y)]),135.0)
    road("EastApproach",PackedVector2Array([Vector2(bridge.end.x+62,bridge_y),Vector2(327,bridge_y),Vector2(442,102),Vector2(529,113),plaza]),128.0)
    road("CampToFord",PackedVector2Array([Vector2(-1330,68),Vector2(-1250,-124),Vector2(-1215,-324),Vector2(-1080,-510),Vector2(-904,-610),Vector2(-761,-691),Vector2(-589,ford_y),Vector2(-356,ford_y),Vector2(ford.position.x+3,ford_y)]),78.0)
    road("WestCampServiceLane",PackedVector2Array([Vector2(-1725,112),Vector2(-1621,251),Vector2(-1430,291),Vector2(-1240,286),Vector2(-1062,220),Vector2(-1000,81)]),50.0)
    road("WestPastureTrack",PackedVector2Array([Vector2(-1010,81),Vector2(-975,337),Vector2(-803,515),Vector2(-864,711),Vector2(-958,945),Vector2(-800,1208),Vector2(-704,2010)]),58.0)
    road("NorthWoodcuttersTrack",PackedVector2Array([Vector2(-1002,-548),Vector2(-1009,-831),Vector2(-1130,-1052),Vector2(-1061,-1304),Vector2(-1004,-2030)]),53.0)
    road("FordEastTrail",PackedVector2Array([Vector2(ford.end.x-3,ford_y),Vector2(300,ford_y-2),layout.ford_approach,Vector2(531,-638),Vector2(576,-524),Vector2(550,-390),Vector2(499,-263),Vector2(472,-146),Vector2(467,-37),Vector2(482,37),Vector2(516,96)]),57.0)
    road("WatchDoorPath",PackedVector2Array([TOWER_POSITION+Vector2(0,61),TOWER_POSITION+Vector2(-2,102),TOWER_POSITION+Vector2(-4,154),Vector2(325,108)]),48.0)
    road("HallDoorPath",PackedVector2Array([Vector2(588,-45),Vector2(588,16),Vector2(599,72)]),45.0)
    road("CottageDoorPath",PackedVector2Array([Vector2(798,-79),Vector2(789,-27),Vector2(782,29),Vector2(751,61)]),40.0)
    road("ForgeDoorPath",PackedVector2Array([Vector2(1040,-15),Vector2(1040,49),Vector2(991,91),Vector2(946,144)]),49.0)
    road("SouthCottagePath",PackedVector2Array([Vector2(790,429),Vector2(770,482),Vector2(739,498)]),43.0)
    paving_patch("WatchSillPaving",TOWER_POSITION+Vector2(0,72),Vector2(0.1,0.075),0.63)
    road("EastRetreatLane",PackedVector2Array([plaza,Vector2(765,143),Vector2(866,161),Vector2(1035,189),Vector2(1193,256),Vector2(1403,407),Vector2(1588,471),Vector2(1835,477),Vector2(2130,470),Vector2(3220,539)]),85.0)
    road("OrchardLoop",PackedVector2Array([Vector2(552,-471),Vector2(650,-359),Vector2(660,-292),Vector2(890,-271),Vector2(941,-192),Vector2(943,-79),Vector2(938,54),Vector2(914,129),Vector2(876,161)]),63.0)
    road("MillTrack",PackedVector2Array([Vector2(504,-675),Vector2(752,-769),Vector2(957,-861),Vector2(1170,-935),Vector2(1348,-1041),Vector2(1476,-1292),Vector2(1740,-1930)]),53.0)
    road("SouthFarmPath",PackedVector2Array([Vector2(604,159),Vector2(600,244),Vector2(647,309),Vector2(652,431),Vector2(713,492),Vector2(879,529),Vector2(800,746),Vector2(838,825),Vector2(971,897),Vector2(1150,865),Vector2(1350,759),Vector2(1452,573),Vector2(1488,442)]),52.0)
    road("SouthBrookLane",PackedVector2Array([Vector2(835,812),Vector2(709,911),Vector2(633,1081),Vector2(704,1308),Vector2(1070,1820)]),46.0)
    var corners: PackedVector2Array = PackedVector2Array([
        Vector2(-126,-54),Vector2(-114,-83),Vector2(-66,-98),Vector2(22,-102),Vector2(100,-90),
        Vector2(145,-54),Vector2(151,29),Vector2(114,64),Vector2(40,87),Vector2(-67,91),
        Vector2(-127,58),Vector2(-150,6),
    ])
    var verge: PackedVector2Array = PackedVector2Array()
    for index: int in corners.size():
        verge.append(plaza + corners[index]*1.035)
        corners[index] += plaza
    surface("VillageSquareVerge",soften_outline(verge,true),Color("9c8b67"),-98)
    surface("VillageSquare",soften_outline(corners,true),Color("bca17e"),-97)
    road_stroke("FordShallowBend",PackedVector2Array([Vector2(ford.position.x-4,ford_y),Vector2(0,ford_y+4),Vector2(ford.end.x+4,ford_y)]),ford.size.y-6.0,Color("77a7a9"),-101)
    var crossing: TileMapLayer = TileMapLayer.new()
    crossing.name = "FordStones"
    crossing.tile_set = tiles
    crossing.scale = Vector2(0.25,0.25)
    crossing.position.y = fposmod(ford_y,64.0)-32.0
    crossing.z_index = -100
    own(crossing,map_root)
    var first_column: int = floori(ford.position.x / 64.0)
    var last_column: int = ceili(ford.end.x / 64.0)
    var upper_row: int = floori(ford_y / 64.0)
    for x: int in range(first_column,last_column):
        crossing.set_cell(Vector2i(x,upper_row),1,Vector2i(2+(x-first_column)%4,7))

func fence_run(node_name: String, point: Vector2, count: int) -> void:
    var board_texture: AtlasTexture = AtlasTexture.new()
    board_texture.atlas = load("res://assets/world/tiles/Woodfence.png")
    board_texture.region = Rect2(1024,128,256,92)
    for index: int in count:
        var segment: Sprite2D = Sprite2D.new()
        segment.name = "%s%d" % [node_name,index]
        segment.texture = board_texture
        segment.position = point + Vector2(50.0*index,0)
        segment.scale = Vector2.ONE*0.2
        segment.offset.y = -19.0
        segment.add_to_group(&"map_obstacle",true)
        segment.set_meta(&"footprint",Vector2(50,14))
        # Low garden fencing stops movement while leaving the arrow lane open.
        segment.set_meta(&"blocks_shots",false)
        own(segment,scenery)

func paving_patch(node_name: String, center: Vector2, patch_scale: Vector2, opacity: float) -> void:
    var paving: Sprite2D = Sprite2D.new()
    paving.name = node_name
    var paving_texture: AtlasTexture = AtlasTexture.new()
    paving_texture.atlas = load("res://assets/world/tiles/Cobblestone.png")
    paving_texture.region = Rect2(0,0,768,768)
    paving.texture = paving_texture
    paving.position = center
    paving.scale = patch_scale
    paving.modulate = Color(1,1,1,opacity)
    paving.z_index = -96
    own(paving,map_root)

func village_square(center: Vector2) -> void:
    house(Vector2(588,-94),HousePreset.RED,0.98)
    house(Vector2(798,-125),HousePreset.FRONT_BLUE,0.92)
    house(Vector2(1040,-65),HousePreset.BROWN_WOOD,0.95)
    house(Vector2(748,-387),HousePreset.GREEN,0.90)
    house(Vector2(790,390),HousePreset.GREEN,0.86)
    prop("Well_01",Vector2(724,30),69,Vector2(48,36))
    prop("PopUpTent_02",Vector2(840,75),88,Vector2(76,42))
    prop("Box_03",Vector2(821,102),24,Vector2(18,15))
    prop("Box_03",Vector2(868,108),29,Vector2(21,17))
    prop("Furnace_01",Vector2(1142,15),71,Vector2(49,31))
    prop("Anvil_01",Vector2(1103,38),32,Vector2(22,18))
    prop("Box_03",Vector2(1074,-19),29,Vector2(21,17))
    prop("Sign_04",Vector2(507,27),41)
    fence_run("ForgeYardFence",Vector2(1105,74),2)
    fence_run("OrchardFence",Vector2(657,-238),4)
    fence_run("FieldFence",Vector2(847,447),3)
    arrow_tower()
    paving_patch("VillagePaving",center,Vector2(0.34,0.23),0.70)
    paving_patch("HallThreshold",Vector2(588,8),Vector2(0.12,0.15),0.53)
    paving_patch("MarketThreshold",Vector2(809,76),Vector2(0.22,0.13),0.60)
    paving_patch("ForgeYard",Vector2(1061,30),Vector2(0.25,0.17),0.55)
    prop("Grass_04_YellowGreen",Vector2(248,-47),21.0)
    prop("Stone_05_Gray",Vector2(247,-27),23.0)
    prop("Grass_04_YellowGreen",Vector2(277,-45),16.0)
    prop("Grass_04_YellowGreen",Vector2(252,191),19.0)
    prop("Plant_Flower_02_Yellow",Vector2(277,186),13.0)

func place_woods(center: Vector2, zone_name: String, size: Vector2 = Vector2(280,165)) -> void:
    var zone: Node2D = Node2D.new()
    zone.name = zone_name
    zone.position = center
    zone.add_to_group(&"forest_zone",true)
    zone.set_meta(&"size",size)
    own(zone,map_root)
    var perimeter: PackedVector2Array = PackedVector2Array([
        Vector2(-0.56,-0.32),Vector2(-0.44,-0.52),Vector2(-0.13,-0.62),Vector2(0.23,-0.48),
        Vector2(0.48,-0.42),Vector2(0.60,-0.16),Vector2(0.52,0.26),Vector2(0.30,0.54),
        Vector2(-0.05,0.53),Vector2(-0.41,0.62),Vector2(-0.56,0.26),
    ])
    for index: int in perimeter.size():
        perimeter[index] = center+perimeter[index]*size
    surface(zone_name+"Meadow",soften_outline(perimeter,true),Color(0.14,0.27,0.12,0.19),-104)
    var canopy_offsets: PackedVector2Array = PackedVector2Array([
        Vector2(-0.37,-0.28),Vector2(-0.14,-0.39),Vector2(0.18,-0.30),Vector2(0.39,-0.14),
        Vector2(-0.41,0.17),Vector2(-0.21,0.32),Vector2(0.08,0.35),Vector2(0.37,0.24),
        Vector2(-0.08,0.02),Vector2(0.17,0.09),
    ])
    var count: int = canopy_offsets.size() if size.x>340.0 else 7
    var kinds: Array[String] = ["Tree_10_Green","Tree_04_Green","Tree_07_YellowGreen","Tree_17_Green"]
    for index: int in count:
        var tree_point: Vector2 = center+canopy_offsets[index]*size
        var tree_height: float = 115.0+fposmod(float(index)*19.0+center.x,49.0)
        var kind: int = posmod(index+roundi(center.y/96.0),kinds.size())
        prop(kinds[kind],tree_point,tree_height,Vector2(29,23))
        if index%3 != 1:
            prop("Bush_03_YellowGreen",tree_point+Vector2(29,18),32.0+float(index%3)*9.0)

func field_rows(node_name: String, center: Vector2, extent: Vector2, angle: float, ground_color: Color, row_color: Color) -> void:
    var edges: PackedVector2Array = PackedVector2Array([
        Vector2(-1,-0.70),Vector2(-0.84,-0.98),Vector2(0.56,-0.99),Vector2(0.92,-0.78),
        Vector2(0.99,0.72),Vector2(0.67,0.95),Vector2(-0.79,0.98),Vector2(-0.98,0.65),
    ])
    for index: int in edges.size():
        edges[index] = center+(edges[index]*extent).rotated(angle)
    surface(node_name,soften_outline(edges,true),ground_color,-103)
    for index: int in 6:
        var y: float = lerpf(-0.72,0.70,float(index)/5.0)*extent.y
        var left: Vector2 = center+Vector2(-0.78*extent.x,y).rotated(angle)
        var right: Vector2 = center+Vector2(0.80*extent.x,y).rotated(angle)
        road_stroke(node_name+"Bed",PackedVector2Array([left,right]),6.0,row_color,-102)

func camp_yard() -> void:
    road("WestCampYard",PackedVector2Array([Vector2(-1630,175),Vector2(-1500,196),Vector2(-1345,193),Vector2(-1205,181),Vector2(-1100,128)]),96.0)
    prop("PopUpTent_02",Vector2(-1551,255),120,Vector2(105,62))
    prop("PopUpTent_02",Vector2(-1436,-38),102,Vector2(91,51))
    prop("PopUpTent_02",Vector2(-1267,277),110,Vector2(100,59))
    prop("Campfire_01",Vector2(-1483,194),55)
    prop("Campfire_01",Vector2(-1312,202),49)
    prop("Box_03",Vector2(-1505,252),33,Vector2(26,18))
    prop("Box_03",Vector2(-1340,260),36,Vector2(26,18))
    prop("WeaponRack_01",Vector2(-1150,258),53,Vector2(40,22))
    prop("Sign_04",Vector2(-1183,123),48)
    fence_run("CampEdge",Vector2(-1587,340),10)
    house(Vector2(-1799,324),HousePreset.BROWN_WOOD,0.87)
    road("WestStorePath",PackedVector2Array([Vector2(-1678,227),Vector2(-1772,250),Vector2(-1799,373)]),44.0)
    field_rows("CampPaddock",Vector2(-1826,548),Vector2(220,107),0.12,Color("8c8654"),Color("9a915e"))

func eastern_hamlets() -> void:
    # Orchard and fields span larger spaces around the tight village core.
    field_rows("NorthOrchardSoil",Vector2(1260,-652),Vector2(220,160),0.13,Color("667c48"),Color("748755"))
    for row: int in 3:
        for column: int in 5:
            var tree_point: Vector2 = Vector2(1111+column*74+row*18,-763+row*92+column*10)
            prop("Tree_07_YellowGreen" if (row+column)%3!=0 else "Tree_10_Green",tree_point,112.0+float(column%3)*9.0,Vector2(34,27))
    house(Vector2(994,-854),HousePreset.BROWN_WOOD,0.92)
    prop("Box_03",Vector2(1007,-794),43,Vector2(29,21))
    prop("Sign_04",Vector2(730,-797),46)
    road("OrchardHousePath",PackedVector2Array([Vector2(940,-852),Vector2(998,-797),Vector2(1076,-754)]),43.0)
    fence_run("OrchardNorthRail",Vector2(1128,-844),7)
    fence_run("OrchardSouthRail",Vector2(1196,-469),6)
    road("NorthFarmLane",PackedVector2Array([Vector2(1470,-1260),Vector2(1672,-1164),Vector2(1793,-1027),Vector2(1797,-880)]),46.0)
    house(Vector2(1752,-998),HousePreset.GREEN,0.87)
    fence_run("NorthFarmRail",Vector2(1634,-930),5)
    field_rows("HerbGarden",Vector2(1872,-757),Vector2(190,115),0.17,Color("7e8352"),Color("8e8b5b"))
    house(Vector2(1333,155),HousePreset.RED,0.88)
    house(Vector2(1508,195),HousePreset.FRONT_BLUE,0.94)
    house(Vector2(1647,229),HousePreset.BROWN_WOOD,0.77)
    road("HamletFronts",PackedVector2Array([Vector2(1193,256),Vector2(1333,208),Vector2(1501,254),Vector2(1632,279),Vector2(1774,342),Vector2(1845,474)]),44.0)
    prop("Well_01",Vector2(1563,267),59,Vector2(36,27))
    prop("Furnace_01",Vector2(1720,271),59,Vector2(51,30))
    fence_run("HamletRail",Vector2(1310,84),5)
    field_rows("EastWheatA",Vector2(1837,185),Vector2(212,97),0.03,Color("a69a5f"),Color("b2a368"))
    field_rows("EastWheatB",Vector2(2031,642),Vector2(219,100),0.03,Color("928955"),Color("a09860"))
    field_rows("SouthWheatA",Vector2(1180,665),Vector2(253,118),-0.26,Color("9f955d"),Color("aaa266"))
    field_rows("SouthWheatB",Vector2(1222,1092),Vector2(284,151),-0.08,Color("a19056"),Color("b2a163"))
    field_rows("SouthVegetables",Vector2(1642,936),Vector2(165,119),0.29,Color("7b7f50"),Color("8b905b"))
    house(Vector2(1024,789),HousePreset.BROWN_WOOD,0.82)
    house(Vector2(1190,803),HousePreset.GREEN,0.84)
    road("BarnDoorPath",PackedVector2Array([Vector2(1019,831),Vector2(1108,868),Vector2(1190,852)]),36.0)
    prop("Box_03",Vector2(1075,819),38,Vector2(25,17))
    prop("PopUpTent_02",Vector2(1280,834),96,Vector2(80,45))
    prop("Sign_04",Vector2(1494,535),46)
    fence_run("FarmBottomRail",Vector2(1055,962),5)

func wilderness(layout: BattlefieldLayout) -> void:
    var centers: Array[Vector2] = [
        Vector2(-1900,-1180),Vector2(-1510,-1098),Vector2(-646,-1215),Vector2(-432,-1036),
        Vector2(-1928,-489),Vector2(-1579,-601),Vector2(-745,-414),Vector2(-514,-126),
        Vector2(-2060,953),Vector2(-1661,1084),Vector2(-429,935),Vector2(-542,1262),
        Vector2(406,-1283),Vector2(786,-1238),Vector2(1268,-1333),Vector2(2117,-1090),
        Vector2(339,-545),Vector2(1434,-229),Vector2(2013,-321),Vector2(396,382),
        Vector2(594,676),Vector2(370,1216),Vector2(876,1440),Vector2(1920,1180),
    ]
    var extents: Array[Vector2] = [
        Vector2(660,420),Vector2(480,358),Vector2(505,370),Vector2(370,222),
        Vector2(516,370),Vector2(391,298),Vector2(375,239),Vector2(280,165),
        Vector2(525,374),Vector2(461,300),Vector2(380,232),Vector2(430,345),
        Vector2(425,430),Vector2(480,384),Vector2(470,332),Vector2(540,370),
        Vector2(245,234),Vector2(393,325),Vector2(490,375),Vector2(280,165),
        Vector2(220,200),Vector2(415,325),Vector2(376,249),Vector2(590,340),
    ]
    for index: int in centers.size():
        place_woods(centers[index],"Woodland%d" % (index+1),extents[index])
    var rows: Array[float] = [-1480.0,-1280.0,-1044.0,-910.0,-849.0,-640.0,-529.0,-381.0,-230.0,-77.0,248.0,431.0,568.0,682.0,833.0,1050.0,1240.0,1462.0,1698.0]
    for index: int in rows.size():
        for side: int in [-1,1]:
            var y: float = rows[index]+float(side)*15.0
            var x: float = layout.river_center(y)+float(side)*(layout.river_half_width+9.0)
            prop("Plant_Aquatic_Reed_03",Vector2(x,y),43.0+fposmod(float(index)*13.0,15.0))
            if index%3==1:
                prop("Stone_05_Gray",Vector2(x+float(side)*31.0,y+23.0),28.0)
    prop("Stone_01_Gray",Vector2(-729,-208),46,Vector2(34,25))
    prop("Stone_05_Gray",Vector2(208,300),35,Vector2(30,19))
    prop("Stone_01_Gray",Vector2(-818,760),60,Vector2(48,30))
    prop("Stone_05_Gray",Vector2(-788,788),30)
    prop("Sign_04",Vector2(-1012,-561),48)
    prop("Sign_04",Vector2(-249,-819),46)
    prop("Campfire_01",Vector2(-960,1011),52)
    prop("Well_01",Vector2(818,1095),59,Vector2(42,31))
    prop("Sign_04",Vector2(680,1070),47)

func ground_tiles(tiles: TileSet, area: Rect2) -> void:
    var ground: TileMapLayer = TileMapLayer.new()
    ground.name = "MeadowTiles"
    ground.tile_set = tiles
    ground.scale = Vector2(0.25,0.25)
    ground.z_index = -105
    own(ground,map_root)
    # Original Atlas's transitions indexed by dark NW/NE/SE/SW corner flags.
    var meadow_atlas: Array[Vector2i] = [
        Vector2i(4,3),Vector2i(7,4),Vector2i(6,4),Vector2i(4,4),
        Vector2i(6,3),Vector2i(2,3),Vector2i(2,4),Vector2i(1,3),
        Vector2i(7,3),Vector2i(5,4),Vector2i(3,3),Vector2i(0,3),
        Vector2i(3,4),Vector2i(0,4),Vector2i(1,4),Vector2i(0,2),
    ]
    var corners: Array[Vector2i] = [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]
    for x: int in range(floori(area.position.x/64.0),ceili(area.end.x/64.0)):
        for y: int in range(floori(area.position.y/64.0),ceili(area.end.y/64.0)):
            var mask: int = 0
            for index: int in corners.size():
                var corner: Vector2i = Vector2i(x,y)+corners[index]
                var dark_patch: float = sin(float(corner.x)*0.223)-0.64*cos(float(corner.y)*0.32+sin(float(corner.x)*0.23))+sin(float(corner.x-corner.y)*0.35)*0.28
                if dark_patch>1.02:
                    mask |= 1<<index
            var meadow_tile: Vector2i = Vector2i(7,5) if mask==0 and posmod(x*13+y*7,5)==0 else meadow_atlas[mask]
            ground.set_cell(Vector2i(x,y),0,meadow_tile)

func bridge_piece(parent: Node2D, node_name: String, region: Rect2, world_bounds: Rect2, layer: int) -> void:
    var piece: Sprite2D = Sprite2D.new()
    piece.name = node_name
    var texture: AtlasTexture = AtlasTexture.new()
    texture.atlas = load("res://assets/world/tiles/Forest_Road.png")
    texture.region = region
    texture.filter_clip = true
    piece.texture = texture
    piece.centered = false
    piece.position = world_bounds.position
    piece.scale = world_bounds.size / region.size
    piece.z_index = layer
    own(piece,parent)

func stone_bridge(crossing: Rect2) -> void:
    var bridge: Node2D = Node2D.new()
    bridge.name = "StoneBridge"
    bridge.position = crossing.get_center()
    own(bridge,map_root)
    var span: float = crossing.size.x * 0.5 + 40.0
    var half_lane: float = crossing.size.y * 0.5
    for side: float in [-1.0,1.0]:
        var bank: PackedVector2Array = PackedVector2Array()
        for corner: Vector2 in [
            Vector2(span-20,-half_lane-5),Vector2(span+12,-half_lane-4),
            Vector2(span+52,-half_lane+17),Vector2(span+58,-half_lane+41),
            Vector2(span+67,half_lane-36),Vector2(span+44,half_lane-11),
            Vector2(span+16,half_lane+3),Vector2(span-21,half_lane+4),
        ]:
            bank.append(Vector2(side*corner.x,corner.y)+bridge.position)
        surface("EastBridgeFooting" if side > 0 else "WestBridgeFooting",soften_outline(bank,true),Color("aa9980"),-98)
        paving_patch("EastStoneApproach" if side > 0 else "WestStoneApproach",
            bridge.position+Vector2(side*(span+29),0),Vector2(0.16,0.18),0.60)
    var deck_rows: int = 3
    var row_height: float = crossing.size.y / float(deck_rows)
    for row: int in deck_rows:
        var texture_y: float = [1620.0,1627.0,1618.0][row]
        bridge_piece(bridge,"DeckCourse%d" % row,Rect2(529,texture_y,733,87),
            Rect2(-span,-half_lane+float(row)*row_height,span*2,row_height+0.5),-95)
    bridge_piece(bridge,"FarParapet",Rect2(548,1564,697,54),Rect2(-span+8,-half_lane-23,(span-8)*2,30),-94)
    bridge_piece(bridge,"NearParapet",Rect2(548,1716,697,55),Rect2(-span+8,half_lane-6,(span-8)*2,34),1)

func build() -> void:
    map_root = Node2D.new()
    map_root.name = "Battlefield"
    map_root.y_sort_enabled = true
    map_root.set_script(load("res://scripts/battlefield.gd"))
    var layout: BattlefieldLayout = load("res://data/river_village.tres")
    map_root.set(&"layout",layout)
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
    var painting_bounds: Rect2 = layout.bounds.grow(1024.0)
    ground_tiles(tiles,painting_bounds)
    riverbank(layout,painting_bounds)
    ground_routes(tiles,layout)
    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    own(scenery,map_root)
    stone_bridge(layout.crossings[0])
    wilderness(layout)
    camp_yard()
    village_square(layout.village_square.get_center())
    eastern_hamlets()
    var packed: PackedScene = PackedScene.new()
    packed.pack(map_root)
    var error: Error = ResourceSaver.save(packed,"res://scenes/battlefield.tscn")
    print("Battlefield saved: ",error)
    map_root.free()
    quit(error)
