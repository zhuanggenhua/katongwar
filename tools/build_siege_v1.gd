extends "res://tools/build_battlefield.gd"
## 攻城 v3：单墙单门、曲街与分层地貌。
const STREETS = preload("res://tools/creek_street_tiles.gd")
const WALL_X: float = -400.0
const WALL_SCALE: float = 0.6
const GATE_HALF: float = 723.0

func build() -> void:
    var layout: BattlefieldLayout = BattlefieldLayout.new()
    layout.bounds = Rect2(-2800, -1600, 6400, 3200)
    layout.ford_index = -1
    layout.deployment_zones = [Rect2(-2150, -1100, 1550, 2200), Rect2(860, -1150, 1550, 2300)]
    layout.spawn_points = PackedVector2Array([Vector2(-760, -240), Vector2(-760, 240), Vector2(-1320, -760), Vector2(-1320, 760), Vector2(1040, -240), Vector2(1040, 240), Vector2(1560, -560), Vector2(1560, 560)])
    layout.retreat_zones = [Rect2(-2800, -900, 200, 1800), Rect2(3400, -900, 200, 1800)]
    layout.village_square = Rect2(-1900, -360, 380, 380)
    layout.objective_name = "内城旗台"
    layout.capture_seconds = 20.0
    var err: Error = ResourceSaver.save(layout, "res://data/siege_v1_layout.tres")
    assert(err == OK)
    var field: LegionBattlefield = LegionBattlefield.new()
    field.name = "SiegeBattlefield"
    field.layout = load("res://data/siege_v1_layout.tres")
    field.draw_river_ripples = false
    field.y_sort_enabled = true
    map_root = field
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256, 256)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Field.png"), 0)
    ground_tiles(tiles, layout.bounds.grow(128.0))
    var meadow: TileMapLayer = field.get_node("MeadowTiles") as TileMapLayer
    var meadow_paint: ShaderMaterial = ShaderMaterial.new()
    meadow_paint.shader = preload("res://assets/village/creek_meadow.gdshader")
    meadow.material = meadow_paint
    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    own(scenery, field)
    _ground(field)
    _defenses()
    _town()
    _exterior(field)
    var packed: PackedScene = PackedScene.new()
    err = packed.pack(field)
    if err == OK:
        err = ResourceSaver.save(packed, "res://scenes/siege_battlefield.tscn")
    field.free()
    print("siege battlefield save: ", err)
    quit(err)

func _ground(field: LegionBattlefield) -> void:
    var dirt = STREETS.new(20.0)
    dirt.court(PackedVector2Array([Vector2(-2750,-1450),Vector2(-680,-1450),Vector2(-500,-750),Vector2(-500,750),Vector2(-680,1450),Vector2(-2750,1450)]))
    dirt.lane(PackedVector2Array([Vector2(-400,0),Vector2(250,30),Vector2(1000,0),Vector2(1800,70),Vector2(3200,-30)]), 320.0)
    dirt.lane(PackedVector2Array([Vector2(150,0),Vector2(650,-270),Vector2(1200,-500),Vector2(2500,-900)]), 200.0)
    dirt.lane(PackedVector2Array([Vector2(250,0),Vector2(700,300),Vector2(1350,560),Vector2(3000,1000)]), 220.0)
    var road: MeshInstance2D = dirt.layer(load("res://assets/world/tiles/Forest_Road.png"), false, "ApproachDirt", -101)
    own(road, field)
    var stone = STREETS.new(16.0)
    stone.court(PackedVector2Array([Vector2(-850,-210),Vector2(-480,-210),Vector2(-420,0),Vector2(-480,210),Vector2(-850,200),Vector2(-940,40)]))
    stone.court(PackedVector2Array([Vector2(-1920,-350),Vector2(-1610,-360),Vector2(-1500,-220),Vector2(-1530,20),Vector2(-1820,70),Vector2(-1970,-80)]))
    stone.court(PackedVector2Array([Vector2(-2300,450),Vector2(-1970,430),Vector2(-1890,580),Vector2(-1990,780),Vector2(-2290,790),Vector2(-2370,610)]))
    stone.lane(PackedVector2Array([Vector2(-700,0),Vector2(-960,-120),Vector2(-1210,-270),Vector2(-1500,-200),Vector2(-1700,-160)]), 170.0)
    stone.lane(PackedVector2Array([Vector2(-720,-40),Vector2(-940,-400),Vector2(-1270,-690),Vector2(-1700,-650),Vector2(-2030,-410),Vector2(-1790,-200)]), 165.0)
    stone.lane(PackedVector2Array([Vector2(-720,60),Vector2(-1000,340),Vector2(-1330,570),Vector2(-1710,610),Vector2(-2110,610),Vector2(-2400,260),Vector2(-1850,-150)]), 165.0)
    var paved: MeshInstance2D = stone.layer(load("res://assets/world/tiles/Cobblestone.png"), true, "CurvedStreets", -100)
    own(paved, field)

func _defenses() -> void:
    var gate: SiegeGate = load("res://scenes/fortifications/siege_v3_gate.tscn").instantiate() as SiegeGate
    gate.name = "MainGate"
    gate.position = Vector2(WALL_X, 0)
    gate.id = &"main_gate"
    gate.closed_texture = load("res://assets/fortifications/v4_gate_closed.png")
    gate.open_texture = load("res://assets/fortifications/v4_gate_open.png")
    gate.broken_texture = load("res://assets/fortifications/v4_gate_broken.png")
    (gate.get_node("Appearance") as Sprite2D).texture = gate.closed_texture
    gate.add_to_group(&"siege_structure", true)
    own(gate, scenery)
    for side: int in [-1, 1]:
        _wall(side)
    _tower("NorthWoodTower", Vector2(-720,-1050))
    _tower("SouthWoodTower", Vector2(-1150,870))

func _wall(side: int) -> void:
    var length: float = 1600.0 - GATE_HALF
    var wall: Sprite2D = Sprite2D.new()
    wall.name = "NorthWall" if side < 0 else "SouthWall"
    wall.position = Vector2(WALL_X, side * (GATE_HALF + length * 0.5))
    wall.set_script(load("res://scripts/arrow_tower.gd"))
    wall.set_meta(&"footprint", Vector2(198, length))
    wall.set_meta(&"fortification_name", "城墙")
    wall.add_to_group(&"map_obstacle", true)
    wall.add_to_group(&"arrow_tower", true)
    wall.set("deck_height", 52.0)
    wall.set("entrance_offset", Vector2(-140, 0))
    wall.set("staging_offset", Vector2(-235, 0))
    wall.set("interaction_area", Rect2(-105, -length*0.5, 210, length))
    var slots: PackedVector2Array = PackedVector2Array()
    for row: int in 5:
        for col: int in 2:
            slots.append(Vector2(-40.0 + col*35.0, (row-2)*38.0 + 52.0))
    wall.set("deck_slots", slots)
    own(wall, scenery)
    var remaining: float = length
    var y: float = -length * 0.5
    var i: int = 0
    while remaining > 0.0:
        var span: float = minf(639.0, remaining)
        if side < 0 and i == 0:
            span = length - floorf(length / 639.0) * 639.0
        var tex: AtlasTexture = AtlasTexture.new()
        tex.atlas = load("res://assets/fortifications/siege_wall_v3_masonry.png")
        var source_y: float = 1065.0 - span / WALL_SCALE if side < 0 and i == 0 else 0.0
        tex.region = Rect2(0,source_y,1024,span / WALL_SCALE)
        tex.filter_clip = true
        var art: Sprite2D = Sprite2D.new()
        art.name = "Masonry%d" % i
        art.texture = tex
        art.scale = Vector2.ONE * WALL_SCALE
        art.position.y = y + span * 0.5
        own(art, wall)
        remaining -= span
        y += span
        i += 1

func _tower(label: String, point: Vector2) -> void:
    var art: Sprite2D = prop("Tower_01", point, 278.0, Vector2(100,65))
    art.name = label
    art.scale = Vector2.ONE

func _flag(point: Vector2, label: String) -> void:
    var art: Sprite2D = Sprite2D.new()
    art.name = label
    art.texture = load("res://assets/fortifications/siege_banner_plaza.png")
    art.position = point
    art.scale = Vector2.ONE * 0.085
    own(art, scenery)

func _town() -> void:
    _flag(Vector2(-1710,-160), "MainCaptureBanner")
    _flag(Vector2(-2100,600), "SouthCaptureBanner")
    var blocks: Array = [
        [Vector2(-950,-580),HousePreset.RED], [Vector2(-1270,-1120),HousePreset.FRONT_BLUE],
        [Vector2(-1500,-900),HousePreset.GREEN], [Vector2(-1850,-910),HousePreset.RED],
        [Vector2(-2410,-510),HousePreset.FRONT_BLUE],
        [Vector2(-1450,-510),HousePreset.GREEN], [Vector2(-1660,-540),HousePreset.RED],
        [Vector2(-890,240),HousePreset.BROWN_WOOD], [Vector2(-1240,200),HousePreset.FRONT_BLUE],
        [Vector2(-1410,240),HousePreset.RED], [Vector2(-1640,330),HousePreset.GREEN],
        [Vector2(-1120,840),HousePreset.GREEN], [Vector2(-1430,960),HousePreset.FRONT_BLUE],
        [Vector2(-1750,960),HousePreset.RED],
        [Vector2(-2430,910),HousePreset.GREEN], [Vector2(-2480,-80),HousePreset.RED],
        [Vector2(-760,-850),HousePreset.BROWN_WOOD], [Vector2(-2100,-1150),HousePreset.GREEN], [Vector2(-2600,-1050),HousePreset.RED], [Vector2(-2600,1180),HousePreset.BROWN_WOOD],
        [Vector2(-2420,180),HousePreset.FRONT_BLUE], [Vector2(-2200,-310),HousePreset.GREEN]
    ]
    for block: Array in blocks:
        house(block[0], block[1], 1.06)
    _wide_house(Vector2(-2160,-780), "Orange")
    _wide_house(Vector2(-2050,1050), "DarkGray")
    # 两座民居碰撞边缘相距约 169，供单队穿行。
    house(Vector2(-1325,-206), HousePreset.RED, 0.9)
    house(Vector2(-1015,-206), HousePreset.FRONT_BLUE, 0.9)
    prop("PopUpTent_02", Vector2(-1960,270), 105.0)
    prop("PopUpTable_01", Vector2(-2080,260), 64.0)
    prop("Carriage_01", Vector2(-2260,-930), 76.0, Vector2(60,35))
    prop("Box_03", Vector2(-860,-480), 42.0)
    prop("Log_Pile_01", Vector2(-1560,1030), 54.0)
    prop("Tree_03_Green", Vector2(-680,-1250), 150.0, Vector2(45,40))
    prop("Tree_08_Green", Vector2(-2600,450), 145.0, Vector2(45,40))
    for item: Array in [
        ["Well_01", Vector2(-1900,170), 65.0],
        ["PopUpTent_03", Vector2(-2300,390), 96.0],
        ["PopUpTable_03", Vector2(-2250,420), 54.0],
        ["PopUpTent_04", Vector2(-2250,-1070), 90.0],
        ["Box_03", Vector2(-1980,355), 34.0],
        ["Box_02_Open", Vector2(-2330,430), 31.0],
        ["Straw_02", Vector2(-2190,365), 35.0],
        ["Plant_Flower_02_Yellow", Vector2(-1780,810), 22.0],
        ["Bush_02_Green", Vector2(-2370,-300), 38.0],
        ["Stone_02_Gray", Vector2(-2550,700), 32.0],
        ["Plant_Flower_02_Yellow", Vector2(-2450,-700), 24.0],
        ["Plant_Flower_02_Yellow", Vector2(-1780,-1050), 22.0],
        ["Bush_02_Green", Vector2(-2370,780), 45.0],
        ["Box_03", Vector2(-2220,440), 31.0],
        ["Carriage_01", Vector2(-2530,1060), 75.0],
        ["PopUpTent_01", Vector2(-2080,420), 92.0],
        ["PopUpTable_02", Vector2(-2135,440), 52.0],
        ["Box_02", Vector2(-2185,480), 30.0],
        ["Box_01", Vector2(-2010,475), 30.0],
        ["Straw_03", Vector2(-2360,850), 38.0],
        ["Tree_10_Green", Vector2(-2500,-900), 120.0],
        ["Tree_04_Green", Vector2(-2320,-1190), 125.0],
        ["Tree_07_YellowGreen", Vector2(-2550,680), 115.0],
        ["Tree_17_Green", Vector2(-1900,1210), 120.0],
        ["Grass_04_YellowGreen", Vector2(-2470,600), 28.0],
        ["Grass_04_YellowGreen", Vector2(-1840,-1160), 25.0],
        ["Plant_Flower_02_Yellow", Vector2(-2290,-650), 24.0],
        ["Plant_Flower_02_Yellow", Vector2(-2450,1020), 23.0],
        ["Stone_01_Gray", Vector2(-1910,1110), 29.0],
    ]:
        _town_prop(item[0], item[1], item[2])
    _garden_fence(Vector2(-2530,-680), 4)
    _garden_fence(Vector2(-2350,1160), 4)
    _palisade(Vector2(-700,-1430))
    _palisade(Vector2(-700,1500))

func _palisade(point: Vector2) -> void:
    var fence: Sprite2D = Sprite2D.new()
    fence.name = "PalisadeDecoration%d" % serial
    serial += 1
    fence.texture = load("res://assets/fortifications/v4_palisade_wall.png")
    fence.position = point
    fence.scale = Vector2.ONE * 0.34
    own(fence, scenery)

func _garden_fence(point: Vector2, count: int) -> void:
    var texture: AtlasTexture = AtlasTexture.new()
    texture.atlas = load("res://assets/world/tiles/Woodfence.png")
    texture.region = Rect2(1024, 128, 256, 92)
    for index: int in count:
        var segment: Sprite2D = Sprite2D.new()
        segment.name = "GardenFence%d_%d" % [serial, index]
        segment.texture = texture
        segment.position = point + Vector2(index * 50.0, 0)
        segment.scale = Vector2.ONE * 0.2
        segment.offset.y = -19.0
        own(segment, scenery)
    serial += 1

func _town_prop(asset: String, point: Vector2, size: float) -> void:
    var shadow: Sprite2D = Sprite2D.new()
    shadow.name = "PropShadow%d" % serial
    shadow.texture = world_texture("Shadow")
    shadow.position = point
    shadow.scale = Vector2.ONE * size / 104.0
    shadow.modulate.a = 0.35
    own(shadow, scenery)
    prop(asset, point, size)

func _wide_house(point: Vector2, roof_color: String) -> void:
    var building: Node2D = Node2D.new()
    building.name = "WideHouse%d" % serial
    serial += 1
    building.position = point
    own(building, scenery)
    _house_shadow(building, Vector2(0, 0.2), Vector2(3.8, 1.7))
    for index: int in 2:
        var x: float = (index - 0.5) * 112.0
        var body: Sprite2D = Sprite2D.new()
        body.texture = world_texture("Down_Width_01_Ivory")
        body.position = Vector2(x, -65)
        body.scale = Vector2.ONE * 0.64
        own(body, building)
        var roof: Sprite2D = Sprite2D.new()
        roof.texture = world_texture(("Roof_Width_01_" if index == 0 else "Roof_Width_01_End_") + roof_color)
        roof.position = Vector2(x, -144)
        roof.scale = Vector2.ONE * 0.64
        own(roof, building)
    _house_footprint(point, Vector2(224, 105))

func _decal(field: LegionBattlefield, label: String, file: String, point: Vector2, factor: Vector2, depth: int) -> void:
    var sprite: Sprite2D = Sprite2D.new()
    sprite.name = label
    sprite.texture = load("res://assets/fortifications/" + file + ".png")
    sprite.position = point
    sprite.scale = factor
    sprite.z_index = depth
    own(sprite, field)

func _exterior(field: LegionBattlefield) -> void:
    for point: Vector2 in [Vector2(400,-1250),Vector2(1200,-1350),Vector2(1850,-1380),Vector2(2550,-1350),Vector2(3200,-1100),Vector2(500,1250),Vector2(1200,1350),Vector2(1950,1370),Vector2(2850,1300),Vector2(3250,900)]:
        place_woods(point, "ExteriorForest%d" % serial, Vector2(360,220))
        serial += 1
    for point: Vector2 in [Vector2(420,-390),Vector2(900,320),Vector2(1300,-650),Vector2(1900,-650),Vector2(1100,700),Vector2(2850,600)]:
        prop("Bush_02_Green", point, 55.0)
    for point: Vector2 in [Vector2(500,-750),Vector2(1550,-850),Vector2(1100,850),Vector2(2750,-750)]:
        prop("Stone_02_Gray", point, 50.0, Vector2(34,24))
