extends "res://tools/build_battlefield.gd"
## 1:1 风格换皮对照验证场景：以 CraftPix Free Village (01.jpg) 为构图蓝本，
## 100% 使用 LayerLab Forest Village 原厂素材 + 仅补的 v4_palisade_wall.png 重建同尺度村口防线。

const STREETS = preload("res://tools/creek_street_tiles.gd")

func build() -> void:
    var root_node: Node2D = Node2D.new()
    root_node.name = "CraftPixStyleDemo"
    root_node.y_sort_enabled = true
    map_root = root_node

    var cam: Camera2D = Camera2D.new()
    cam.name = "Camera2D"
    cam.position = Vector2(0, 0)
    cam.zoom = Vector2(1.0, 1.0)
    own(cam, root_node)

    # 1. 原厂草地底图 + creek_meadow 柔和草地着色器（零脏泥贴图）
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256, 256)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Field.png"), 0)
    ground_tiles(tiles, Rect2(-960, -640, 1920, 1280))
    var meadow: TileMapLayer = root_node.get_node("MeadowTiles") as TileMapLayer
    var meadow_mat: ShaderMaterial = ShaderMaterial.new()
    meadow_mat.shader = load("res://assets/village/creek_meadow.gdshader")
    meadow.material = meadow_mat

    # 2. 严格复刻参考图 01.jpg 的 T/L 型村口暖土+鹅卵石主街
    var earth = STREETS.new(10.0)
    earth.lane(PackedVector2Array([Vector2(285, 520), Vector2(285, 320), Vector2(285, 40), Vector2(285, -145)]), 148.0)
    earth.lane(PackedVector2Array([Vector2(780, -145), Vector2(285, -145), Vector2(-175, -145), Vector2(-195, -240), Vector2(-195, -520)]), 156.0)
    earth.court(PackedVector2Array([
        Vector2(170, -240), Vector2(410, -240), Vector2(420, -45), Vector2(170, -45)
    ]))
    own(earth.layer(load("res://assets/world/tiles/Forest_Road.png"), false, "VillageRoadBase", -101), root_node)

    var cobble = STREETS.new(10.0)
    cobble.lane(PackedVector2Array([Vector2(285, 520), Vector2(285, 320), Vector2(285, 40), Vector2(285, -145)]), 132.0)
    cobble.lane(PackedVector2Array([Vector2(780, -145), Vector2(285, -145), Vector2(-175, -145), Vector2(-195, -240), Vector2(-195, -520)]), 138.0)
    cobble.court(PackedVector2Array([
        Vector2(185, -225), Vector2(395, -225), Vector2(405, -60), Vector2(185, -60)
    ]))
    own(cobble.layer(load("res://assets/world/tiles/Cobblestone.png"), true, "VillageCobbleTop", -100), root_node)

    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    own(scenery, root_node)

    # 3. 建筑群（严格对照 CraftPix 01.jpg 构图与紧凑密度）
    # 左上主屋 + 门前蓝棚摊位 + 木箱/柴堆/斧桩/马车/路灯
    house(Vector2(-470, -295), HousePreset.FRONT_BLUE, 1.38)
    _ground_shadow(Vector2(-470, -145), Vector2(165, 65))
    prop("PopUpTent_03", Vector2(-470, -165), 118.0)
    prop("PopUpTable_01", Vector2(-470, -140), 58.0)
    prop("Box_03", Vector2(-600, -110), 46.0)
    prop("Log_Pile_01", Vector2(-450, -82), 54.0)
    prop("Stump_Axe_01", Vector2(-455, -22), 42.0)
    prop("Carriage_01", Vector2(-335, -92), 92.0)
    prop("Lamp_01", Vector2(-285, -195), 76.0)

    # 顶部中右两座紧邻联排民居 + 中间遮阳棚衔接
    house(Vector2(115, -345), HousePreset.FRONT_BLUE, 1.32)
    _ground_shadow(Vector2(345, -290), Vector2(130, 52))
    prop("PopUpTent_02", Vector2(345, -310), 116.0)
    prop("PopUpTable_02", Vector2(345, -285), 56.0)
    house(Vector2(560, -345), HousePreset.RED, 1.32)

    # 中左庭院水井（放在清爽绿草地上）
    _ground_shadow(Vector2(-245, 115), Vector2(105, 58))
    prop("Well_01", Vector2(-245, 95), 108.0)

    # 中央路边集市摊位 + 木桶 + 货车 + 路灯
    _ground_shadow(Vector2(115, 42), Vector2(128, 60))
    prop("PopUpTent_01", Vector2(115, 22), 118.0)
    prop("Ork_01", Vector2(115, 52), 46.0)
    prop("Carriage_01", Vector2(108, 148), 86.0)
    prop("Lamp_02", Vector2(195, 138), 78.0)

    # 右中大型转角民居 + 铁砧/木箱工坊角落
    house(Vector2(565, 85), HousePreset.FRONT_BLUE, 1.48)
    prop("Anvil_01", Vector2(685, 165), 42.0)
    prop("Box_01", Vector2(440, 155), 44.0)

    # 4. 底部防线尖木栅栏 + 跨路木门框（使用基于免费包转绘的 v4_palisade_wall.png + 原厂 Woodfence 门头）
    _palisade_row(Vector2(-320, 345), Vector2(165, 345), 6)
    _palisade_row(Vector2(410, 345), Vector2(740, 345), 4)
    _wood_gate_arch(Vector2(285, 338))

    # 左侧纵向木栅围栏（原厂 Woodfence 竖段 + 底部断木残桩与石块，呼应参考图左下角）
    _vertical_woodfence(Vector2(-665, -420), 14)
    prop("Tree_Log_01", Vector2(-625, 315), 54.0)
    prop("Tree_Stump_01", Vector2(-560, 295), 44.0)
    prop("Log_Pile_02", Vector2(-435, 355), 58.0)
    prop("Stone_02_Gray", Vector2(-515, 240), 42.0)
    prop("Stone_01_Gray", Vector2(-615, 125), 34.0)

    # 左下角内侧补一座原版体量小木塔 Tower_01（不放大）
    _ground_shadow(Vector2(-525, 168), Vector2(125, 62))
    var tower: Sprite2D = prop("Tower_01", Vector2(-525, 140), 210.0)
    tower.name = "VillageWatchTower"

    # 5. 原厂草叶、小花、碎石微装饰（打破大平绿草但不喧宾夺主）
    for pt: Vector2 in [
        Vector2(-555, 25), Vector2(-395, 165), Vector2(-125, 25), Vector2(-90, 225),
        Vector2(-315, 255), Vector2(45, 240), Vector2(-120, -250), Vector2(40, -105),
        Vector2(-590, 200), Vector2(420, -55)
    ]:
        prop("Grass_04_YellowGreen", pt, 24.0)
    for pt: Vector2 in [Vector2(-360, 45), Vector2(-150, 195), Vector2(30, -205), Vector2(-510, -20)]:
        prop("Plant_Flower_02_Yellow", pt, 18.0)
    for pt: Vector2 in [Vector2(-580, 75), Vector2(-180, 260), Vector2(180, 240)]:
        prop("Stone_05_Gray", pt, 22.0)

    # 6. 放置一小队我方真实 3x3 侧向士兵守在木门后（展示真实角色尺度融合）
    var stats: TroopStats = load("res://data/shield_guard.tres")
    for row: int in 2:
        for col: int in 3:
            var unit: Node2D = stats.visual_scene.instantiate() as Node2D
            unit.name = "DemoGuard_%d_%d" % [row, col]
            unit.position = Vector2(240.0 + float(col) * 42.0, 225.0 + float(row) * 34.0)
            own(unit, scenery)

    var packed: PackedScene = PackedScene.new()
    var err: Error = packed.pack(root_node)
    if err == OK:
        err = ResourceSaver.save(packed, "res://scenes/craftpix_style_demo.tscn")
    root_node.free()
    print("craftpix_style_demo save: ", err)
    quit(err)

func _palisade_row(start: Vector2, finish: Vector2, count: int) -> void:
    var tex: Texture2D = load("res://assets/fortifications/v4_palisade_wall.png")
    for i: int in count:
        var t: float = float(i) / float(maxi(1, count - 1)) if count > 1 else 0.5
        var pos: Vector2 = start.lerp(finish, t)
        _ground_shadow(pos + Vector2(0, 12), Vector2(118, 36))
        var sp: Sprite2D = Sprite2D.new()
        sp.name = "Palisade_%d" % serial
        serial += 1
        sp.texture = tex
        sp.position = pos
        sp.offset.y = -float(tex.get_height()) * 0.42
        sp.scale = Vector2.ONE * 0.255
        own(sp, scenery)

func _wood_gate_arch(center: Vector2) -> void:
    # 直接裁取 LayerLab 原厂 Woodfence.png 顶部正中的木门梁结构，画风 100% 原生
    var atlas_tex: AtlasTexture = AtlasTexture.new()
    atlas_tex.atlas = load("res://assets/world/tiles/Woodfence.png")
    atlas_tex.region = Rect2(745, 20, 290, 205)
    var arch: Sprite2D = Sprite2D.new()
    arch.name = "VillageWoodGateArch"
    arch.texture = atlas_tex
    arch.position = center
    arch.offset.y = -55.0
    arch.scale = Vector2(0.86, 0.86)
    own(arch, scenery)

func _vertical_woodfence(top_pos: Vector2, count: int) -> void:
    var post_tex: AtlasTexture = AtlasTexture.new()
    post_tex.atlas = load("res://assets/world/tiles/Woodfence.png")
    post_tex.region = Rect2(600, 520, 72, 230)
    for i: int in count:
        var sp: Sprite2D = Sprite2D.new()
        sp.name = "SideFence_%d" % i
        sp.texture = post_tex
        sp.position = top_pos + Vector2(0, float(i) * 52.0)
        sp.scale = Vector2.ONE * 0.42
        own(sp, scenery)

func _ground_shadow(point: Vector2, sz: Vector2) -> void:
    var sh: Sprite2D = Sprite2D.new()
    sh.name = "GroundShadow_%d" % serial
    serial += 1
    sh.texture = load("res://assets/world/shadows/Shadow.png")
    sh.position = point
    sh.modulate = Color(1, 1, 1, 0.28)
    sh.scale = sz / sh.texture.get_size()
    sh.z_index = -95
    own(sh, map_root)
