extends SceneTree
## 作者工具：把明确引用的原模型、会战、镜头和HUD保存为正式可检查场景。

const OUT: String = "res://experiments/full3d/battle.tscn"

func _initialize() -> void:
    call_deferred("_build")

func _owned(parent: Node,child: Node,root: Node) -> void:
    parent.add_child(child)
    child.owner = root

func _build() -> void:
    var profiles: Array[Full3dUnitProfile] = []
    DirAccess.make_dir_recursive_absolute("res://data/full3d")
    for index: int in 4:
        profiles.append(_profile(index))
    var root: Full3dSession = Full3dSession.new()
    root.name = "Full3dBattle"
    var level: Node3D = load("res://experiments/full3d/battlefield.tscn").instantiate() as Node3D
    _owned(root,level,root)
    var world: Full3dWorld = Full3dWorld.new()
    world.name = "World"
    world.navigation_region = level.get_node("NavigationRegion3D") as NavigationRegion3D
    world.units_root = level.get_node("UnitsRoot") as Node3D
    world.blue_profiles = profiles
    world.red_profiles = profiles.duplicate()
    world.units_per_squad = 9
    world.bounds = Rect2(-60,-36,120,72)
    world.blue_spawn = PackedVector3Array([Vector3(-11,0.04,-7),Vector3(-11,0.04,7),Vector3(-23,0.04,-7),Vector3(-23,0.04,7)])
    world.red_spawn = PackedVector3Array([Vector3(15,0.04,-7),Vector3(15,0.04,7),Vector3(27,0.04,-7),Vector3(27,0.04,7)])
    world.projectile_scene = load("res://assets/full3d/adventurers/Assets/gltf/arrow.gltf") as PackedScene
    _owned(root,world,root)
    var camera: Full3dCamera = Full3dCamera.new()
    camera.name = "TacticalCamera3D"
    camera.size = 48.0
    camera.yaw_degrees = 35.0
    camera.near = 0.1
    camera.far = 220.0
    camera.current = true
    _owned(root,camera,root)
    root.world = world
    root.camera = camera
    root.gate = level.get_node("NavigationRegion3D/Structures/MainGate") as Node3D
    _hud(root)
    var packed: PackedScene = PackedScene.new()
    assert(packed.pack(root) == OK,"3D入口无法打包")
    assert(ResourceSaver.save(packed,OUT) == OK,"3D入口保存失败")
    root.free()
    await process_frame
    await process_frame
    print("FULL3D_SESSION_SAVED ",OUT)
    quit()

func _profile(index: int) -> Full3dUnitProfile:
    var ids: Array[String] = ["guard","greatsword","crossbow","axe"]
    var source: Array[String] = ["shield_guard","spears","archers","raiders"]
    var titles: Array[String] = ["盾剑卫队","大剑卫队","林地弩手","战斧突击队"]
    var models: Array[String] = ["Knight","Knight","Rogue_Hooded","Barbarian"]
    var profile: Full3dUnitProfile = Full3dUnitProfile.new()
    profile.title = titles[index]
    profile.stats = load("res://data/%s.tres" % source[index]) as TroopStats
    if index == 1:
        # 只有原型没有的大剑是新内容，其余兵种直接引用既有规则资源。
        profile.stats = profile.stats.duplicate() as TroopStats
        profile.stats.visual_scene = null
        profile.stats.title = profile.title
    profile.model = load("res://assets/full3d/adventurers/Characters/gltf/%s.glb" % models[index]) as PackedScene
    profile.model_scale = 0.75
    if index <= 1:
        profile.hidden_meshes = PackedStringArray(["1H_Sword_Offhand","Badge_Shield","Rectangle_Shield","Spike_Shield"])
        if index == 0:
            profile.hidden_meshes.append("2H_Sword")
            profile.shield_mesh = &"Round_Shield"
            profile.attack_clips = [&"1H_Melee_Attack_Slice_Diagonal"]
        else:
            profile.hidden_meshes.append_array(["1H_Sword","Round_Shield"])
            profile.stats.shield = 0.0
            profile.stats.role = TroopStats.Role.RAIDER
            profile.stats.reach = 48.0
            profile.idle_clip = &"2H_Melee_Idle"
            profile.attack_clips = [&"2H_Melee_Attack_Chop"]
            profile.attack_contact_fraction = 0.51
    elif index == 2:
        profile.hidden_meshes = PackedStringArray(["Knife_Offhand","1H_Crossbow","Knife","Throwable"])
        profile.idle_clip = &"Idle"
        profile.attack_clips = [&"2H_Ranged_Shoot"]
        profile.attack_contact_fraction = 0.25
    else:
        profile.hidden_meshes = PackedStringArray(["1H_Axe_Offhand","Barbarian_Round_Shield","1H_Axe","Mug"])
        profile.idle_clip = &"2H_Melee_Idle"
        profile.attack_clips = [&"2H_Melee_Attack_Chop"]
        profile.attack_contact_fraction = 0.51
    var path: String = "res://data/full3d/%s.tres" % ids[index]
    assert(ResourceSaver.save(profile,path) == OK,"3D原模型配置保存失败")
    return load(path) as Full3dUnitProfile

func _hud(root: Full3dSession) -> void:
    var layer: CanvasLayer = CanvasLayer.new()
    layer.name = "HUD"
    _owned(root,layer,root)
    var hud: Control = Control.new()
    hud.name = "View"
    hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var theme: Theme = Theme.new()
    theme.default_font = load("res://assets/fonts/ui.ttc") as Font
    theme.default_font_size = 19
    hud.theme = theme
    _owned(layer,hud,root)
    var top: Panel = Panel.new()
    top.name = "TopBar"
    top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    top.offset_bottom = 68.0
    var panel: StyleBoxFlat = StyleBoxFlat.new()
    panel.bg_color = Color(0.045,0.08,0.075,0.94)
    panel.border_color = Color(0.48,0.57,0.40)
    panel.border_width_bottom = 2
    top.add_theme_stylebox_override("panel",panel)
    _owned(hud,top,root)
    root.title_label = _label(top,root,"Title",Rect2(24,10,570,40),23)
    root.status_label = _label(top,root,"Status",Rect2(670,12,900,40),20)
    var bottom: Panel = Panel.new()
    bottom.name = "CommandBar"
    bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    bottom.offset_top = -152
    bottom.add_theme_stylebox_override("panel",panel.duplicate())
    _owned(hud,bottom,root)
    for index: int in 4:
        var card: Button = _button(bottom,root,"Squad%d" % index,Rect2(20+index*265,12,250,92),"")
        card.toggle_mode = true
        root.cards.append(card)
    root.start_button = _button(bottom,root,"Start",Rect2(1090,12,235,43),"开战 [Enter]")
    root.pause_button = _button(bottom,root,"Pause",Rect2(1335,12,245,43),"暂停 [Space]")
    root.gate_button = _button(bottom,root,"Gate",Rect2(1090,63,490,41),"关闭城门 [E]")
    _label(bottom,root,"Controls",Rect2(22,116,1560,26),16).text = "左键选队 / 拖框多选 · Shift 加选 · 右键移动 / 攻击 / 拖阵 · 1～4 选队 · H 停止 · WASD 平移 · 中键拖动旋转 · 滚轮缩放 · Home 复位 · Tab 慢速 · R 重开"
    var overlay: Control = Control.new()
    overlay.name = "SelectionOverlay"
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _owned(hud,overlay,root)
    root.selection_overlay = overlay

func _label(parent: Control,root: Node,node_name: String,rect: Rect2,font_size: int) -> Label:
    var label: Label = Label.new()
    label.name = node_name
    label.position = rect.position
    label.size = rect.size
    label.add_theme_font_size_override("font_size",font_size)
    _owned(parent,label,root)
    return label

func _button(parent: Control,root: Node,node_name: String,rect: Rect2,text: String) -> Button:
    var button: Button = Button.new()
    button.name = node_name
    button.position = rect.position
    button.size = rect.size
    button.text = text
    button.focus_mode = Control.FOCUS_NONE
    _owned(parent,button,root)
    return button
