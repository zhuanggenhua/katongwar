extends "res://tools/build_battlefield.gd"
## 独立城防演示：原子瓦片作者入口，不接正式会战规则。
const WALLS: TileSet = preload("res://assets/tilesets/lb_castle_walls_tileset.tres")
const ELEVATION: TileSet = preload("res://assets/tilesets/lb_castle_elevation_tileset.tres")
const CELL: int = 64
const WALL_X: int = -9
const GATE_Y: int = 5
const RAMP := Vector2i(5,-5)
enum Source { FIELD, HILL, WALL, ROAD, PAVING, FOOT, STAIR, TURF }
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
    var setup_error := _prepare_grid()
    if setup_error!=OK:
        push_error("地表图集生成失败："+error_string(setup_error))
        demo.free()
        quit(setup_error)
        return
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
    var guards: TroopStats = load("res://data/shield_guard.tres")
    var archers: TroopStats = load("res://data/archers.tres")
    _tower(Vector2(-742,-40),"NorthArrowTower",archers)
    _tower(Vector2(-742,588),"SouthArrowTower",archers)
    for column: int in 2:
        for y: float in [-565.0,-470.0,-375.0,-280.0,-185.0,380.0,475.0,570.0,665.0]:
            _soldier(archers if column == 1 else guards,Vector2(-485+column*76,y),"WallGuard",true)
    for row: int in 2:
        for column: int in 4:
            _soldier(guards if row == 1 else archers,Vector2(486+column*92,-490+row*82),"PlateauSquad",false)
    var ramp_origin: Vector2 = Vector2(RAMP)*CELL
    for column: int in 2:
        var phase: float = 0.25+column*0.41
        _walker(guards,ramp_origin+_world(-1,1.7),ramp_origin+_world(4,0.6),phase,"WestRampWalk")
        _walker(guards,ramp_origin+_world(4,0.6),ramp_origin+_world(9,1.7),phase,"EastRampWalk")
    _flag(Vector2(866,-443))
    _forest_border()
    var packed: PackedScene = PackedScene.new()
    var error: Error = packed.pack(demo)
    if error == OK:
        error = ResourceSaver.save(packed,"res://scenes/fortress_terrain_demo.tscn")
    print("FORTRESS_BUILD=",error,"; world_step=",CELL)
    demo.free()
    quit(error)

func _prepare_grid() -> Error:
    _grid.name = "TerrainGrid"
    _tiles.resource_name = "FortressTerrain"
    _tiles.tile_size = WALLS.tile_size
    _grid.scale = Vector2.ONE * CELL / _tiles.tile_size.x
    own(_grid,map_root)
    var hill := ELEVATION.get_source(0).duplicate() as TileSetAtlasSource
    _tiles.add_source(hill,Source.HILL)
    # 第 30 格内石阶描边范围 x=20..107，y=18..121，排除旁边的竖崖。
    var stair := TileSetAtlasSource.new()
    stair.texture = hill.texture
    stair.resource_name = "石阶踏面"
    stair.texture_region_size = Vector2i(88,104)
    stair.margins = Vector2i(5,3)*_tiles.tile_size+Vector2i(20,18)
    _tiles.add_source(stair,Source.STAIR)
    stair.create_tile(Vector2i.ZERO)
    for side: int in [1,2]:
        stair.create_alternative_tile(Vector2i.ZERO,side)
        var data := stair.get_tile_data(Vector2i.ZERO,side)
        data.transpose = true
        data.flip_h = side==2
        var inset := (_tiles.tile_size.x-stair.texture_region_size.y)/2
        data.texture_origin.x = -inset if side==1 else inset
    # 9/10 中间的净草格，与 18 的叶簇交替使用。
    var turf := TileSetAtlasSource.new()
    turf.texture = hill.texture
    turf.resource_name = "高地净草"
    turf.texture_region_size = _tiles.tile_size
    turf.margins = Vector2i(_tiles.tile_size.x/2,_tiles.tile_size.y)
    _tiles.add_source(turf,Source.TURF)
    turf.create_tile(Vector2i.ZERO)
    # 第三行兼有下一层草台，沿原图细分格只保留与坡脚相连的石沿。
    var foot := TileSetAtlasSource.new()
    foot.texture = hill.texture
    foot.resource_name = "坡脚接地"
    var size := _tiles.tile_size
    foot.texture_region_size = Vector2i(size.x,size.y/16)
    foot.margins = Vector2i(0,size.y*6)
    _tiles.add_source(foot,Source.FOOT)
    for x: int in [0,1,2,5,6,7]:
        var height := 1 if x==0 or x==7 else 2
        var cell := Vector2i(x,0)
        foot.create_tile(cell,Vector2i(1,height))
        foot.get_tile_data(cell,0).texture_origin.y = (size.y-height*foot.texture_region_size.y)/2
    var wall := WALLS.get_source(0).duplicate() as TileSetAtlasSource
    _tiles.add_source(wall,Source.WALL)
    # 走道起止于两道侧栏的中心线。只给横板增加锚点变体，原格保持默认。
    for x: int in range(4,8):
        var cell := Vector2i(x,8)
        wall.create_alternative_tile(cell,1)
        wall.get_tile_data(cell,1).texture_origin.x = -_tiles.tile_size.x/2
    var textures := {
        Source.FIELD: preload("res://assets/world/tiles/Forest_Field.png"),
        Source.ROAD: preload("res://assets/world/tiles/Forest_Road.png"),
        Source.PAVING: preload("res://assets/world/tiles/Cobblestone.png"),
    }
    for id: int in textures:
        var error := _layerlab_atlas(id,textures[id])
        if error!=OK:
            return error
    _road_terrain()
    return OK

# LayerLab 原图为 8×8 个 256 像素格。构建时整格缩采样，格号不变。
func _layerlab_atlas(id: int, texture: Texture2D) -> Error:
    var pixels := texture.get_image()
    if pixels.get_size()!=Vector2i(2048,2048):
        return ERR_INVALID_DATA
    if pixels.is_compressed() and pixels.decompress()!=OK:
        return ERR_FILE_CORRUPT
    pixels.clear_mipmaps()
    pixels.resize(_tiles.tile_size.x*8,_tiles.tile_size.y*8,Image.INTERPOLATE_NEAREST)
    # 单独保存归一化图集，场景反复编辑保存时只引用外部资源。
    var label := texture.resource_path.get_file().get_basename()
    var path := "res://assets/tilesets/fortress_"+label.to_snake_case()+".res"
    var normalized := ImageTexture.create_from_image(pixels)
    var error := ResourceSaver.save(normalized,path,ResourceSaver.FLAG_COMPRESS)
    if error!=OK:
        return error
    var source := TileSetAtlasSource.new()
    source.resource_name = label
    source.texture = load(path)
    source.texture_region_size = _tiles.tile_size
    _tiles.add_source(source,id)
    for y: int in 8:
        for x: int in 8:
            var cell := Vector2i(x,y)
            if not pixels.get_region(Rect2i(cell*_tiles.tile_size,_tiles.tile_size)).is_invisible():
                source.create_tile(cell)
    return OK

func _layer(label: String, depth: int) -> TileMapLayer:
    var layer := TileMapLayer.new()
    layer.name = label
    layer.tile_set = _tiles
    layer.z_index = depth
    own(layer,_grid)
    return layer

# 由同一邻域选择器生成地形笔刷。九宫格和四个内角共享整格坐标。
func _road_terrain() -> void:
    _tiles.add_terrain_set()
    _tiles.set_terrain_set_mode(0,TileSet.TERRAIN_MODE_MATCH_CORNERS_AND_SIDES)
    _tiles.add_terrain(0)
    _tiles.set_terrain_name(0,0,"土路")
    var atlas_source := _tiles.get_source(Source.ROAD) as TileSetAtlasSource
    var offsets: Array[Vector2i] = [
        Vector2i.RIGHT,Vector2i(1,1),Vector2i.DOWN,Vector2i(-1,1),
        Vector2i.LEFT,Vector2i(-1,-1),Vector2i.UP,Vector2i(1,-1)]
    for x: int in range(-1,2):
        for y: int in range(-1,2):
            _road_pattern(atlas_source,offsets,Vector2i(x,y),false)
            if x*y!=0:
                _road_pattern(atlas_source,offsets,Vector2i(x,y),true)

func _road_pattern(source: TileSetAtlasSource, offsets: Array[Vector2i], missing: Vector2i, corner: bool) -> void:
    var present: Dictionary[Vector2i,bool] = {}
    for offset: Vector2i in offsets:
        var outside := (missing.x!=0 and offset.x==missing.x) or (missing.y!=0 and offset.y==missing.y)
        if not (offset==missing if corner else outside):
            present[offset] = true
    var data := source.get_tile_data(_road_tile(present,Vector2i.ZERO),0)
    data.terrain_set = 0
    data.terrain = 0
    const BITS = [
        TileSet.CELL_NEIGHBOR_RIGHT_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
        TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
        TileSet.CELL_NEIGHBOR_LEFT_SIDE,TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER,
        TileSet.CELL_NEIGHBOR_TOP_SIDE,TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER]
    for i: int in offsets.size():
        if present.has(offsets[i]):
            data.set_terrain_peering_bit(BITS[i],0)

# 整格占地。九宫格外沿看四邻，内角看缺失的对角邻格。
func _road() -> void:
    var dirt := _layer("SingleEastWestRoad",-101)
    var stone := _layer("GateCobblestone",-100)
    var cells: Array[Vector2i] = []
    for x: int in range(-24,25):
        var center := GATE_Y-2
        if x < -16 or x >= 17:
            center -= 1
        elif x >= 5 and x < 14:
            center += 1

        for y: int in range(center-1,center+2):
            cells.append(Vector2i(x,y))
    dirt.set_cells_terrain_connect(cells,0,0,false)
    for x: int in 6:
        for y: int in 3:
            stone.set_cell(Vector2i(WALL_X+x-1,GATE_Y-3+y),Source.PAVING,Vector2i(0 if x==0 else (2 if x==5 else 1),y))

func _road_tile(cells: Dictionary[Vector2i,bool], cell: Vector2i) -> Vector2i:
    var x := 0 if not cells.has(cell+Vector2i.LEFT) else (2 if not cells.has(cell+Vector2i.RIGHT) else 1)
    var y := 0 if not cells.has(cell+Vector2i.UP) else (2 if not cells.has(cell+Vector2i.DOWN) else 1)
    if x==1 and y==1:
        for dx: int in [-1,1]:
            for dy: int in [-1,1]:
                if not cells.has(cell+Vector2i(dx,dy)):
                    return Vector2i(0 if dx>0 else 1,3 if dy>0 else 4)
    return Vector2i(x,y)

func _meadow() -> void:
    var ground := _layer("MeadowTiles",-105)
    var rng := RandomNumberGenerator.new()
    rng.seed = 4623
    var grasses: Array[Vector2i] = [Vector2i(5,3),Vector2i(4,3),Vector2i(7,5)]
    for x: int in range(-24,25):
        for y: int in range(-15,16):
            var tile: Vector2i = grasses[rng.randi_range(0,2)] if rng.randf()<0.32 else Vector2i(4,3)
            ground.set_cell(Vector2i(x,y),Source.FIELD,tile)
    # 低地林荫与门前日照，均按世界坐标采样。
    var shader := Shader.new()
    shader.code = """
shader_type canvas_item;
varying vec2 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy; }
void fragment() {
    vec2 p = world;
    float light = sin(p.x*.011 + sin(p.y*.018)) + sin(p.y*.015+p.x*.006);
    float edge = smoothstep(690.,1200.,abs(p.x)) + smoothstep(360.,730.,abs(p.y));
    float sun = clamp(.76 + light*.16 - edge*.55,0.,1.);
    COLOR.rgb *= mix(vec3(.75,.89,.89),vec3(1.33,1.24,1.01),sun);
}
"""
    var meadow := ShaderMaterial.new()
    meadow.shader = shader
    ground.material = meadow

func _walls() -> void:
    var deck := _layer("WoodDeck",5)
    var face := _layer("EndMasonry",8)
    var rails := _layer("StoneEdges",7)
    var posts := _layer("MasonryPillars",9)
    # 原包 CastleWalls 2/8：横木板顺序铺设，两侧石栏连续，在门洞上方转入石墙端面。
    for run: Vector2i in [Vector2i(-14,12),Vector2i(GATE_Y,10)]:
        var top := Vector2i(WALL_X,run.x)
        for y: int in range(run.y+1):
            for x: int in 3:
                deck.set_cell(top+Vector2i(x,y),Source.WALL,Vector2i(4+x,8),1)

            var edge := Vector2i(2,5 if y==0 else (7 if y==run.y else 6))
            for x: int in [0,3]:
                rails.set_cell(top+Vector2i(x,y),Source.WALL,edge)
        # 上端帽、砖带、基座、墙脚分别保留，外侧用独立立柱封口。
        for y: int in 4:
            for x: int in 4:
                # 35/36 带孤石与凸脚，本段两侧已有独立立柱，底排只用平直墙脚。
                var column := 1 if y==3 else x
                face.set_cell(top+Vector2i(x,run.y+y),Source.WALL,Vector2i(column,[0,1,3,4][y]))
            for x: int in [0,3]:
                if y>0:
                    posts.set_cell(top+Vector2i(x,run.y+y),Source.WALL,Vector2i(3,4+y))

func _plateau() -> void:
    var plateau := _layer("PlateauGrassAndCliff",1)
    var slopes := _layer("PlateauWestAndEastRamps",2)
    var top := RAMP-Vector2i(4,8)
    var rng := RandomNumberGenerator.new()
    rng.seed = 68741
    for x: int in 16:
        var side := 0 if x==0 else (3 if x==15 else 1+x%2)
        plateau.set_cell(top+Vector2i(x,0),Source.HILL,Vector2i(side,0))
        for y: int in range(1,8):
            var cell := top+Vector2i(x,y)
            if x==0 or x==15:
                plateau.set_cell(cell,Source.HILL,Vector2i(side,1))
            elif rng.randf()<0.22:
                plateau.set_cell(cell,Source.HILL,Vector2i(1,2))
            else:
                plateau.set_cell(cell,Source.TURF,Vector2i.ZERO)
        if x<4 or x>=12:
            plateau.set_cell(top+Vector2i(x,8),Source.HILL,Vector2i(x%4,3))
    for x: int in 8:
        for y: int in 2:
            slopes.set_cell(RAMP+Vector2i(x,y),Source.HILL,Vector2i(x,4+y))
        if x<3 or x>4:
            slopes.set_cell(RAMP+Vector2i(x,2),Source.FOOT,Vector2i(x,0))
    slopes.set_cell(RAMP+Vector2i(-1,1),Source.STAIR,Vector2i.ZERO,1)
    slopes.set_cell(RAMP+Vector2i(8,1),Source.STAIR,Vector2i.ZERO,2)

func _side_gate() -> void:
    var gate: Sprite2D = Sprite2D.new()
    gate.name = "EastWestSideDrawbridge"
    gate.texture = load("res://assets/tilesets/lb_side_castle_gate.png")
    gate.hframes = 6
    gate.frame = 2
    # 第三帧门板有效宽度超过 35 像素的首行 y=93、下沿 y=648；门底对准南墙，门板上沿搭入北墙基座。
    gate.scale = Vector2.ONE*(3.5*CELL/(648.0-93.0))
    var base: float = 648.0-gate.texture.get_height()*0.5
    gate.position = _world(WALL_X+3.5,GATE_Y)-Vector2(0,base*gate.scale.y)
    gate.z_index = 13
    own(gate,map_root)

func _tower(point: Vector2, label: String, archers: TroopStats) -> void:
    var tower: Node2D = Node2D.new()
    tower.name = label
    tower.position = point
    own(tower,scenery)
    var art: Sprite2D = Sprite2D.new()
    art.name = "OriginalTowerArt"
    art.texture = load("res://assets/world/props/Tower_01.png")
    art.position = Vector2(0,-float(art.texture.get_height())*0.5)
    own(art,tower)
    var sentry := _soldier(archers,point+Vector2(0,-177),label+"Guard",true)
    sentry.z_index = 1
    _shade(point+Vector2(8,-20),Vector2(215,68),0.31)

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
    var contact := Sprite2D.new()
    contact.name = "FootShadow"
    contact.texture = preload("res://assets/world/shadows/Shadow.png")
    contact.scale = Vector2(52,17)/contact.texture.get_size()
    contact.modulate.a = 0.26
    contact.show_behind_parent = true
    own(contact,soldier)
    soldier.move_child(contact,0)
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

func _shade(point: Vector2, size: Vector2, opacity: float) -> void:
    var shadow := Sprite2D.new()
    shadow.texture = preload("res://assets/world/shadows/Shadow.png")
    shadow.position = point
    shadow.scale = size / shadow.texture.get_size()
    shadow.modulate.a = opacity
    own(shadow,_shadows)

var _rng := RandomNumberGenerator.new()
var _feet: Dictionary[Texture2D,float] = {}

func _plant(asset: String, base: Vector2, height: float) -> void:
    var sprite := prop(asset,base,height)
    var tex := sprite.texture
    if not _feet.has(tex):
        _feet[tex] = tex.get_height()*0.5-tex.get_image().get_used_rect().end.y
    sprite.offset.y = _feet[tex]
    sprite.flip_h = _rng.randf()<0.5
    sprite.z_index = 0
    var width := tex.get_width()*sprite.scale.x
    if height>32:
        _shade(base,Vector2(width*0.79,width*0.24),0.21)

# 以树根为锚点，林冠错层。道路和箭塔前的空地由林团边界留出。
func _grove(center: Vector2, extent: Vector2, count: int) -> void:
    const TREES = ["Tree_03_Green","Tree_08_Green","Tree_09_Green","Tree_10_Green"]
    for i: int in count:
        var u := (i+_rng.randf_range(0.15,0.85))/count
        var point := center+Vector2((2*u-1)*extent.x,_rng.randf_range(-1,1)*extent.y)
        var height := _rng.randf_range(186,310)
        _plant(TREES[_rng.randi_range(0,TREES.size()-1)],point,height)
        if i%2==0:
            _plant("Bush_02_Green",point+Vector2(50,15),_rng.randf_range(44,84))

func _verge(point: Vector2, radius: float) -> void:
    var rock := _rng.randf()<0.26
    if radius>55:
        _plant("Stone_04_Gray" if rock else "Bush_02_Green",point,radius*0.86)
    for i: int in 8:
        var pos := point+Vector2(_rng.randf_range(-radius,radius),_rng.randf_range(0,0.48)*radius)
        if i<2 and radius>55:
            _plant("Stone_01_Gray" if rock else "Bush_01_Green",pos,radius*0.42)
        elif _rng.randf()<0.24:
            _plant("Flower_01_Yellow",pos,9)
        else:
            _plant("Grass_04_Green",pos,_rng.randf_range(13,25))

func _forest_border() -> void:
    _rng.seed = 981237
    _grove(Vector2(-984,-523),Vector2(315,102),9)
    _grove(Vector2(-1130,-188),Vector2(164,129),6)
    _grove(Vector2(-104,-507),Vector2(128,82),4)
    _grove(Vector2(610,-599),Vector2(510,52),15)
    _grove(Vector2(1228,-332),Vector2(79,230),6)
    _grove(Vector2(-1140,661),Vector2(175,85),7)
    _grove(Vector2(-958,835),Vector2(308,46),7)
    _grove(Vector2(-22,693),Vector2(189,77),6)
    _grove(Vector2(498,830),Vector2(714,62),18)
    _grove(Vector2(1103,630),Vector2(216,82),7)
    for point: Vector2 in [
        Vector2(-966,-352),Vector2(-686,-450),Vector2(-881,-9),Vector2(-663,35),
        Vector2(-1145,-37),Vector2(-1020,339),Vector2(-627,661),Vector2(-880,554),
        Vector2(-194,-386),Vector2(-157,-183),Vector2(-204,38),Vector2(-152,421),
        Vector2(62,497),Vector2(208,554),Vector2(866,525),Vector2(1096,384),
        Vector2(52,-212),Vector2(126,-202),Vector2(1004,-186),Vector2(1067,-126),
        Vector2(157,-469),Vector2(296,-545),Vector2(1004,-540),Vector2(1141,-31)
    ]:
        _verge(point,_rng.randf_range(61,96))
    for point: Vector2 in [
        Vector2(-933,98),Vector2(-861,318),Vector2(-201,305),Vector2(-90,85),
        Vector2(134,354),Vector2(312,106),Vector2(511,168),Vector2(628,411),
        Vector2(798,193),Vector2(982,100),Vector2(210,-59),Vector2(656,-40)
    ]:
        _verge(point,44)
