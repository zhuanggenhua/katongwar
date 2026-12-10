extends SceneTree
## 按已核看的指定地图装配原角色；复用正式会战与HUD，不再自拟城门/换GLB人物。

const OUTPUT: String = "res://experiments/smm_reference/battle.tscn"

func _initialize() -> void:
    call_deferred("_build")

func _build() -> void:
    DirAccess.make_dir_recursive_absolute("res://data/smm_reference")
    var profiles: Array[Full3dUnitProfile] = []
    for index: int in 4:
        profiles.append(_profile(index))
    # 只复用已有作者HUD和输入连接；旧关卡和旧人物资源全部卸下。
    var session: Full3dSession = load("res://experiments/full3d/battle.tscn").instantiate() as Full3dSession
    session.scene_file_path = ""
    session.name = "ReferenceRiverBattle"
    var old_map: Node = session.world.navigation_region.get_parent()
    session.remove_child(old_map)
    old_map.free()
    var map: Node3D = load("res://experiments/smm_reference/battlefield.tscn").instantiate() as Node3D
    session.add_child(map)
    var old_camera: Camera3D = session.camera
    session.remove_child(old_camera)
    old_camera.free()
    var camera: SmmReferenceCamera = SmmReferenceCamera.new()
    camera.name = "ReferenceCamera"
    camera.focus = Vector3(18,0,-36)
    camera.yaw_degrees = 0.0
    camera.pitch_degrees = 42.0
    camera.orbit_distance = 28.0
    camera.zoom_min = 16.0
    camera.zoom_max = 145.0
    camera.fov = 50.0
    camera.near = 0.1
    camera.far = 420.0
    camera.projection = Camera3D.PROJECTION_PERSPECTIVE
    camera.bounds = Rect2(-90,-60,180,120)
    camera.current = true
    session.add_child(camera)
    session.camera = camera
    session.scenario_title = "异世界生活 · 河岸会战"
    session.gate = null
    session.gate_button.visible = false
    session.world.navigation_region = map.get_node("NavigationRegion3D") as NavigationRegion3D
    session.world.units_root = map.get_node("UnitsRoot") as Node3D
    session.world.blue_profiles = profiles
    session.world.red_profiles = profiles.duplicate()
    session.world.projectile_scene = _native_arrow()
    session.world.bounds = Rect2(-90,-60,180,120)
    session.world.blue_deployment = Rect2(-14,-52,28,30)
    session.world.blue_spawn = PackedVector3Array([Vector3(7,0.04,-42),Vector3(7,0.04,-31),Vector3(-5,0.04,-42),Vector3(-5,0.04,-31)])
    session.world.red_spawn = PackedVector3Array([Vector3(30,0.04,-42),Vector3(30,0.04,-31),Vector3(41,0.04,-42),Vector3(41,0.04,-31)])
    _own(session,session)
    var packed: PackedScene = PackedScene.new()
    assert(packed.pack(session) == OK,"参考会战场景无法打包")
    assert(ResourceSaver.save(packed,OUTPUT) == OK,"参考会战场景保存失败")
    session.free()
    await process_frame
    await process_frame
    print("REFERENCE_SESSION_SAVED ",OUTPUT)
    quit()

func _profile(index: int) -> Full3dUnitProfile:
    var ids: Array[String] = ["shield_guard","spears","archers","raiders"]
    var stats: TroopStats = load("res://data/%s.tres" % ids[index]) as TroopStats
    var profile: Full3dUnitProfile = Full3dUnitProfile.new()
    profile.title = stats.title
    profile.stats = stats
    profile.native_scene = stats.visual_scene
    profile.canvas_to_world_scale = 0.022
    profile.model_scale = 1.0
    profile.idle_clip = &"Idle"
    profile.walk_clip = &"Walk"
    profile.run_clip = &"Run"
    profile.hit_clip = &"Stun"
    profile.death_clip = &"Dead2" if index == 3 else &"Dead1"
    profile.attack_clips = [&"Attack"]
    profile.attack_contact_fraction = 1.0/1.8333334
    profile.walk_reference_speed = 3.0
    profile.run_reference_speed = 4.3
    var path: String = "res://data/smm_reference/%s.tres" % ids[index]
    assert(ResourceSaver.save(profile,path) == OK,"原角色配置保存失败")
    return load(path) as Full3dUnitProfile

func _own(node: Node,root: Node) -> void:
    for child: Node in node.get_children():
        child.scene_file_path = ""
        child.owner = root
        _own(child,root)

func _native_arrow() -> PackedScene:
    # 沿用原2D箭塔已消费的箭矢贴图；源图尖端朝+Y，先反转以匹配会战的-Y→-Z约定。
    var arrow: Node3D = Node3D.new()
    arrow.name = "NativeArrow"
    var sprite: Sprite3D = Sprite3D.new()
    sprite.name = "OriginalArrowTexture"
    sprite.texture = load("res://assets/world/props/Tower_Top_Arrow_01.png") as Texture2D
    sprite.pixel_size = 0.009
    sprite.rotation.z = PI
    sprite.shaded = false
    sprite.double_sided = true
    sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
    arrow.add_child(sprite)
    sprite.owner = arrow
    var packed: PackedScene = PackedScene.new()
    assert(packed.pack(arrow) == OK)
    var path: String = "res://experiments/smm_reference/native_arrow.tscn"
    assert(ResourceSaver.save(packed,path) == OK)
    arrow.free()
    return load(path) as PackedScene
