extends "res://tools/build_battlefield.gd"
## 独立城防演示：原子瓦片作者入口，不接正式会战规则。
const STREET = preload("res://tools/creek_street_tiles.gd")
const WALLS: TileSet = preload("res://assets/tilesets/lb_castle_walls_tileset.tres")
const ELEVATION: TileSet = preload("res://assets/tilesets/lb_castle_elevation_tileset.tres")
const CELL: int = 64
const WALL_X: int = -9
const GATE_Y: int = 5
const RAMP := Vector2i(5,-5)
const GRASS_SHADE := Color(0.84,0.87,0.91)
const FOOT_ROW := 3*16 # 从第 4 行崖肩到第 7 行草脚。
const WEST_END := 1
const EAST_END := 2
enum Source { FIELD, HILL, WALL, TRIM, TURF, END }
var _tiles := TileSet.new()
var _grid := Node2D.new()
var _shadows: Node2D

func _world(x: float, y: float) -> Vector2:
    return Vector2(x,y)*CELL

func build() -> void:
    var demo: Node2D = Node2D.new()
    demo.name = "FortressTerrainDemo"
    demo.set_script(load("res://tools/fortress_terrain_demo_runtime.gd"))
    map_root = demo
    var camera: Camera2D = Camera2D.new()
    camera.name = "Camera2D"
    camera.position = Vector2(0,16)
    camera.zoom = Vector2(0.65,0.65)
    own(camera,demo)
    _prepare_grid()
    _meadow()
    _road()
    _plateau()
    _shadows = Node2D.new()
    _shadows.name = "GroundShadows"
    _shadows.z_index = 4
    own(_shadows,demo)
    _walls()
    scenery = Node2D.new()
    scenery.name = "Scenery"
    scenery.y_sort_enabled = true
    scenery.z_index = 10
    own(scenery,demo)
    _side_gate()
    _tower(Vector2(-742,-40),"NorthArrowTower")
    _tower(Vector2(-742,620-CELL/2),"SouthArrowTower")
    var guards: TroopStats = load("res://data/shield_guard.tres")
    var archers: TroopStats = load("res://data/archers.tres")
    for column: int in 2:
        for y: float in [-565.0,-470.0,-375.0,-280.0,-185.0,-90.0,375.0,440.0,500.0]:
            _soldier(archers if column == 1 else guards,Vector2(-476+column*112,y),"WallGuard",true)
    for row: int in 2:
        for column: int in 4:
            _soldier(guards if row == 1 else archers,Vector2(550+column*88,-520+row*74),"PlateauSquad",false)
    var ramp_origin: Vector2 = Vector2(RAMP)*CELL
    for column: int in 3:
        var phase: float = 0.14+column*0.25
        _walker(guards,ramp_origin+_world(-1,1.7),ramp_origin+_world(4,0.6),phase,"WestRampWalk")
        _walker(guards,ramp_origin+_world(4,0.6),ramp_origin+_world(9,1.7),phase,"EastRampWalk")
    _flag(Vector2(960,-490))
    _forest_border()
    var packed: PackedScene = PackedScene.new()
    var error: Error = packed.pack(demo)
    if error == OK:
        error = ResourceSaver.save(packed,"res://scenes/fortress_terrain_demo.tscn")
    print("FORTRESS_BUILD=",error,"; world_step=",CELL)
    demo.free()
    quit(error)

func _prepare_grid() -> void:
    _grid.name = "TerrainGrid"
    _tiles.resource_name = "FortressTerrain"
    _tiles.tile_size = WALLS.tile_size
    _grid.scale = Vector2.ONE * CELL / _tiles.tile_size.x
    own(_grid,map_root)
    var field := TileSetAtlasSource.new()
    field.resource_name = "原厂草地"
    field.texture = preload("res://assets/world/tiles/Forest_Field.png")
    field.texture_region_size = _tiles.tile_size
    _tiles.add_source(field,Source.FIELD)
    for x: int in 16:
        for y: int in 16:
            field.create_tile(Vector2i(x,y))
    _tiles.add_source(ELEVATION.get_source(0).duplicate(),Source.HILL)
    _prepare_hill_edges()
    var wall: TileSetAtlasSource = WALLS.get_source(0).duplicate() as TileSetAtlasSource
    wall.resource_name = "城墙与步道"
    _tiles.add_source(wall,Source.WALL)
    # 石垛在格中心，木板从垛中心起铺；南端墙帽压住末排半格。
    var half: int = _tiles.tile_size.x/2
    for x: int in 4:
        wall.get_tile_data(Vector2i(4+x,8),0).texture_origin = Vector2i(-half,0)
        for row: int in [0,1,4]:
            wall.get_tile_data(Vector2i(x,row),0).texture_origin = Vector2i(-half,half)

func _prepare_hill_edges() -> void:
    var size := _tiles.tile_size
    var hill := _tiles.get_source(Source.HILL) as TileSetAtlasSource
    hill.resource_name = "高地与坡面"
    # 用同一原图的 1/16 格细分识别跨格描边，地图仍以完整格为单位。
    var trim := TileSetAtlasSource.new()
    trim.resource_name = "崖肩与石坡下缘"
    trim.texture = hill.texture
    trim.texture_region_size = Vector2i(size.x,size.y/16)
    trim.margins = Vector2i(0,3*size.y)
    _tiles.add_source(trim,Source.TRIM)
    # 25–28 的最下方已进入下一排坡顶，崖肩只取本排。
    for x: int in 4:
        var cell := Vector2i(x,0)
        trim.create_tile(cell,Vector2i(1,15))
        trim.get_tile_data(cell,0).texture_origin.y = trim.texture_region_size.y/2
    # 49–51 和 54–56 只接石边；52、53 是下层竖边，中央两格已经闭合。
    for x: int in [0,1,2,5,6,7]:
        var cell := Vector2i(x,FOOT_ROW)
        var strips := 1 if x==0 or x==7 else 2
        trim.create_tile(cell,Vector2i(1,strips))
        var data := trim.get_tile_data(cell,0)
        data.texture_origin.y = (size.y-trim.texture_region_size.y*strips)/2
        # 草脚沿用平地草色和台面草色的亮度比。
        data.modulate = GRASS_SHADE
    # 43/51 的双弧卵石外沿横转作两端，按交界线居中取样。
    var end := TileSetAtlasSource.new()
    end.resource_name = "石坡端头"
    end.texture = hill.texture
    end.texture_region_size = Vector2i(size.x,3*size.y/16)
    end.margins = Vector2i(2*size.x,6*size.y-end.texture_region_size.y/2)
    _tiles.add_source(end,Source.END)
    var inset: int = (size.y-end.texture_region_size.y)/2
    end.create_tile(Vector2i.ZERO)
    for side: int in [WEST_END,EAST_END]:
        end.create_alternative_tile(Vector2i.ZERO,side)
        var data := end.get_tile_data(Vector2i.ZERO,side)
        data.modulate = GRASS_SHADE
        data.transpose = true
        data.flip_h = side==WEST_END
        data.texture_origin.x = -inset if side==WEST_END else inset
    # 第 9/10、17/18 格之间的净草与完整叶簇。
    var turf := TileSetAtlasSource.new()
    turf.resource_name = "高地草坪"
    turf.texture = hill.texture
    turf.texture_region_size = size
    turf.margins = Vector2i(size.x/2,size.y)
    _tiles.add_source(turf,Source.TURF)
    turf.create_tile(Vector2i.ZERO)
    turf.create_tile(Vector2i.DOWN)

func _layer(label: String, depth: int) -> TileMapLayer:
    var layer := TileMapLayer.new()
    layer.name = label
    layer.tile_set = _tiles
    layer.z_index = depth
    own(layer,_grid)
    return layer

func _road() -> void:
    var road := STREET.new(9.0)
    var y: float = GATE_Y-1.5
    road.lane(PackedVector2Array([
        _world(-23,y),_world(-15,y),_world(WALL_X+2.5,y),_world(-1.5,3.75),
        _world(3,5.125),_world(8,5.5),_world(14,4.75),_world(23,4.25)
    ]),150.0)
    own(road.layer(load("res://assets/world/tiles/Forest_Road.png"),false,"SingleEastWestRoad",-101),map_root)
    var apron := STREET.new(9.0)
    apron.lane(PackedVector2Array([_world(WALL_X-1.75,y),_world(WALL_X+6.25,y)]),156.0)
    own(apron.layer(load("res://assets/world/tiles/Cobblestone.png"),true,"GateCobblestone",-100),map_root)

func _meadow() -> void:
    var ground := _layer("MeadowTiles",-105)
    var rng := RandomNumberGenerator.new()
    rng.seed = 4623
    var grasses: Array[Vector2i] = [Vector2i(9,7),Vector2i(14,10),Vector2i(15,10)]
    for x: int in range(-24,25):
        for y: int in range(-15,16):
            var tile: Vector2i = grasses[rng.randi_range(0,2)] if rng.randf()<0.32 else Vector2i(8,6)
            ground.set_cell(Vector2i(x,y),Source.FIELD,tile)
    # 共享 shader 无参数，仅演示派生可调版本，原文件不变。
    var source: Shader = load("res://assets/village/creek_meadow.gdshader")
    var local_shader: Shader = Shader.new()
    local_shader.code = source.code.replace("varying vec2 world;","uniform float bank_strength = 0.12;\nuniform float tree_strength = 0.08;\nvarying vec2 world;").replace("0.66*bank_grass + 0.32*tree_line","bank_strength*bank_grass + tree_strength*tree_line")
    var meadow: ShaderMaterial = ShaderMaterial.new()
    meadow.shader = local_shader
    meadow.set_shader_parameter("bank_strength",0.12)
    meadow.set_shader_parameter("tree_strength",0.08)
    ground.material = meadow

func _walls() -> void:
    var deck := _layer("WoodDeck",5)
    var face := _layer("EndMasonry",8)
    var rails := _layer("StoneEdges",12)
    for run: Vector2i in [Vector2i(-10,9),Vector2i(GATE_Y,3)]:
        var top := Vector2i(WALL_X,run.x)
        var rows := run.y
        for y: int in rows:
            for x: int in 4:
                deck.set_cell(top+Vector2i(x,y),Source.WALL,Vector2i(4+posmod(x+y,4),8))
            var edge := Vector2i(2,5 if y==0 else (7 if y==rows-1 else 6))
            for x: int in [0,4]:
                rails.set_cell(top+Vector2i(x,y),Source.WALL,edge)
        for x: int in 4:
            for y: int in 3:
                face.set_cell(top+Vector2i(x,rows+y),Source.WALL,Vector2i(x,[0,1,4][y]))

func _plateau() -> void:
    var plateau := _layer("PlateauGrassAndCliff",1)
    var top := RAMP-Vector2i(4,5)
    var rng := RandomNumberGenerator.new()
    rng.seed = 68741
    for x: int in 16:
        var side := 0 if x==0 else (3 if x==15 else 1+x%2)
        plateau.set_cell(top+Vector2i(x,0),Source.HILL,Vector2i(side,0))
        for y: int in range(1,5):
            var cell := top+Vector2i(x,y)
            if x==0 or x==15:
                plateau.set_cell(cell,Source.HILL,Vector2i(side,1))
            else:
                var leaf := Vector2i.DOWN if rng.randf()<0.28 else Vector2i.ZERO
                plateau.set_cell(cell,Source.TURF,leaf)
        if x<4 or x>=12:
            plateau.set_cell(top+Vector2i(x,5),Source.TRIM,Vector2i(x%4,0))
    var slopes := _layer("PlateauWestAndEastRamps",2)
    for x: int in 8:
        for y: int in 2:
            slopes.set_cell(RAMP+Vector2i(x,y),Source.HILL,Vector2i(x,4+y))
        if x<3 or x>4:
            slopes.set_cell(RAMP+Vector2i(x,2),Source.TRIM,Vector2i(x,FOOT_ROW))
    slopes.set_cell(RAMP+Vector2i(-1,1),Source.END,Vector2i.ZERO,WEST_END)
    slopes.set_cell(RAMP+Vector2i(8,1),Source.END,Vector2i.ZERO,EAST_END)

func _side_gate() -> void:
    var gate: Sprite2D = Sprite2D.new()
    gate.name = "EastWestSideDrawbridge"
    gate.texture = load("res://assets/tilesets/lb_side_castle_gate.png")
    gate.hframes = 6
    gate.frame = 2
    # 本帧 alpha y=4..648；锚点接端面实像素 y≈87，门底保持 y≈320。
    gate.scale = Vector2(0.36,0.362)
    var base: float = 648.0-gate.texture.get_height()*0.5
    gate.position = _world(WALL_X+4,GATE_Y)-Vector2(0,base*gate.scale.y)
    gate.z_index = 13
    own(gate,map_root)

func _tower(point: Vector2, label: String) -> void:
    var tower: Node2D = Node2D.new()
    tower.name = label
    tower.position = point
    own(tower,scenery)
    var art: Sprite2D = Sprite2D.new()
    art.name = "OriginalTowerArt"
    art.texture = load("res://assets/world/props/Tower_01.png")
    art.position = Vector2(0,-float(art.texture.get_height())*0.5)
    own(art,tower)

func _soldier(stats: TroopStats, point: Vector2, label: String, face_right: bool) -> Node2D:
    var soldier: Node2D = stats.visual_scene.instantiate() as Node2D
    soldier.name = label+"_%d" % serial
    serial += 1
    soldier.position = point
    soldier.z_index = 0
    soldier.set_meta(&"demo_animation",&"Idle")
    var visual: Node2D = soldier.get_node("Visual")
    visual.scale.x = 0.6 if face_right else -0.6
    own(soldier,scenery)
    return soldier

func _walker(stats: TroopStats, start: Vector2, finish: Vector2, phase: float, label: String) -> void:
    var soldier: Node2D = _soldier(stats,start.lerp(finish,phase),label,true)
    soldier.set_meta(&"demo_animation",&"Walk")
    soldier.set_meta(&"demo_walk_from",start)
    soldier.set_meta(&"demo_walk_to",finish)
    soldier.set_meta(&"demo_phase",phase)

func _flag(point: Vector2) -> void:
    var texture: AtlasTexture = AtlasTexture.new()
    texture.atlas = load("res://assets/fortifications/siege_banner_plaza.png")
    texture.region = Rect2(590,0,600,560)
    var flag: Sprite2D = Sprite2D.new()
    flag.name = "PlateauFlag"
    flag.texture = texture
    flag.position = point-Vector2(-20,50)
    flag.scale = Vector2(0.18,0.18)
    flag.z_index = 11
    own(flag,map_root)

func _forest_border() -> void:
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 981237
    var trees: Array[String] = ["Tree_03_Green","Tree_04_Green","Tree_08_Green","Small_Tree_01_Green"]
    for i: int in 86:
        var point: Vector2
        if i < 26:
            point = Vector2(-1300+i*104+rng.randf_range(-25,25),-660+rng.randf_range(-25,25))
        elif i < 52:
            point = Vector2(-1300+(i-26)*104+rng.randf_range(-25,25),685+rng.randf_range(-25,25))
        else:
            point = Vector2(-1190 if i<69 else 1230,-530+posmod(i-52,17)*71)
            if absf(point.y-250)<145:
                continue
        if absf(point.x+420)<220:
            continue
        # 南塔下方的两棵树连同投影一同向林缘退让。
        if i in [31,32]:
            point.y += CELL*1.25
        var shadow: Sprite2D = Sprite2D.new()
        shadow.name = "TreeShadow_%d" % i
        shadow.texture = load("res://assets/world/shadows/Shadow.png")
        shadow.position = point
        shadow.scale = Vector2(110,40)/shadow.texture.get_size()
        shadow.modulate.a = 0.23
        own(shadow,_shadows)
        var tree: Sprite2D = prop(trees[i%trees.size()],point,rng.randf_range(155,205))
        tree.offset.y = -float(tree.texture.get_height())*0.5
        tree.z_index = 0
    for i: int in 65:
        var point: Vector2 = Vector2(rng.randf_range(-1100,1150),rng.randf_range(-570,570))
        if absf(point.x+420)<370 or absf(point.y-290)<170 or (point.x>20 and point.y<0):
            continue
        var item: Sprite2D = prop(["Bush_01_Green","Bush_02_Green","Stone_01_Gray","Grass_04_Green"][i%4],point,rng.randf_range(28,55))
        item.offset.y = -float(item.texture.get_height())*0.5
        item.z_index = 0
