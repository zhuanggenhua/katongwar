extends "res://tools/build_battlefield.gd"
## 独立视觉样图，不承载战斗规则或导航。
const STREET = preload("res://tools/creek_street_tiles.gd")
const ART = "res://assets/fortifications/lb_fortress/"

func build() -> void:
    var root: Node2D = Node2D.new()
    root.name = "FortressTerrainDemo"
    map_root = root
    var camera: Camera2D = Camera2D.new()
    camera.name = "Camera2D"
    camera.position = Vector2(0, 0)
    camera.zoom = Vector2(0.7, 0.7)
    own(camera, root)
    var tiles: TileSet = TileSet.new()
    tiles.tile_size = Vector2i(256, 256)
    tiles.add_source(atlas("res://assets/world/tiles/Forest_Field.png"), 0)
    ground_tiles(tiles, Rect2(-1280, -800, 2560, 1600))
    var material: ShaderMaterial = ShaderMaterial.new()
    material.shader = load("res://assets/village/creek_meadow.gdshader")
    root.get_node("MeadowTiles").material = material
    var road = STREET.new(10.0)
    road.lane(PackedVector2Array([Vector2(-350, 760), Vector2(-370, 585), Vector2(-310, 430), Vector2(-200, 320), Vector2(-75, 205), Vector2(0, 30), Vector2(0, -160)]), 150.0)
    own(road.layer(load("res://assets/world/tiles/Forest_Road.png"), false, "SingleWindingRoad", -101), root)
    var cobble = STREET.new(10.0)
    cobble.lane(PackedVector2Array([Vector2(0, -185), Vector2(0, -65), Vector2(-32, 18)]), 110.0)
    own(cobble.layer(load("res://assets/world/tiles/Cobblestone.png"), true, "GateCobble", -100), root)
    scenery = Node2D.new()
    scenery.name = "Scenery"
    own(scenery, root)
    _asset("lb_terrain_cliff_ramp.png", Vector2(500, 215), Vector2(520, 230), -5)
    for x: float in [-480.0, -240.0, 240.0, 480.0]:
        _asset("lb_wall_horiz.png", Vector2(x, -220), Vector2(246, 210), 0)
    _asset("lb_wall_bastion.png", Vector2(-680, -205), Vector2(255, 250), 1)
    _asset("lb_wall_bastion.png", Vector2(680, -205), Vector2(255, 250), 1)
    _asset("lb_gate_arch_closed.png", Vector2(0, -220), Vector2(250, 210), 2)
    _asset("lb_wall_stairs.png", Vector2(345, -385), Vector2(120, 150), 3)
    var guards: TroopStats = load("res://data/shield_guard.tres")
    var archers: TroopStats = load("res://data/archers.tres")
    for row: int in 2:
        for col: int in 13:
            if col == 6:
                continue
            var soldier: Node2D = (archers if row == 0 else guards).visual_scene.instantiate() as Node2D
            soldier.name = "WallSoldier_%d_%d" % [row, col]
            soldier.position = Vector2(-570 + col * 95, -297 + row * 54)
            soldier.z_index = 4
            own(soldier, scenery)
    for i: int in 5:
        var soldier: Node2D = guards.visual_scene.instantiate() as Node2D
        soldier.name = "RampSoldier_%d" % i
        soldier.position = [Vector2(405, 177), Vector2(475, 177), Vector2(545, 177), Vector2(500, 220), Vector2(500, 262)][i]
        soldier.z_index = 4
        own(soldier, scenery)
    var rng: RandomNumberGenerator = RandomNumberGenerator.new()
    rng.seed = 420310
    var trees: Array[String] = ["Tree_03_Green", "Tree_04_Green", "Tree_08_Green", "Tree_10_Green", "Small_Tree_01_Green", "Small_Tree_02_Green"]
    for side: int in 4:
        for i: int in 27:
            var p: Vector2
            if side < 2:
                p = Vector2(-1150 + i * 88 + rng.randf_range(-25, 25), (-560 if side == 0 else 690) + rng.randf_range(-70, 70))
                if side == 1 and p.x > -550 and p.x < -170:
                    continue
            else:
                p = Vector2((-1050 if side == 2 else 1050) + rng.randf_range(-90, 90), -600 + i * 50 + rng.randf_range(-25, 25))
            var shadow: Sprite2D = Sprite2D.new()
            shadow.name = "TreeShadow_%d_%d" % [side, i]
            shadow.texture = load("res://assets/world/shadows/Shadow.png")
            shadow.position = p
            shadow.scale = Vector2(100, 38) / shadow.texture.get_size()
            shadow.modulate.a = 0.28
            shadow.z_index = 5
            own(shadow, scenery)
            var t: Sprite2D = prop(trees[rng.randi_range(0, trees.size() - 1)], p, rng.randf_range(145, 220))
            t.z_index = 6
    for i: int in 75:
        var p: Vector2 = Vector2(rng.randf_range(-960, 960), rng.randf_range(-610, 625))
        if absf(p.x) < 430 or (p.x > 180 and p.x < 800 and p.y > 0 and p.y < 430) or p.y < -80:
            continue
        var label: String = ["Bush_01_Green", "Bush_02_Green", "Grass_04_Green", "Stone_01_Gray"][i % 4]
        var decoration: Sprite2D = prop(label, p, rng.randf_range(25, 50))
        decoration.z_index = 3
    var packed: PackedScene = PackedScene.new()
    var err: Error = packed.pack(root)
    if err == OK:
        err = ResourceSaver.save(packed, "res://scenes/fortress_terrain_demo.tscn")
    root.free()
    print("Fortress terrain demo save: ", err)
    quit(err)

func _asset(file: String, point: Vector2, dimensions: Vector2, layer: int, flip_vertical: bool = false) -> void:
    var sprite: Sprite2D = Sprite2D.new()
    sprite.name = file.get_basename()
    sprite.texture = load(ART + file)
    sprite.position = point
    sprite.scale = dimensions / sprite.texture.get_size()
    sprite.z_index = layer
    sprite.flip_v = flip_vertical
    own(sprite, scenery)
