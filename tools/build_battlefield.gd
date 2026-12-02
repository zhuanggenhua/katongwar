extends SceneTree
## Rebuild editor-inspectable map from original atlases. Run with --headless --script.
var map_root: Node2D
var scenery: Node2D
var serial: int = 0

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

func prop(name: String, point: Vector2, size: float, obstacle: Vector2 = Vector2.ZERO, parent: Node = null) -> Sprite2D:
    var sprite: Sprite2D = Sprite2D.new()
    sprite.name = name + "_%d" % serial
    serial += 1
    sprite.texture = load("res://assets/world/"+name+".png")
    sprite.position = point
    sprite.offset.y = -float(sprite.texture.get_height()) * 0.42
    sprite.scale = Vector2.ONE * size / float(sprite.texture.get_height())
    own(sprite, scenery if parent == null else parent)
    if obstacle != Vector2.ZERO:
        sprite.add_to_group(&"map_obstacle",true)
        sprite.set_meta(&"footprint",obstacle)
    return sprite

func house(point: Vector2) -> void:
    var building: Node2D = Node2D.new()
    building.name = "VillageHouse%d" % serial
    building.position = point
    own(building,scenery)
    prop("Down_01_Brown",Vector2.ZERO,156,Vector2.ZERO,building)
    prop("Roof_01_Blue",Vector2(0,-82),154,Vector2.ZERO,building)
    prop("Door_01",Vector2(0,4),53,Vector2.ZERO,building)
    prop("Window_03_Ivory",Vector2(-47,-12),32,Vector2.ZERO,building)
    prop("Chimney_02",Vector2(48,-137),42,Vector2.ZERO,building)
    # Ground footprint is separate from the building's tall artwork.
    var marker: Sprite2D = Sprite2D.new()
    marker.name = "HouseFootprint"
    marker.position = point
    marker.visible = false
    marker.set_meta(&"footprint",Vector2(145,85))
    marker.add_to_group(&"map_obstacle",true)
    own(marker,scenery)

func arrow_tower() -> void:
    var tower: Sprite2D = prop("Tower_01",Vector2(475,-116),192,Vector2(82,52))
    tower.name = "EastGateArrowTower"
    tower.set_script(load("res://scripts/arrow_tower.gd"))
    tower.add_to_group(&"arrow_tower",true)
    var outline: Polygon2D = Polygon2D.new()
    outline.name = "PennantOutline"
    outline.polygon = PackedVector2Array([Vector2(42,-179),Vector2(76,-179),Vector2(76,-118),Vector2(59,-127),Vector2(42,-118)])
    outline.color = Color("3b2421")
    own(outline,tower)
    var cloth: Polygon2D = Polygon2D.new()
    cloth.name = "RedGarrisonPennant"
    cloth.polygon = PackedVector2Array([Vector2(46,-175),Vector2(72,-175),Vector2(72,-125),Vector2(59,-132),Vector2(46,-125)])
    cloth.color = Color("766651")
    own(cloth,tower)
    var trim: Polygon2D = Polygon2D.new()
    trim.name = "PennantChevron"
    trim.polygon = PackedVector2Array([Vector2(49,-163),Vector2(59,-153),Vector2(69,-163),Vector2(69,-157),Vector2(59,-147),Vector2(49,-157)])
    trim.color = Color("f6c47f")
    own(trim,tower)
    var ladder: Node2D = Node2D.new()
    ladder.name = "FrontLadder"
    own(ladder,tower)
    ladder_rail(ladder,"LeftRail",Rect2(-25,-145,10,192))
    ladder_rail(ladder,"RightRail",Rect2(16,-145,10,192))
    for step: int in 8:
        ladder_rail(ladder,"Rung%d" % step,Rect2(-18,-126+float(step)*22.0,37,8))

func ladder_rail(parent: Node2D,node_name: String,rect: Rect2) -> void:
    var edge: Polygon2D = Polygon2D.new()
    edge.name = node_name
    edge.polygon = PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])
    edge.color = Color("473023")
    own(edge,parent)
    var board: Rect2 = rect.grow(-2.0)
    var wood: Polygon2D = Polygon2D.new()
    wood.name = "Wood"
    wood.polygon = PackedVector2Array([board.position,Vector2(board.end.x,board.position.y),board.end,Vector2(board.position.x,board.end.y)])
    wood.color = Color("c49151")
    own(wood,edge)

func build() -> void:
    map_root = Node2D.new()
    map_root.name = "Battlefield"
    map_root.y_sort_enabled = true
    map_root.set_script(load("res://scripts/battlefield.gd"))
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256,256)
    tiles.add_source(atlas("res://assets/world/Forest_Field.png"),0)
    tiles.add_source(atlas("res://assets/world/Forest_Road.png"),1)
    tiles.add_source(atlas("res://assets/world/Woodfence.png"),2)
    var ground: TileMapLayer = TileMapLayer.new()
    ground.name = "GrassAndRiver"
    ground.tile_set = tiles
    ground.scale = Vector2(0.25,0.25)
    ground.z_index = -100
    own(ground,map_root)
    # The imported water tiles have transparent edges; supply the water color beneath them.
    var river: Polygon2D = Polygon2D.new()
    river.name = "RiverBase"
    river.polygon = PackedVector2Array([Vector2(-128,-704),Vector2(128,-704),Vector2(128,704),Vector2(-128,704)])
    river.color = Color("409db5")
    river.z_index = -101
    own(river,map_root)
    var crossing: TileMapLayer = TileMapLayer.new()
    crossing.name = "RoadAndCrossings"
    crossing.tile_set = tiles
    crossing.scale = Vector2(0.25,0.25)
    crossing.z_index = -99
    own(crossing,map_root)
    for x: int in range(-18,18):
        for y: int in range(-11,11):
            ground.set_cell(Vector2i(x,y),0,Vector2i(4,3))
            if x >= -2 and x <= 1:
                ground.set_cell(Vector2i(x,y),0,Vector2i(7,7))
            if y >= 0 and y <= 2:
                if x >= -2 and x <= 1:
                    pass # The single wide bridge is a separate atlas sprite below.
                else:
                    crossing.set_cell(Vector2i(x,y),1,Vector2i(1,1))
            if y == -6 or y == -5:
                if x >= -2 and x <= 1:
                    crossing.set_cell(Vector2i(x,y),1,Vector2i(2+(x+2)%4,7))
                elif x > -11 and x < 11:
                    crossing.set_cell(Vector2i(x,y),1,Vector2i(1,1))
    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    own(scenery,map_root)
    var bridge: Sprite2D = Sprite2D.new()
    bridge.name = "StoneBridge"
    var bridge_texture: AtlasTexture = AtlasTexture.new()
    bridge_texture.atlas = load("res://assets/world/Forest_Road.png")
    bridge_texture.region = Rect2(512,1536,768,256)
    bridge.texture = bridge_texture
    bridge.scale = Vector2(0.5,0.7)
    bridge.position = Vector2(0,96)
    bridge.z_index = -98
    own(bridge,map_root)
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 2301
    for side: int in [-1,1]:
        for i: int in range(16):
            var point: Vector2 = Vector2(float(side)*rng.randf_range(730,1020),rng.randf_range(-510,530))
            prop("Tree_07_YellowGreen" if i%3 == 0 else ("Tree_10_Green" if i%3 == 1 else "Tree_17_Green"),point,rng.randf_range(130,210),Vector2(40,32))
        for i: int in range(22):
            var point: Vector2 = Vector2(float(side)*rng.randf_range(180,850),rng.randf_range(-520,520))
            if (point.y > -90 and point.y < 300) or (point.y > -380 and point.y < -245):continue
            prop("Grass_04_YellowGreen" if i%3 else "Plant_Flower_02_Yellow",point,rng.randf_range(15,26))
        prop("Stone_01_Gray",Vector2(side*265,-125),63,Vector2(58,34))
        prop("Stone_05_Gray",Vector2(side*190,350),36,Vector2(37,21))
        prop("Plant_Aquatic_Reed_03",Vector2(side*148,-205),52)
        prop("Plant_Aquatic_Reed_03",Vector2(side*145,338),48)
    # Interior woods provide cover; trunks and buildings remain physical obstacles.
    for side: int in [-1,1]:
        var center: Vector2 = Vector2(-510,-172) if side<0 else Vector2(620,295)
        var zone: Node2D = Node2D.new()
        zone.name = "WoodlandWest" if side<0 else "WoodlandEast"
        zone.position = center
        zone.add_to_group(&"forest_zone",true)
        zone.set_meta(&"size",Vector2(280,165))
        own(zone,map_root)
        var floor_patch: Polygon2D = Polygon2D.new()
        floor_patch.polygon = PackedVector2Array([Vector2(-150,-55),Vector2(-95,-90),Vector2(95,-80),Vector2(155,-25),Vector2(120,75),Vector2(-90,90),Vector2(-155,30)])
        floor_patch.color = Color(0.15,0.27,0.12,0.22)
        floor_patch.z_index = -97
        own(floor_patch,zone)
        for i: int in range(5):
            var tree_point: Vector2 = center+Vector2(-115+float(i)*57,-35 if i%2==0 else 56)
            # Keep a corridor through the forest instead of filling it with tree collision.
            prop("Tree_10_Green" if i%2 else "Tree_07_YellowGreen",tree_point,118+float(i%3)*12,Vector2(25,21))
            prop("Bush_03_YellowGreen",tree_point+Vector2(25,13),33)
    house(Vector2(-765,-420))
    prop("Box_03",Vector2(-649,-416),38,Vector2(30,23))
    prop("WeaponRack_01",Vector2(-720,-310),62,Vector2(54,23))
    house(Vector2(790,-215))
    prop("Stone_05_Gray",Vector2(703,-151),42,Vector2(42,25))
    prop("Grass_04_YellowGreen",Vector2(-225,-255),22)
    house(Vector2(665,-405))
    prop("Furnace_01",Vector2(511,-410),85,Vector2(55,35))
    prop("Anvil_01",Vector2(606,-223),36,Vector2(34,24))
    prop("Ork_01",Vector2(755,-365),44,Vector2(35,28))
    prop("WeaponRack_01",Vector2(662,-232),65,Vector2(60,25))
    arrow_tower()
    prop("PopUpTent_02",Vector2(-700,350),120,Vector2(108,70))
    prop("Box_03",Vector2(-592,369),41,Vector2(31,24))
    prop("Campfire_01",Vector2(-540,352),48)
    prop("Sign_04",Vector2(-190,-420),52)
    var fences: TileMapLayer = TileMapLayer.new()
    fences.name = "VillageFence"
    fences.tile_set = tiles
    fences.scale = Vector2(0.25,0.25)
    fences.z_index = 10
    own(fences,map_root)
    for x: int in range(6,11):
        fences.set_cell(Vector2i(x,-8),2,Vector2i(4,0))
    for side: int in [-1,1]:
        for y: int in range(-7,0):
            crossing.set_cell(Vector2i(side*11,y),1,Vector2i(1,1))
    # The watchpost sits beside a continuous lane between both crossings.
    for y: int in range(-4,0):
        crossing.set_cell(Vector2i(8,y),1,Vector2i(2,4))
    crossing.set_cell(Vector2i(9,-4),1,Vector2i(6,5))
    crossing.set_cell(Vector2i(10,-4),1,Vector2i(3,5))
    # Underlay joins the transparent edges of the imported narrow road atlas.
    var lane_bed: Polygon2D = Polygon2D.new()
    lane_bed.name = "WatchpostLaneBed"
    lane_bed.polygon = PackedVector2Array([Vector2(523,-258),Vector2(565,-258),Vector2(565,-245),Vector2(651,-245),Vector2(651,-202),Vector2(565,-202),Vector2(565,2),Vector2(523,2)])
    lane_bed.color = Color8(184,148,117)
    lane_bed.z_index = -100
    own(lane_bed,map_root)
    for x: int in range(9,11):
        fences.set_cell(Vector2i(x,-2),2,Vector2i(4,0))
    var yard_rail: Sprite2D = Sprite2D.new()
    yard_rail.name = "WatchpostYardRailFootprint"
    yard_rail.position = Vector2(640,-96)
    yard_rail.visible = false
    yard_rail.set_meta(&"footprint",Vector2(126,18))
    yard_rail.add_to_group(&"map_obstacle",true)
    own(yard_rail,scenery)
    # Fence footprint matches the visible northern palisade (not a decorative pass-through).
    var fence_marker: Sprite2D = Sprite2D.new()
    fence_marker.name = "PalisadeFootprint"
    fence_marker.position = Vector2(544,-480)
    fence_marker.visible = false
    fence_marker.set_meta(&"footprint",Vector2(310,18))
    fence_marker.add_to_group(&"map_obstacle",true)
    own(fence_marker,scenery)
    var packed: PackedScene = PackedScene.new()
    packed.pack(map_root)
    var error: Error = ResourceSaver.save(packed,"res://scenes/battlefield.tscn")
    print("Battlefield saved: ",error)
    map_root.free()
    quit(error)
