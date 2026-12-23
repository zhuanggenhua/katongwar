extends SceneTree
## Rebuildable browser data. All poses are evaluated by the formal project's objects.

const FPS: int = 60
const DT: float = 1.0 / FPS
const DIRECTION_DEBUG_POINTS: Array[String] = ["parent", "pivot", "mountedPivot", "nativeGrip", "grip", "weaponOrigin"]
const MESH_GEOMETRY_FIELDS: Array[String] = ["vertices", "uvs", "indices", "colors"]
const ATTACK_DIRECTIONS: Dictionary[String, Vector2] = {
    "right": Vector2.RIGHT, "up_right": Vector2(1, -1), "up": Vector2.UP,
    "up_left": Vector2(-1, -1), "left": Vector2.LEFT,
    "down_left": Vector2(-1, 1), "down": Vector2.DOWN, "down_right": Vector2(1, 1),
}
const TRIAL: PackedScene = preload("res://scenes/greatsword_trial.tscn")
const FoldWeapon = preload("res://scripts/ruby_weapon_transform.gd")
const ScytheAttack = preload("res://scripts/ruby_scythe_attack.gd")
const ScytheShot = preload("res://scripts/ruby_scythe_shot.gd")
const MuzzleFlash = preload("res://scripts/ruby_muzzle_flash.gd")
const PetalBurst = preload("res://scripts/ruby_petal_burst.gd")
const PetalBurstVFX = preload("res://scripts/ruby_petal_burst_vfx.gd")
const DirectionModel = preload("res://tools/character_preview/direction_model.gd")
const GAME_ACTION_ORDER: Array[String] = ["Idle", "reactions/Hit", "Attack", "Jump Attack",
    "Walk", "Run", "Dead1", "Dead2", "Victory", "Defeat", "idle", "move", "sweep", "whirlwind"]
const LABELS: Dictionary = {
    "Idle": "待机", "Walk": "行走", "Run": "奔跑", "Attack": "攻击",
    "Jump Attack": "跳跃攻击", "Double Attack": "连续攻击", "Dead1": "死亡一",
    "Dead2": "死亡二", "Stun": "眩晕（Stun）", "Skill": "技能", "Roll": "翻滚",
    "Victory": "胜利", "Defeat": "失败", "Hit": "受击", "reactions/Hit": "受击（Hit）", "Jump": "跳跃",
    "Dance": "舞蹈", "Dead3": "死亡三", "Fishing_Catch": "钓鱼起竿",
    "Fishing_Idle": "钓鱼待机", "Fishing_Real": "钓鱼收线", "Fishing_Throwing": "钓鱼抛竿",
}
const OUTFIT_LABELS: Dictionary[String, String] = {
    "helmet": "头盔", "clothes": "服装", "shield": "盾牌", "weapon": "武器",
}
const OUTFIT_SOURCE_PATHS: Dictionary[String, String] = {
    "helmet": "Visual/Body/Head/Helmet", "clothes": "Visual/Body/Chest",
    "shield": "Visual/HandLeft/Shield", "weapon": "Visual/HandRight/Sword",
}
const OUTFIT_DUMMY_PATHS: Dictionary[String, String] = OUTFIT_SOURCE_PATHS
const OUTFIT_HERO_PATHS: Dictionary[String, String] = {
    "helmet": "BoneSweep/Skeleton2D/Hips/Chest/Head/Helmet",
    "clothes": "BoneSweep/Skeleton2D/Hips/Chest/Clothes",
}

var _output: String = ""
var _prefix: String = "/data"
var _fingerprint: String = ""
var _manifest: Dictionary = {}
var _texture_ids: Dictionary[int, String] = {}
var _image_ids: Dictionary[String, String] = {}
var _warnings: Array[String] = []
var _draw_order: int = 0
var _capture_depths: Array[int] = []
var _capture_model: bool = false
var _model_draws: Array[Dictionary] = []
var _continuous_space_failures: Dictionary[String, bool] = {}
var _bounds: Rect2
var _has_bounds: bool = false
var _clip_count: int = 0
var _frame_count: int = 0
var _failed: bool = false
var _outfit_templates: Dictionary[String, Dictionary] = {}
var _outfit_targets: Dictionary[int, String] = {}
var _outfit_normal_layers: Dictionary[int, String] = {}

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var arguments: PackedStringArray = OS.get_cmdline_user_args()
    for index: int in range(0, arguments.size() - 1, 2):
        match arguments[index]:
            "--output": _output = arguments[index + 1]
            "--url-prefix": _prefix = arguments[index + 1]
            "--fingerprint": _fingerprint = arguments[index + 1]
    if _output.is_empty():
        push_error("Exporter requires --output <absolute cache directory>.")
        quit(2)
        return
    DirAccess.make_dir_recursive_absolute(_output.path_join("textures"))
    _manifest = {
        "schemaVersion": 1, "generatedAt": Time.get_datetime_string_from_system(true) + "Z",
        "sourceFingerprint": _fingerprint, "textures": {}, "characters": [],
        "effects": [], "combos": [], "warnings": [], "references": [],
        "sampling": {"engine": Engine.get_version_info().string, "fps": FPS,
            "driver": "Godot scene/AnimationPlayer and actual project step methods"},
    }
    for identity: String in ["shield_guard", "spears", "archers", "raiders"]:
        var stats: TroopStats = load("res://data/%s.tres" % identity) as TroopStats
        if stats == null or stats.visual_scene == null:
            _fail("Missing actual troop resource: " + identity)
            continue
        _export_native(identity, stats.title, stats.visual_scene, stats)
    _export_native("training_dummy", "剑盾稻草假人", load("res://scenes/units/training_dummy.tscn") as PackedScene)
    _export_native("village_resident", "村民（实际基础场景）", load("res://scenes/units/village_resident.tscn") as PackedScene)
    _export_native("village_sentry", "村庄哨兵（实际基础场景）", load("res://scenes/units/village_sentry.tscn") as PackedScene)
    _export_village_variants()
    _export_hero()
    _export_ruby_rose()
    _export_ruby_rose("ruby_rose_v2", "露比·第二版试装", "res://tools/character_preview/fixtures/ruby_rose_v2.tscn")
    _manifest.warnings = _warnings
    _manifest["counts"] = {"clips": _clip_count, "frames": _frame_count,
        "textures": _manifest.textures.size(), "characters": _manifest.characters.size()}
    _write_json(_output.path_join("manifest.json"), _manifest)
    print("PREVIEW_EXPORT ", JSON.stringify(_manifest.counts))
    quit(1 if _failed else 0)

func _export_native(identity: String, title: String, packed: PackedScene, stats: TroopStats = null,
        provided_actor: Node2D = null, source_override: String = "") -> void:
    var actor: Node2D = provided_actor if provided_actor != null else packed.instantiate() as Node2D
    root.add_child(actor)
    _disable_automatic(actor)
    if actor is LegionSoldier:
        var regiment: LegionRegiment = LegionRegiment.new()
        regiment.stats = stats if stats != null else (actor as VillageResident).stats
        regiment.initial_count = 1
        (actor as LegionSoldier).initialize(regiment, Vector2.ZERO, 0)
    var player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer
    var item: Dictionary = _item(identity, title, "character", packed.resource_path, "Idle")
    if identity == "training_dummy":
        item["outfit"] = _outfit_options(OUTFIT_DUMMY_PATHS)
    if not source_override.is_empty():
        item.source = source_override
        item["availability"] = "溪湾图中已配置；当前主入口为城镇图，不自动替换主入口造型"
    item["driver"] = "Godot AnimationPlayer（原分件关节；原包动作与项目新作分别标明来源）"
    for clip_name: StringName in player.get_animation_list():
        if clip_name == &"RESET":
            continue
        if actor is LegionSoldier:
            (actor as LegionSoldier)._play_native(clip_name)
        else:
            player.play(&"RESET")
            player.advance(0.0)
            player.play(clip_name)
            player.advance(0.0)
        var native_clip: Animation = player.get_animation(clip_name)
        var duration: float = native_clip.length
        var loop: bool = native_clip.loop_mode != Animation.LOOP_NONE
        var frames: Array[Dictionary] = []
        var direction_debug: Dictionary = {}
        var direction_component: WeaponDirection2D = actor.get("_weapon_direction") as WeaponDirection2D
        _reset_bounds()
        for frame_index: int in _samples(duration, loop):
            player.seek(minf(frame_index * DT, maxf(duration - 0.00001, 0.0)), true)
            frames.append({"draws": _capture(actor, actor, identity == "training_dummy")})
            _append_direction_debug(direction_debug, direction_component, actor)
        var directions: Dictionary = {}
        if actor.has_method("supports_attack_direction") and bool(actor.call("supports_attack_direction", clip_name)):
            directions = _sample_aimed_attacks(actor, clip_name, duration, loop)
        elif stats != null and actor is LegionSoldier and clip_name in [&"Attack", &"Jump Attack"]:
            directions = _sample_attack_directions(actor as LegionSoldier)
        item.clips.append(_save_clip(identity, String(clip_name), str(LABELS.get(String(clip_name), clip_name)),
            duration, loop, frames, "原资源动画（可预览；玩法是否使用见来源）", _animation_events(native_clip), directions, direction_debug))
    if actor is TrainingDummy:
        _export_dummy_impact(actor as TrainingDummy)
    _classify_character_clips(actor, item)
    _manifest.characters.append(item)
    actor.free()

func _sample_attack_directions(soldier: LegionSoldier) -> Dictionary:
    # 由正式表现消费者求值左右朝向，网页只复用已核实的镜像映射。
    var original_scale: Vector2 = soldier.visual.scale
    var original_target: LegionSoldier = soldier.attack_target
    var original_time: float = soldier.attack_time
    var target: LegionSoldier = LegionSoldier.new()
    soldier.attack_target = target
    soldier.attack_time = 1.0
    var facings: Dictionary = {}
    for direction: String in ATTACK_DIRECTIONS:
        target.position = soldier.position + ATTACK_DIRECTIONS[direction].normalized() * 100.0
        var results: Array[int] = []
        for initial: int in [-1, 1]:
            soldier.visual.scale = Vector2(absf(original_scale.x) * initial, original_scale.y)
            soldier.step_visual(0.0)
            results.append(int(signf(soldier.visual.scale.x)))
        if results[0] == results[1]:
            facings[direction] = results[0]
        elif results == [-1, 1]:
            facings[direction] = 0 # 纯上/下保留原左右朝向。
        else:
            _fail("Unsupported native attack-facing behavior: " + direction)
    soldier.attack_target = original_target
    soldier.attack_time = original_time
    soldier.visual.scale = original_scale
    target.free()
    return {"mode": "horizontal", "facings": facings, "source": "LegionSoldier.step_visual"}

func _sample_aimed_attacks(actor: Node2D, clip_name: StringName, duration: float, loop: bool) -> Dictionary:
    var original_bounds: Rect2 = _bounds
    var original_has_bounds: bool = _has_bounds
    var all_bounds: Rect2 = original_bounds
    var soldier: LegionSoldier = actor as LegionSoldier
    var player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer
    var visual: Node2D = actor.get_node("Visual") as Node2D
    var original_scale: Vector2 = visual.scale
    var original_target: LegionSoldier = soldier.attack_target if soldier != null else null
    var original_time: float = soldier.attack_time if soldier != null else 0.0
    var target: LegionSoldier = LegionSoldier.new()
    var variants: Dictionary = {}
    var model_variants: Dictionary = {}
    var debug_variants: Dictionary = {}
    for direction: String in ATTACK_DIRECTIONS:
        actor.call("restore_attack_direction")
        if soldier != null:
            soldier._play_native(clip_name)
            soldier.attack_target = target
            soldier.attack_time = 1.0
        else:
            player.play(&"RESET")
            player.advance(0.0)
            player.play(clip_name)
            player.advance(0.0)
        visual.scale = original_scale
        var heading: Vector2 = ATTACK_DIRECTIONS[direction].normalized()
        target.position = actor.position + heading * 100.0
        _reset_bounds()
        var frames: Array[Dictionary] = []
        var model_frames: Array[Dictionary] = []
        var direction_debug: Dictionary = {}
        for frame_index: int in _samples(duration, loop):
            actor.call("restore_attack_direction")
            player.seek(minf(frame_index * DT, maxf(duration - 0.00001, 0.0)), true)
            if soldier != null:
                # 正式step_visual执行身体左右翻转与同一武器瞄准，不在网页另造方向动作。
                soldier.step_visual(0.0)
            else:
                if not is_zero_approx(heading.x):
                    visual.scale.x = absf(original_scale.x) * signf(heading.x)
                actor.call("apply_attack_direction", heading)
            _check_continuous_space(actor.get("_weapon_direction") as WeaponDirection2D, String(clip_name))
            _capture_model = true
            frames.append({"draws": _capture(actor, actor, actor is TrainingDummy)})
            model_frames.append({"draws": _model_draws.duplicate()})
            _capture_model = false
            _append_direction_debug(direction_debug, actor.get("_weapon_direction") as WeaponDirection2D, actor)
        all_bounds = all_bounds.merge(_bounds)
        variants[direction] = {"frames": frames, "bounds": [_number(_bounds.position.x), _number(_bounds.position.y),
            _number(_bounds.end.x), _number(_bounds.end.y)]}
        model_variants[direction] = {"frames": model_frames}
        debug_variants[direction] = direction_debug
    actor.call("restore_attack_direction")
    if soldier != null:
        soldier.attack_target = original_target
        soldier.attack_time = original_time
    visual.scale = original_scale
    target.free()
    _bounds = original_bounds
    _has_bounds = original_has_bounds
    return {"mode": "sampled", "source": "WeaponDirection2D / actual character.apply_attack_direction",
        "mirrorWithTarget": true, "facingThreshold": 0.13 if soldier != null else 0.00001,
        "continuous": DirectionModel.build(model_variants, true), "_continuousSources": model_variants,
        "_debugVariants": debug_variants,
        "bounds": [_number(all_bounds.position.x), _number(all_bounds.position.y), _number(all_bounds.end.x), _number(all_bounds.end.y)],
        "variants": variants}

func _classify_character_clips(actor: Node2D, item: Dictionary) -> void:
    # 预览用途目录对照正式消费者；存在于共享动画库不代表本角色接入了玩法。
    var used: Array[String] = ["Idle", "reactions/Hit"]
    if actor is VillageResident:
        var resident: VillageResident = actor as VillageResident
        used.append("Run" if resident.stats.role == TroopStats.Role.RAIDER else "Walk")
    elif actor is LegionSoldier:
        var soldier: LegionSoldier = actor as LegionSoldier
        used.append_array(["Walk", "Run", "Attack", "Victory", "Defeat"])
        used.append("Dead2" if soldier.regiment.stats.role == TroopStats.Role.RAIDER else "Dead1")
        if soldier.regiment.stats.role != TroopStats.Role.ARCHER:
            used.append("Jump Attack")
    for clip: Dictionary in item.clips:
        clip["usage"] = "game" if clip.id in used else "source"
        if clip.id == "reactions/Hit":
            clip.origin = "项目新作，原分件关节曲线；正式角色与假人共用的独立受击动画。"
        elif clip.id == "Stun":
            clip.origin = "原素材眩晕动作（Stun），保留完整原曲线；仅作源动作预览。"
        elif clip.usage == "game":
            clip.origin = "正式角色已使用的原生动作；原资源库曲线"
    item.clips.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
        if left.usage != right.usage:
            return left.usage == "game"
        var left_order: int = GAME_ACTION_ORDER.find(left.id)
        var right_order: int = GAME_ACTION_ORDER.find(right.id)
        left_order = 100 if left_order < 0 else left_order
        right_order = 100 if right_order < 0 else right_order
        return left.id < right.id if left_order == right_order else left_order < right_order)

func _export_village_variants() -> void:
    # Read actual instance overrides without entering or rebuilding the whole map.
    var source: String = "res://scenes/creek_village.tscn"
    var map_scene: Node2D = (load(source) as PackedScene).instantiate() as Node2D
    var residents: Node = map_scene.get_node("Residents")
    var titles: Dictionary = {"Shopkeeper": "商贩", "Smith": "铁匠", "Farmer": "农夫",
        "WaterCarrier": "挑水人", "Innkeeper": "旅店主", "Woodcutter": "樵夫"}
    var base: PackedScene = load("res://scenes/units/village_resident.tscn") as PackedScene
    for node: Node in residents.get_children():
        var resident: VillageResident = node as VillageResident
        if resident == null or resident.headwear == null:
            continue
        var original_name: String = String(resident.name)
        resident.owner = null
        residents.remove_child(resident)
        resident.position = Vector2.ZERO
        _export_native("creek_" + original_name.to_snake_case(), "溪湾·" + str(titles.get(original_name, original_name)),
            base, null, resident, source + ":Residents/" + original_name)
    map_scene.free()

func _export_dummy_impact(dummy: TrainingDummy) -> void:
    var effect: Dictionary = _item("straw_impact", "稻草命中碎屑", "effect", "res://scripts/training_dummy.gd#_show_hit", "impact")
    dummy.receive_hit(29.0, Vector2(-70, 0))
    _reset_bounds()
    var frames: Array[Dictionary] = []
    for sample: int in _samples(TrainingDummy.IMPACT_DURATION, false):
        if sample > 0:
            dummy.step_visual(DT)
        frames.append({"draws": _capture(dummy.impact, dummy.impact)})
    effect.clips.append(_save_clip("straw_impact", "impact", "原四格命中（0.18秒）", TrainingDummy.IMPACT_DURATION,
        false, frames, "正式Impact Sprite2D＋_show_hit透明度时钟", []))
    _manifest.effects.append(effect)

func _new_trial(packed: PackedScene = null) -> Node2D:
    var scene: PackedScene = TRIAL if packed == null else packed
    var trial: Node2D = scene.instantiate() as Node2D
    root.add_child(trial)
    _disable_automatic(trial)
    return trial

func _export_hero() -> void:
    var hero_item: Dictionary = _item("greatsword_hero", "大剑英雄", "character", "res://scenes/greatsword_trial.tscn:Actors/Hero", "idle")
    hero_item["outfit"] = _outfit_options(OUTFIT_HERO_PATHS)
    hero_item["driver"] = "实际 GreatswordHero.step＋Skeleton2D/Bone2D＋ArrayMesh刀光"
    for action: String in ["idle", "move", "sweep", "whirlwind"]:
        hero_item.clips.append(_sample_hero_action("greatsword_hero", action, TRIAL, "game"))
    _manifest.characters.append(hero_item)
    for action: String in ["sweep", "whirlwind"]:
        _export_combo(action)

func _export_ruby_rose(identity: String = "ruby_rose", title: String = "露比·同人试装",
        scene_path: String = "res://tools/character_preview/fixtures/ruby_rose.tscn") -> void:
    if not FileAccess.file_exists(scene_path):
        return
    var packed: PackedScene = load(scene_path) as PackedScene
    if packed == null:
        _fail("Invalid Ruby Rose try-on preview fixture: " + scene_path)
        return
    var item: Dictionary = _item(identity, title, "character", scene_path + ":Actors/Hero", "idle")
    item["outfit"] = _outfit_options(OUTFIT_HERO_PATHS)
    item["driver"] = "原Skeleton2D/Bone2D骨骼与原Idle/Walk动作的同人分件试装预览"
    item["description"] = "同人分件试装：原Body/Face/Eyes与原动作未改，仅预览待机、行走兼容性；未接入战斗，不是新攻击。"
    for action: String in ["idle", "move"]:
        item.clips.append(_sample_hero_action(identity, action, packed, "preview",
            "同人分件试装；原Body/Face/Eyes与原Idle/Walk动作未改，仅待机、行走预览，未接入战斗。"))
    if identity == "ruby_rose":
        item["driver"] = "原英雄骨骼＋独立AnimationPlayer；真实FBX层级/源曲线转换为2D网格，枪尾保留双形变"
        item["description"] = "同人试装：原Body/Face/Eyes与Idle/Walk未改；共用同一机械武器，提供展开镰刀EX四连射与收镰后的步枪三连发、枪口闪光。仅动作试装，未接入战斗伤害。"
        item["knownLimits"] = ["采用FBX Take 001的4–10秒收枪段，线性适配为0.65秒动作＋0.15秒末停；瞄具保持源切片的未展开状态。",
            "枪托板生图未返回；当前复用原武器红面/钢面材质映射真实分件，没有新生成枪托图。"]
        item.clips.append(_sample_hero_action(identity, "fold_to_rifle", packed, "preview",
            "实际FBX Take 001源4–10秒的层级与关键帧转换；0.65秒连续收枪＋0.15秒末停。独立后柄旋转、后杆平移、尾端双形变，恒定材质，不切换整枪图片，不含射击/装填。"))
        item.clips.append(_sample_hero_action(identity, "attack_old", packed, "preview",
            "原有ScytheAttack骨骼普攻，归档曲线原样保留；由实际RubyScytheAttack播放器采样，未加入命中/伤害。"))
        item.clips.append(_sample_hero_action(identity, "attack_new", packed, "preview",
            "ScytheDoubleAttack项目骨骼动作，参考用户选定c0r_vo八帧GIF；原分件/握点不变，实际AnimationPlayer采样，未加入命中/伤害。"))
        _unify_clip_bounds(identity, ["attack_old", "attack_new"])
        _export_attack_references(item.clips[-1])
        _export_fold_references()
        item.clips.append(_sample_hero_action(identity, "ex_shot", packed, "preview",
            "AttackAndShotEx源130tick时序与28/49/70/91tick四次开火；现有骨架/展开机械武器，局部后坐。闪光为原模型软件渲染近似八帧，不含弹道/命中/伤害。"))
        _export_mod_references()
        _export_muzzle_flash()
        item.clips.append(_sample_hero_action(identity, "rifle_shot", packed, "preview",
            "MOD rifle_burst重组原Shot帧；仅原6–42tick的闭合持枪段，36tick、相对4/12/20tick三次开火。保持现有机械收枪末态，不在本动作重新变形；复用枪口闪光，未接弹道/伤害。"))
        _export_mod_references("ruby_rifle_shot", "rifle_shot", "原MOD · 步枪三连发（同步闭合段）",
            "选自MOD rifle_burst原70tick中的6–42tick闭合持枪段：4张独立原图、8段曝光、36tick；三次源开火10/18/26tick对应本段4/12/20tick。原图按根锚点对齐；不把原流程中的收折/重新展开塞入独立射击动作，非逐帧临摹。")
        item.clips.append(_sample_hero_action(identity, "petal_burst", packed, "preview",
            "MOD UltimateAssault两段292tick编排的项目适配，原骨架滚身/回旋/挥镰与两段实际位移；红螺旋为原帧、红尾迹为源模型软件近似。散落花瓣缺原粒子/外部材质纹理，未实现；不含条件隐身、命中或伤害。"))
        _export_mod_references("ruby_petal_burst", "petal_burst", "原MOD · Petal Burst人物编排（同步原帧）",
            "26张独立原图、88段曝光、292tick；原人物帧不含根位移、透明度和特效。参考为MOD静态两段编排，不能当作原游戏条件命中分支实录。项目保持现有3/4分件，平面滚身适配源纵轴翻身；两段位移采用MOD AddMotions的预览比例。旧版为红螺旋和尾迹，新版以实机 Petal Burst 约 6–13 秒的穿身和延迟八击为参考。")
        item.clips.append(_sample_hero_action(identity, "petal_burst_flow", packed, "preview",
            "实机节奏改编。穿身后滑行，假人原地承受七次追加斩光，第八击挑飞。下方 MOD 双段仅供姿势对照，后半段不同步。未接战场伤害。"))
        _unify_clip_bounds(identity, ["petal_burst", "petal_burst_flow"])
        item.clips.append(_sample_hero_action(identity, "petal_dance", packed, "preview",
            "花瓣之舞 · UltimateDance 完整试装。原骨架与展开镰刀，举镰、转镰、挑起、终结收斩。固定连播强化版命中分支，无战斗判定。"))
        item.clips.append(_sample_hero_action(identity, "petal_dance_red", packed, "preview",
            "Red 宣传片动作参考 · 移动回旋接 MOD 终结段。架镰、开火、回切、收势。假人仅播放共享受击。未接战斗判定。"))
        _export_mod_references("ruby_petal_dance", "petal_dance", "原 MOD · 花瓣之舞（同步原帧）",
            "48 张人物原帧，55 段曝光。12–61 保留原定势，174 起连播终结段。原帧展示姿势，不含位移和特效。现有骨架以侧身转体表现背向，花瓣按动作轨迹适配。")
        item.clips.append(_sample_hero_action(identity, "red_reaper", packed, "preview",
            "原骨架演出试装。俯冲接近、腾空翻转、月下终结与花瓣转场。假人仅播放共享受击，未接入战场。"))
        _export_mod_references("ruby_red_reaper", "red_reaper", "原 MOD · Red Reaper（同步原帧）",
            "AstralHeat · 60 Hz，109 段曝光。172–201 和 369–392 为原始空帧。参考只含人物，夜幕、连闪与花瓣由项目独立表现。")
        _export_petal_burst_vfx()
    _manifest.characters.append(item)

func _unify_clip_bounds(identity: String, clip_ids: Array[String]) -> void:
    var clips: Array[Dictionary] = []
    var paths: Array[String] = []
    var bounds: Rect2
    var directional_bounds: Rect2
    var has_directional_bounds: bool = false
    var continuous_bounds: Rect2
    var has_continuous_bounds: bool = false
    for clip_id: String in clip_ids:
        var path: String = _output.path_join("clips").path_join(identity).path_join(clip_id + ".json")
        var clip: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
        var b: Array = clip.bounds
        var actual: Rect2 = Rect2(Vector2(b[0], b[1]), Vector2(b[2] - b[0], b[3] - b[1]))
        bounds = actual if clips.is_empty() else bounds.merge(actual)
        if clip.has("attackDirections"):
            var d: Array = clip.attackDirections.bounds
            var directed: Rect2 = Rect2(Vector2(d[0], d[1]), Vector2(d[2] - d[0], d[3] - d[1]))
            directional_bounds = directional_bounds.merge(directed) if has_directional_bounds else directed
            has_directional_bounds = true
            if clip.attackDirections.has("continuous"):
                var c: Array = clip.attackDirections.continuous.bounds
                var continuous: Rect2 = Rect2(Vector2(c[0], c[1]), Vector2(c[2] - c[0], c[3] - c[1]))
                continuous_bounds = continuous_bounds.merge(continuous) if has_continuous_bounds else continuous
                has_continuous_bounds = true
        clips.append(clip)
        paths.append(path)
    var shared: Array = [_number(bounds.position.x), _number(bounds.position.y),
        _number(bounds.end.x), _number(bounds.end.y)]
    for index: int in clips.size():
        clips[index]["bounds"] = shared
        if clips[index].has("attackDirections"):
            clips[index].attackDirections.bounds = _bounds_array(directional_bounds)
            if clips[index].attackDirections.has("continuous"):
                clips[index].attackDirections.continuous.bounds = _bounds_array(continuous_bounds)
        _write_json(paths[index], clips[index])

func _export_attack_references(clip: Dictionary) -> void:
    var source_root: String = "res://tools/character_preview/references/ruby_corvo/"
    var timing: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source_root + "source.json")) as Dictionary
    var destination: String = _output.path_join("references/ruby_corvo")
    DirAccess.make_dir_recursive_absolute(destination)
    var frames: Array[Dictionary] = []
    for entry: Dictionary in timing.frames:
        var file: String = entry.file
        if file != file.get_file() or DirAccess.copy_absolute(ProjectSettings.globalize_path(source_root + file), destination.path_join(file)) != OK:
            _fail("Could not copy chosen original GIF frame: " + file)
            return
        frames.append({"label": "原GIF %d/8 · %.1f秒" % [int(entry.index) + 1, float(entry.startMs) / 1000.0],
            "durationMs": entry.durationMs, "url": _prefix + "/references/ruby_corvo/" + file})
    _manifest.references.append({"objectId": "ruby_rose", "clipId": "attack_new", "kind": "chosen_gif_frames",
        "title": "已选c0r_vo原GIF·完整八帧", "description": "原GIF为8帧各100ms，共0.8秒；这里保留全幅原图与原方向。骨骼保持现有朝右，分析时水平镜像理解刀路，是动作适配而非逐帧复刻。骨骼按60Hz导出，共%d个样本，与原GIF8帧分别计数；旧版独立保留。" % int(clip.frameCount), "frames": frames})

func _export_fold_references() -> void:
    var directory: String = _output.path_join("references/ruby_fold")
    DirAccess.make_dir_recursive_absolute(directory)
    var timing_path: String = "res://tools/character_preview/references/ruby_fold/timing.json"
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(timing_path))
    if not parsed is Dictionary or not parsed.has("frames"):
        _fail("Invalid original Shot timing metadata: " + timing_path)
        return
    var timing: Dictionary = parsed
    var frames: Array[Dictionary] = []
    for entry: Dictionary in timing.frames:
        var file_name: String = String(entry.file)
        if file_name != file_name.get_file():
            _fail("Invalid original pose file name: " + file_name)
            return
        var source: String = "res://tools/character_preview/references/ruby_fold/" + file_name
        if not FileAccess.file_exists(source):
            _fail("Missing source pose reference: " + source)
            return
        var result: Error = DirAccess.copy_absolute(ProjectSettings.globalize_path(source), directory.path_join(file_name))
        if result != OK:
            _fail("Could not copy source pose reference: " + source)
            return
        frames.append({"tick": entry.start_tick, "holdTicks": entry.hold_ticks,
            "url": _prefix + "/references/ruby_fold/" + file_name})
    _manifest.references.append({"objectId": "ruby_rose", "clipId": "fold_to_rifle", "kind": "mod_frames",
        "title": "原MOD完整Shot序列参考", "fps": timing.fps, "durationTicks": timing.duration_ticks,
        "description": "原MOD完整13帧/54tick；只作二维开闭外观交叉参照，当前机械曲线来自已核FBX。未制作后续射击，非原MOD逐帧复刻。", "frames": frames})
    var mechanical_frames: Array[Dictionary] = []
    for entry: Dictionary in [{"file": "native_2517.png", "label": "原片 83.984秒"},
            {"file": "native_2522.png", "label": "原片 84.151秒"},
            {"file": "native_2533.png", "label": "原片 84.518秒"}]:
        var source: String = "res://tools/character_preview/references/ruby_fold/" + String(entry.file)
        var result: Error = DirAccess.copy_absolute(ProjectSettings.globalize_path(source), directory.path_join(String(entry.file)))
        if result != OK:
            _fail("Could not copy mechanical source reference: " + source)
            return
        mechanical_frames.append({"label": entry.label, "url": _prefix + "/references/ruby_fold/" + String(entry.file)})
    _manifest.references.append({"objectId": "ruby_rose", "clipId": "fold_to_rifle", "kind": "mechanical_video_frames",
        "title": "原片外形交叉参照", "fps": 29.97,
        "description": "29.97fps原片83.98–84.52秒；辅助对照外形与器械职责，不是当前FBX曲线来源。", "frames": mechanical_frames})
    var rig_frames: Array[Dictionary] = []
    for entry: Dictionary in [{"file": "fbx_scythe4.png", "label": "FBX源 4秒·展开镰"},
            {"file": "fbx_rifle10.png", "label": "FBX源 10秒·枪态"}]:
        var source: String = "res://tools/character_preview/references/ruby_fold/" + String(entry.file)
        if DirAccess.copy_absolute(ProjectSettings.globalize_path(source), directory.path_join(String(entry.file))) != OK:
            _fail("Could not copy actual FBX pose reference: " + source)
            return
        rig_frames.append({"label": entry.label, "url": _prefix + "/references/ruby_fold/" + String(entry.file)})
    _manifest.references.append({"objectId": "ruby_rose", "clipId": "fold_to_rifle", "kind": "fbx_rig_reference",
        "title": "实际FBX结构与动作来源", "description": "Crescent Rose.fbx / Take 001，源4–10秒。Godot实际动画求值后的固定正交几何投影，颜色只区分部件；不是正式美术。已移除全武器展示根变换。", "frames": rig_frames})

func _export_muzzle_flash() -> void:
    var packed: PackedScene = load("res://scenes/units/ruby_muzzle_flash.tscn") as PackedScene
    var flash: MuzzleFlash = packed.instantiate() as MuzzleFlash
    root.add_child(flash)
    var frames: Array[Dictionary] = []
    var duration: float = 8.0 / 60.0
    _reset_bounds()
    for tick: int in _samples(duration, false):
        flash.sample(float(tick) / 60.0, PackedFloat32Array([0.0]), Transform2D.IDENTITY)
        frames.append({"draws": _capture(flash, flash)})
    var item: Dictionary = _item("ruby_muzzle", "EX射击·枪口闪光", "effect", "res://scripts/ruby_muzzle_flash.gd", "flash")
    item.clips.append(_save_clip("ruby_muzzle", "flash", "原模型近似八帧闪光", duration, false, frames,
        "原MOD rrbMuzzleEff2模型/UV/贴图软件近似渲染，8tick；RGB归一白色、alpha保持。部分原脚本指令未解释，非实机像素复现。", []))
    _manifest.effects.append(item)
    flash.free()

func _export_petal_burst_vfx() -> void:
    var packed: PackedScene = load("res://scenes/units/ruby_petal_burst_vfx.tscn") as PackedScene
    var effect: PetalBurstVFX = packed.instantiate() as PetalBurstVFX
    root.add_child(effect)
    var frames: Array[Dictionary] = []
    var duration: float = effect.duration()
    _reset_bounds()
    for tick: int in _samples(duration, false):
        effect.sample(effect.start_seconds() + float(tick) / FPS)
        frames.append({"draws": _capture(effect, effect)})
    var item: Dictionary = _item("ruby_petal_burst_vfx", "Petal Burst·红螺旋与尾迹", "effect",
        "res://scripts/ruby_petal_burst_vfx.gd", "spiral")
    item.clips.append(_save_clip(item.id, "spiral", "源红螺旋27tick适配", duration, false, frames,
        "rrb431Tornade三张原帧及rrb431Trail软件渲染近似；摆放/缩放按本项目角色适配。未取得散落花瓣原纹理，非完整原演出。", []))
    _manifest.effects.append(item)
    effect.free()

func _export_mod_references(reference_id: String = "ruby_ex_shot", clip_id: String = "ex_shot",
        title: String = "原MOD · 展开镰刀EX射击（同步原帧）",
        description: String = "AttackAndShotEx：20张独立人物源图、35段曝光、130tick。原根锚点对齐全幅画布；同一时间轴逐帧核对四次开火。参考负责时序/持握/后坐，候选保留现成矮身比例与起收姿态，非逐帧临摹；原人物帧未叠枪口特效。") -> void:
    var source_root: String = "res://tools/character_preview/references/" + reference_id + "/"
    var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source_root + "source.json")) as Dictionary
    var destination: String = _output.path_join("references").path_join(reference_id)
    DirAccess.make_dir_recursive_absolute(destination)
    var frames: Array[Dictionary] = []
    for entry: Dictionary in source.sequence:
        var name: String = String(entry.sprite) + ".png"
        if name != name.get_file() or DirAccess.copy_absolute(ProjectSettings.globalize_path(source_root + name), destination.path_join(name)) != OK:
            _fail("Could not copy original MOD frame: " + name)
            return
        frames.append({"tick": entry.start_tick, "holdTicks": entry.ticks,
            "sprite": entry.sprite, "label": entry.get("label", entry.sprite),
            "url": _prefix + "/references/" + reference_id + "/" + name})
    _manifest.references.append({"objectId": "ruby_rose", "clipId": clip_id, "kind": "mod_frames",
        "synchronized": true, "title": title, "fps": source.fps,
        "durationTicks": source.total_ticks, "frames": frames,
        "description": description})

func _sample_hero_action(identity: String, action: String, packed: PackedScene, usage: String,
        origin_override: String = "") -> Dictionary:
    var original: Dictionary = _sample_hero_pose(action, packed)
    var original_bounds: Rect2 = original.bounds
    var original_has_bounds: bool = original.has_bounds
    var directions: Dictionary = {}
    if action in ["sweep", "attack_old", "attack_new", "ex_shot", "rifle_shot"]:
        var variants: Dictionary = {}
        var model_sources: Dictionary = {}
        var debug_variants: Dictionary = {}
        var all_bounds: Rect2 = original_bounds
        for direction: String in ATTACK_DIRECTIONS:
            var posed: Dictionary = _sample_hero_pose(action, packed, ATTACK_DIRECTIONS[direction])
            model_sources[direction] = posed.duplicate()
            model_sources[direction].frames = posed.modelFrames
            debug_variants[direction] = posed.directionDebug
            var direction_bounds: Rect2 = posed.bounds
            all_bounds = all_bounds.merge(direction_bounds)
            var shared: Dictionary = _share_mesh_geometries(posed.frames)
            var variant: Dictionary = {"frames": shared.frames, "bounds": _bounds_array(direction_bounds)}
            if not shared.meshGeometries.is_empty():
                variant["meshGeometries"] = shared.meshGeometries
            variants[direction] = variant
        directions = {"mode": "sampled", "source": "WeaponDirection2D / actual hero and weapon controllers",
            "mirrorWithTarget": action == "sweep", "facingThreshold": 1.0 / 120.0 if action == "sweep" else 0.0,
            "bounds": _bounds_array(all_bounds), "variants": variants}
        directions["continuous"] = DirectionModel.build(model_sources, action == "sweep")
        directions["_continuousSources"] = model_sources
        directions["_debugVariants"] = debug_variants
    _bounds = original_bounds
    _has_bounds = original_has_bounds
    var display_name: String = {"idle": "待机", "move": "移动", "sweep": "横扫", "whirlwind": "旋风斩", "fold_to_rifle": "收镰变枪",
        "attack_old": "普攻·旧版", "attack_new": "普攻·新版（双击）", "ex_shot": "EX射击·展开镰刀四连射",
        "rifle_shot": "步枪连发·收镰枪态三连射", "petal_burst": "花瓣突进·旧版 Petal Burst",
        "petal_burst_flow": "花瓣突进·新版 穿身八连 Petal Burst",
        "petal_dance": "花瓣之舞 Petal Dance",
        "petal_dance_red": "花瓣之舞 · 旋风终结",
        "red_reaper": "红色死神 · Red Reaper 终极演出"}[action]
    var origin: String = "原生Walk完整周期＋英雄正式分件姿势" if action == "move" else "正式英雄step；仅列实际支持的动作"
    if not origin_override.is_empty():
        origin = origin_override
    var clip: Dictionary = _save_clip(identity, action, display_name, original.duration, action in ["idle", "move"],
        original.frames, origin, original.events, directions, original.directionDebug)
    clip["usage"] = usage
    return clip

func _bounds_array(bounds: Rect2) -> Array:
    return [_number(bounds.position.x), _number(bounds.position.y), _number(bounds.end.x), _number(bounds.end.y)]

func _sample_hero_pose(action: String, packed: PackedScene, direction: Vector2 = Vector2.ZERO) -> Dictionary:
    var trial: Node2D = _new_trial(packed)
    var hero: GreatswordHero = trial.get_node("Actors/Hero") as GreatswordHero
    var field: LegionBattlefield = trial.get_node("Battlefield") as LegionBattlefield
    var folding_weapon: FoldWeapon
    var scythe_attack: ScytheAttack
    var scythe_shot: ScytheShot
    var muzzle_flash: MuzzleFlash
    var petal_burst: PetalBurst
    var petal_vfx: PetalBurstVFX
    var direction_component: WeaponDirection2D
    var finisher_socket: ScytheShot
    var finisher_times := PackedFloat32Array()
    var target: TrainingDummy
    var contacts := PackedInt32Array()
    var target_start := Vector2.ZERO
    var ground_shadow: Node2D
    var capture_reference: Node2D = hero
    var duration: float = hero.rig.animation.get_animation(&"Idle").length
    match action:
        "move":
            duration = hero.rig.animation.get_animation(&"Walk").length
            hero.rig.animation.play(&"Walk")
            hero.rig.animation.advance(0.0)
        "sweep":
            direction_component = hero.get("_weapon_direction") as WeaponDirection2D
            duration = hero.rig.animation.get_animation(&"Attack").length
            var toward: Vector2 = Vector2.RIGHT if direction.is_zero_approx() else direction.normalized()
            hero.swing_toward(hero.global_position + toward * 120.0)
            # 正式入口从目标得出方向；原动作对照显式关闭附加方向，再重新求可见姿态。
            hero.attack_direction = direction
            hero._update_sweep_visual()
        "whirlwind":
            duration = GreatswordHero.SPIN_DURATION
            hero.begin_whirlwind()
        "fold_to_rifle":
            folding_weapon = hero.get_node("BoneSweep/Skeleton2D/Sword/Projection/RubyWeaponTransform") as FoldWeapon
            folding_weapon.begin_preview()
            duration = folding_weapon.duration()
        "attack_old", "attack_new":
            scythe_attack = hero.get_node("RubyScytheAttack") as ScytheAttack
            direction_component = scythe_attack.get("_weapon_direction") as WeaponDirection2D
            scythe_attack.attack_direction = direction
            scythe_attack.begin_preview(&"ScytheAttack" if action == "attack_old" else &"ScytheDoubleAttack")
            duration = scythe_attack.duration()
        "ex_shot", "rifle_shot":
            scythe_shot = hero.get_node("RubyScytheShot" if action == "ex_shot" else "RubyRifleShot") as ScytheShot
            direction_component = scythe_shot.get("_weapon_direction") as WeaponDirection2D
            scythe_shot.attack_direction = direction
            muzzle_flash = hero.get_node("MuzzleFlash") as MuzzleFlash
            scythe_shot.begin_preview()
            duration = scythe_shot.duration()
        "petal_burst", "petal_burst_flow", "petal_dance", "petal_dance_red", "red_reaper":
            petal_burst = hero.get_node("RubyPetalBurst") as PetalBurst
            petal_vfx = hero.get_node("PetalBurstVFX") as PetalBurstVFX
            var pose: StringName = {"petal_burst": PetalBurst.CLIP, "petal_burst_flow": PetalBurst.FLOW,
                "petal_dance": PetalBurst.DANCE, "petal_dance_red": PetalBurst.RED_DANCE, "red_reaper": PetalBurst.REAPER}[action]
            petal_burst.begin_preview(pose)
            duration = petal_burst.duration()
            # 位移演示采用固定世界参考，不能用角色自身逆矩阵抵消根位移。
            capture_reference = hero.get_parent() as Node2D
            if petal_burst.is_red_dance():
                finisher_socket = hero.get_node("RubyScytheShot") as ScytheShot
                finisher_times = petal_burst.finisher_shots()
                muzzle_flash = hero.get_node("MuzzleFlash") as MuzzleFlash
            if petal_burst.is_red_dance() or petal_burst.is_reaper() or petal_burst.is_flow():
                contacts = petal_burst.contact_ticks()
                target = preload("res://scenes/units/training_dummy.tscn").instantiate() as TrainingDummy
                capture_reference.add_child(target)
                _disable_automatic(target)
                var spacing := 134.0 if petal_burst.is_reaper() else 104.0
                if petal_burst.is_flow():
                    spacing = petal_burst.crossing_distance()
                target.position = hero.position + Vector2(spacing, 0)
                target_start = target.position
                if petal_burst.is_flow():
                    ground_shadow = target.visual.get_node("Shadow") as Node2D
                target.face_toward(hero.position)
    var frames: Array[Dictionary] = []
    var depth_frames: Array = []
    var model_frames: Array[Dictionary] = []
    var direction_debug: Dictionary = {}
    _reset_bounds()
    for sample: int in _samples(duration, action in ["idle", "move"]):
        if action == "move":
            # A looping clip needs one complete Walk cycle, even when game speed scales the clock.
            hero.rig.animation.seek(minf(sample * DT, duration - 0.00001), true)
            hero.bone_sweep.pose_locomotion(false, hero.source_body.transform, hero.source_head.transform)
        elif sample > 0:
            hero.step(Vector2.ZERO, DT, field)
        if folding_weapon != null:
            folding_weapon.sample(minf(sample * DT, duration))
        if scythe_attack != null:
            scythe_attack.sample(minf(sample * DT, duration))
        if scythe_shot != null:
            var time: float = minf(sample * DT, duration)
            scythe_shot.sample(time)
            muzzle_flash.sample(time, scythe_shot.shot_times(), scythe_shot.muzzle_transform())
        if petal_burst != null:
            var time: float = minf(sample * DT, duration)
            petal_burst.sample(time)
            if finisher_socket != null:
                muzzle_flash.sample(time, finisher_times, finisher_socket.muzzle_transform())
            if target != null:
                if sample > 0:
                    target.step_visual(DT)
                if sample in contacts:
                    var source := target.position + Vector2.LEFT if petal_burst.is_flow() else hero.position
                    target.receive_hit(0.0, source)
                if petal_burst.is_flow():
                    var flight := clampf(float(sample - contacts[-1]) / 42.0, 0.0, 1.0)
                    target.position = target_start + Vector2.RIGHT * 248.0 * flight
                    target.visual.position.y = -4.0 * 96.0 * flight * (1.0 - flight)
                    # Keep Visual/Shadow bound to the original AnimationPlayer tracks.
                    ground_shadow.global_position.y = target.global_position.y
            petal_vfx.sample(time, petal_burst if action != "petal_burst" else null)
        _capture_model = not direction.is_zero_approx()
        if _capture_model and direction_component != null:
            _check_continuous_space(direction_component, action)
        frames.append({"draws": _capture(hero, capture_reference, true, target)})
        model_frames.append({"draws": _model_draws.duplicate()} if _capture_model else frames[-1])
        _capture_model = false
        depth_frames.append(_capture_depths.duplicate())
        _append_direction_debug(direction_debug, direction_component, capture_reference)
    var events: Array[Dictionary] = []
    if scythe_shot != null:
        for time: float in scythe_shot.shot_times():
            # PackedFloat32时刻会略早于49/60等边界；标记回到实际采样tick。
            events.append({"name": "开火", "time": roundf(time * FPS) / FPS})
    if petal_burst != null:
        for event: Dictionary in petal_burst.event_times():
            events.append({"name": event.name, "time": roundf(float(event.time) * FPS) / FPS})
    var result: Dictionary = {"frames": frames, "bounds": _bounds, "has_bounds": _has_bounds,
        "duration": duration, "events": events, "drawDepths": depth_frames, "modelFrames": model_frames,
        "directionDebug": direction_debug}
    if action == "sweep":
        result["dynamicMeshRules"] = [_trail_direction_rule(hero)]
    trial.free()
    return result

func _append_direction_debug(sequence: Dictionary, component: WeaponDirection2D, reference: Node2D) -> void:
    if component == null:
        return
    var snapshot: Dictionary = component.debug_snapshot(reference)
    if snapshot.is_empty():
        return
    if sequence.is_empty():
        sequence["binding"] = snapshot.binding
        sequence["frames"] = []
    elif sequence.binding != snapshot.binding:
        _fail("同一动作的方向绑定配置在采样中变化")
        return
    sequence.frames.append(snapshot.frame)

func _build_direction_debug(source: Dictionary, directions: Dictionary) -> Dictionary:
    var source_error: String = _validate_debug_frames(source.get("frames", []))
    if not source_error.is_empty():
        return {"error": source_error}
    var result: Dictionary = {"version": 1, "binding": source.binding, "frames": source.frames}
    if directions.get("mode", "") != "sampled":
        return result
    var variants: Dictionary = directions.get("_debugVariants", {})
    var frame_count: int = source.frames.size()
    for key: String in ATTACK_DIRECTIONS:
        if not variants.has(key) or variants[key].get("frames", []).size() != frame_count:
            return {"error": "方向锚点缺少同帧基准：" + key}
        var error: String = _validate_debug_frames(variants[key].frames)
        if not error.is_empty():
            return {"error": key + " " + error}
        if variants[key].get("binding") != variants.right.get("binding"):
            return {"error": "八向锚点绑定配置不一致：" + key}
    # native源动作尚未apply前，helper可能尚未读入scene的stance配置；实际RIGHT采样为准。
    result.binding = variants.right.binding
    var frames: Array[Dictionary] = []
    for index: int in frame_count:
        var frame: Dictionary = {}
        for point: String in DIRECTION_DEBUG_POINTS:
            var samples: Array = []
            for key: String in DirectionModel.KEYS:
                samples.append(variants[key].frames[index][point])
            frame[point] = DirectionModel.fit_array(samples)
        frames.append(frame)
    var continuous: Dictionary = {"version": 1, "basis": "cos-sin-sin2",
        "mirrorWithTarget": bool(directions.get("mirrorWithTarget", false)),
        "facingThreshold": float(directions.get("facingThreshold", 0.0)), "frames": frames}
    for key: String in ATTACK_DIRECTIONS:
        var heading: Vector2 = ATTACK_DIRECTIONS[key].normalized()
        var facing: int = -1 if continuous.mirrorWithTarget and heading.x < -continuous.facingThreshold else 1
        for index: int in frame_count:
            var predicted: Dictionary = _evaluate_direction_debug(continuous, index, heading.angle(), facing)
            var error: float = _direction_debug_error(variants[key].frames[index], predicted)
            if error > DirectionModel.TOLERANCE:
                return {"error": "连续锚点与正式采样不符 %s 帧%d：%f" % [key, index, error]}
    result["continuous"] = continuous
    return result

func _validate_debug_frames(frames: Array) -> String:
    if frames.is_empty():
        return "方向锚点源帧为空"
    for frame: Dictionary in frames:
        for point: String in DIRECTION_DEBUG_POINTS:
            var coordinates: Array = frame.get(point, [])
            if coordinates.size() != 2 or not is_finite(float(coordinates[0])) or not is_finite(float(coordinates[1])):
                return "方向锚点缺少有效坐标：" + point
    return ""

func _evaluate_direction_debug(model: Dictionary, index: int, radians: float, facing: int) -> Dictionary:
    var angle: float = PI - radians if model.mirrorWithTarget and facing < 0 else radians
    var result: Dictionary = {}
    for point: String in DIRECTION_DEBUG_POINTS:
        var coordinates: Array = DirectionModel.evaluate_array(model.frames[index][point], angle)
        if model.mirrorWithTarget and facing < 0:
            coordinates[0] = -coordinates[0]
        result[point] = coordinates
    return result

func _direction_debug_error(actual: Dictionary, predicted: Dictionary) -> float:
    var error: float = 0.0
    for point: String in DIRECTION_DEBUG_POINTS:
        var a: Array = actual[point]
        var b: Array = predicted[point]
        error = maxf(error, Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])))
    return error

func _check_continuous_space(component: WeaponDirection2D, label: String) -> void:
    if component == null or not component.uses_uniform_direction_space():
        if not _continuous_space_failures.has(label):
            _continuous_space_failures[label] = true
            _fail("连续方向模型v1要求实际武器父级和稳定角色坐标为非零等比正交基，当前不支持此源空间：" + label)

func _trail_direction_rule(hero: GreatswordHero) -> Dictionary:
    var trail: GreatswordTrail = hero.blade_trail
    if not trail.transform.is_equal_approx(Transform2D.IDENTITY) or not trail.rear.transform.is_equal_approx(Transform2D.IDENTITY) or not trail.front.transform.is_equal_approx(Transform2D.IDENTITY):
        _fail("连续刀光模型v1要求源Trail/Rear/Front使用当前identity局部坐标，不能悄悄在另一坐标系比较阈值")
    return {"cutoff": GreatswordTrail.SPLIT_DEPTH,
        "rear": {"template": _trail_mesh_template(trail.rear, hero), "depth": trail.rear.z_index},
        "front": {"template": _trail_mesh_template(trail.front, hero), "depth": trail.front.z_index}}

func _trail_mesh_template(mesh: MeshInstance2D, reference: Node2D) -> Dictionary:
    var color: Color = mesh.self_modulate
    var current: Node = mesh
    while current != reference.get_parent():
        if current is CanvasItem:
            color *= (current as CanvasItem).modulate
        current = current.get_parent()
    return {"type": "mesh", "texture": _texture(mesh.texture),
        "transform": _transform(reference.global_transform.affine_inverse() * mesh.global_transform),
        "color": _color(color), "node": String(reference.name) + "/" + String(reference.get_path_to(mesh)), "layer": "effect"}

func _export_combo(action: String) -> void:
    var trial: Node2D = _new_trial()
    var hero: GreatswordHero = trial.get_node("Actors/Hero") as GreatswordHero
    var actors: Node2D = trial.get_node("Actors") as Node2D
    var duration: float = hero.rig.animation.get_animation(&"Attack").length if action == "sweep" else GreatswordHero.SPIN_DURATION
    duration += 0.32
    if action == "sweep":
        hero.swing_toward(hero.position + Vector2.RIGHT * 120.0)
    else:
        hero.begin_whirlwind()
        trial.call("_queue_whirlwind")
    var frames: Array[Dictionary] = []
    var trail_frames: Array[Dictionary] = []
    var events: Array[Dictionary] = []
    var trail_bounds: Rect2
    var trail_has_bounds: bool = false
    var previous_hits: int = 0
    _reset_bounds()
    for sample: int in _samples(duration, false):
        if sample > 0:
            trial.call("_physics_process", DT)
        var hit_count: int = int(trial.get("last_hits"))
        if hit_count > previous_hits:
            events.append({"time": sample * DT, "name": "实际命中 %d（累计）" % hit_count})
            previous_hits = hit_count
        frames.append({"draws": _capture(actors, hero)})
        var saved_bounds: Rect2 = _bounds
        var saved_has_bounds: bool = _has_bounds
        _bounds = trail_bounds
        _has_bounds = trail_has_bounds
        trail_frames.append({"draws": _capture(hero.blade_trail, hero)})
        trail_bounds = _bounds
        trail_has_bounds = _has_bounds
        _bounds = saved_bounds
        _has_bounds = saved_has_bounds
    var title: String = "横扫" if action == "sweep" else "旋风斩"
    var combo: Dictionary = _item("hero_" + action, title + "＋刀光＋假人命中", "combo", "res://scenes/greatsword_trial.tscn", action)
    combo.clips.append(_save_clip(combo.id, action, title + "完整试斩", duration, false, frames,
        "正式训练场命中队列、项目新作reactions/Hit受击与稻草命中特效；原分件关节曲线。", events))
    combo["result"] = {"hits": previous_hits, "damage": trial.get("last_damage"), "targets": trial._targets.size()}
    _manifest.combos.append(combo)
    _bounds = trail_bounds
    _has_bounds = trail_has_bounds
    var trail: Dictionary = _item("steel_trail_" + action, title + "钢刃轨迹", "effect", "res://scripts/greatsword_trail.gd", action)
    trail.clips.append(_save_clip(trail.id, action, title + "实际网格刀光", duration, false,
        trail_frames, "GreatswordTrail真实ArrayMesh / steel_streak纹理 / 顶点透明度", []))
    _manifest.effects.append(trail)
    trial.free()

func _disable_automatic(node: Node) -> void:
    node.set_process(false)
    node.set_physics_process(false)
    node.set_process_input(false)
    node.set_process_unhandled_input(false)
    if node is AnimationPlayer:
        (node as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
        (node as AnimationPlayer).callback_mode_method = AnimationMixer.ANIMATION_CALLBACK_MODE_METHOD_IMMEDIATE
    for child: Node in node.get_children():
        _disable_automatic(child)

func _item(identity: String, title: String, kind: String, source: String, default_clip: String) -> Dictionary:
    return {"id": identity, "name": title, "kind": kind, "source": source, "defaultClip": default_clip, "clips": []}

func _samples(duration: float, loop: bool) -> Array[int]:
    return range(maxi(1, ceili(duration * FPS)) + (0 if loop else 1))

func _animation_events(animation: Animation) -> Array[Dictionary]:
    var events: Array[Dictionary] = []
    for track: int in animation.get_track_count():
        if animation.track_get_type(track) != Animation.TYPE_METHOD:
            continue
        for key: int in animation.track_get_key_count(track):
            var value: Dictionary = animation.track_get_key_value(track, key)
            var arguments: Array = value.get("args", [])
            events.append({"time": animation.track_get_key_time(track, key),
                "name": str(arguments[0]) if not arguments.is_empty() else str(value.get("method", "event"))})
    return events

func _reset_bounds() -> void:
    _bounds = Rect2()
    _has_bounds = false

func _capture(node: Node2D, reference: Node2D, include_outfit: bool = false, target: TrainingDummy = null) -> Array[Dictionary]:
    var draws: Array[Dictionary] = []
    _draw_order = 0
    _outfit_targets.clear()
    _outfit_normal_layers.clear()
    if include_outfit:
        _prepare_outfit_targets(node)
    _collect(node, reference.global_transform.affine_inverse(), 0, Color.WHITE, draws, String(node.name))
    if target != null:
        _outfit_targets.clear()
        _outfit_normal_layers.clear()
        _collect(target, reference.global_transform.affine_inverse(), 0, Color.WHITE, draws, String(target.name))
    draws.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
        return left._order < right._order if left._z == right._z else left._z < right._z)
    _capture_depths.clear()
    _model_draws.clear()
    for draw: Dictionary in draws:
        _capture_depths.append(int(draw._z))
        draw.erase("_z")
        draw.erase("_order")
        if _capture_model:
            var model: Dictionary = draw.duplicate()
            model["transform"] = model.get("_rawTransform", model.transform)
            if model.has("_rawVertices"):
                model["vertices"] = model._rawVertices
            model.erase("_rawTransform")
            model.erase("_rawVertices")
            _model_draws.append(model)
        draw.erase("_rawTransform")
        draw.erase("_rawVertices")
    return draws

func _collect(node: Node, inverse: Transform2D, parent_z: int, inherited_color: Color,
        draws: Array[Dictionary], path: String) -> void:
    var effective_z: int = parent_z
    var inherited: Color = inherited_color
    if node is CanvasItem:
        var item: CanvasItem = node as CanvasItem
        if not item.visible:
            return
        inherited *= item.modulate
        effective_z = item.z_index + (parent_z if item.z_as_relative else 0)
        var color: Color = inherited * item.self_modulate
        var draw: Dictionary = {}
        if item is Sprite2D:
            draw = _sprite(item as Sprite2D)
        elif item is Polygon2D:
            draw = _polygon(item as Polygon2D)
        elif item is MeshInstance2D:
            draw = _mesh(item as MeshInstance2D)
        if not draw.is_empty():
            var transform: Transform2D = inverse * item.get_global_transform()
            draw["transform"] = _transform(transform)
            if _capture_model:
                draw["_rawTransform"] = _raw_transform(transform)
            var paint: Color = color * (draw.get("_paint", Color.WHITE) as Color)
            draw["color"] = _color(paint)
            draw.erase("_paint")
            draw["node"] = path
            if "/Skeleton2D/Sword/" in path:
                draw["equipmentRole"] = "weapon"
            draw["layer"] = "effect" if "BladeTrail" in path or "/Impact" in path or path == "Impact" or path.begins_with("MuzzleFlash/") or "/MuzzleFlash/" in path or path.begins_with("PetalBurstVFX/") or "/PetalBurstVFX/" in path else "character"
            var node_id: int = item.get_instance_id()
            if _outfit_targets.has(node_id):
                draw["outfitSlot"] = _outfit_targets[node_id]
            elif _outfit_normal_layers.has(node_id):
                draw["outfitSlot"] = _outfit_normal_layers[node_id]
            draw["_z"] = effective_z
            draw["_order"] = _draw_order
            _draw_order += 1
            if paint.a > 0.0001:
                _include_bounds(draw, transform)
                draws.append(draw)
        # Empty attachment sprites still carry the real animated transform and order.
        # Use the clean source equipment's own color rather than the new skin's dye.
        var target_id: int = item.get_instance_id()
        if _outfit_targets.has(target_id):
            var slot: String = _outfit_targets[target_id]
            if _outfit_templates.has(slot):
                var replacement: Dictionary = _outfit_templates[slot].duplicate(true)
                var source_paint: Color = replacement.get("_paint", Color.WHITE) as Color
                var old_paint: Color = inherited_color * source_paint
                old_paint.a *= item.modulate.a * item.self_modulate.a
                replacement.erase("_paint")
                var target_transform: Transform2D = inverse * item.get_global_transform()
                replacement["transform"] = _transform(target_transform)
                if _capture_model:
                    replacement["_rawTransform"] = _raw_transform(target_transform)
                replacement["color"] = _color(old_paint)
                replacement["node"] = path
                replacement["layer"] = "character"
                replacement["outfitSlot"] = slot
                replacement["outfitOld"] = true
                replacement["_z"] = effective_z
                replacement["_order"] = _draw_order
                _draw_order += 1
                if old_paint.a > 0.0001:
                    _include_bounds(replacement, target_transform)
                    draws.append(replacement)
    var children: Array[Node] = node.get_children()
    if node is Node2D and (node as Node2D).y_sort_enabled:
        children.sort_custom(func(left: Node, right: Node) -> bool:
            var left_y: float = (left as Node2D).position.y if left is Node2D else 0.0
            var right_y: float = (right as Node2D).position.y if right is Node2D else 0.0
            return left_y < right_y)
    for child: Node in children:
        _collect(child, inverse, effective_z, inherited, draws, path + "/" + String(child.name))

func _outfit_options(paths: Dictionary[String, String]) -> Array[Dictionary]:
    _load_outfit_templates()
    var options: Array[Dictionary] = []
    for slot: String in paths:
        if _outfit_templates.has(slot):
            options.append({"id": slot, "label": OUTFIT_LABELS[slot],
                "sourceLabel": _outfit_templates[slot].sourceLabel})
    return options

func _load_outfit_templates() -> void:
    if not _outfit_templates.is_empty():
        return
    var stats: TroopStats = load("res://data/shield_guard.tres") as TroopStats
    if stats == null or stats.visual_scene == null:
        _fail("Missing shield guard scene for the original-equipment preview.")
        return
    var source: LegionSoldier = stats.visual_scene.instantiate() as LegionSoldier
    root.add_child(source)
    _disable_automatic(source)
    var regiment := LegionRegiment.new()
    regiment.stats = stats
    regiment.initial_count = 1
    source.initialize(regiment, Vector2.ZERO, 0)
    var part_names: Dictionary[String, String] = {
        "helmet": "头盔", "clothes": "胸甲", "shield": "盾牌", "weapon": "单手剑",
    }
    for slot: String in OUTFIT_SOURCE_PATHS:
        var sprite: Sprite2D = source.get_node_or_null(OUTFIT_SOURCE_PATHS[slot]) as Sprite2D
        if sprite == null or sprite.texture == null:
            _fail("Missing source equipment sprite: " + OUTFIT_SOURCE_PATHS[slot])
            continue
        var template: Dictionary = _sprite(sprite)
        template["_paint"] = sprite.modulate * sprite.self_modulate
        template["sourceLabel"] = stats.title + "·" + part_names[slot]
        _outfit_templates[slot] = template
    source.free()

func _prepare_outfit_targets(actor: Node2D) -> void:
    var paths: Dictionary[String, String] = OUTFIT_DUMMY_PATHS if actor is TrainingDummy else OUTFIT_HERO_PATHS
    for slot: String in paths:
        var target: Sprite2D = actor.get_node_or_null(paths[slot]) as Sprite2D
        if target == null:
            _fail("Missing original-equipment attachment: " + paths[slot])
        else:
            _outfit_targets[target.get_instance_id()] = slot
    if actor is GreatswordHero:
        var normal_paths: Dictionary[String, String] = {
            "helmet": "BoneSweep/Skeleton2D/Hips/Chest/Head/Hair",
            "clothes": "BoneSweep/Skeleton2D/Hips/Chest/Cape/Mantle",
        }
        for slot: String in normal_paths:
            var normal: CanvasItem = actor.get_node_or_null(normal_paths[slot]) as CanvasItem
            if normal != null:
                _outfit_normal_layers[normal.get_instance_id()] = slot

func _sprite(sprite: Sprite2D) -> Dictionary:
    if sprite.texture == null:
        return {}
    var texture: String = _texture(sprite.texture)
    var width: float = float(sprite.texture.get_width()) / sprite.hframes
    var height: float = float(sprite.texture.get_height()) / sprite.vframes
    var source: Rect2 = Rect2(Vector2(sprite.frame_coords.x * width, sprite.frame_coords.y * height), Vector2(width, height))
    if sprite.region_enabled:
        source = sprite.region_rect
    var destination: Rect2 = sprite.get_rect()
    return {"type": "sprite", "texture": texture, "sourceRect": _rect(source),
        "destRect": _rect(destination), "flipH": sprite.flip_h, "flipV": sprite.flip_v}

func _polygon(polygon: Polygon2D) -> Dictionary:
    if polygon.polygon.size() < 3:
        return {}
    if polygon.get_bone_count() > 0 or polygon.invert_enabled or polygon.internal_vertex_count > 0 or not polygon.polygons.is_empty():
        var warning: String = "未导出的蒙皮/反转/复合Polygon2D: " + str(polygon.get_path())
        if warning not in _warnings:
            _warnings.append(warning)
        return {}
    var vertices: PackedVector2Array = polygon.polygon.duplicate()
    for index: int in vertices.size():
        vertices[index] += polygon.offset
    var indices: PackedInt32Array = Geometry2D.triangulate_polygon(vertices)
    if indices.is_empty():
        _fail("Polygon2D三角化失败: " + str(polygon.get_path()))
        return {}
    if polygon.texture == null:
        return {"type": "polygon", "vertices": _vectors(vertices),
            "indices": Array(indices), "_paint": polygon.color}
    # UV为原Texture2D像素坐标；按Godot的贴图矩阵变为网页已有mesh归一化UV。
    var texture_size: Vector2 = polygon.texture.get_size()
    var texture_transform: Transform2D = Transform2D(polygon.texture_rotation, polygon.texture_offset).scaled(polygon.texture_scale)
    var source_uvs: PackedVector2Array = polygon.uv if polygon.uv.size() == vertices.size() else vertices
    var normalized_uvs: PackedVector2Array = PackedVector2Array()
    var colors: Array[float] = []
    var paint: Color = polygon.color
    var per_vertex_color: bool = polygon.vertex_colors.size() == vertices.size()
    if per_vertex_color:
        paint = Color.WHITE
    for index: int in vertices.size():
        normalized_uvs.append((texture_transform * source_uvs[index]) / texture_size)
        colors.append_array(_color(polygon.vertex_colors[index] if per_vertex_color else Color.WHITE))
    return {"type": "mesh", "texture": _texture(polygon.texture), "vertices": _vectors(vertices),
        "uvs": _vectors(normalized_uvs), "indices": Array(indices), "colors": colors, "_paint": paint}

func _mesh(node: MeshInstance2D) -> Dictionary:
    if node.mesh == null or node.mesh.get_surface_count() == 0:
        return {}
    var vertices: Array[float] = []
    var raw_vertices: Array[float] = []
    var uvs: Array[float] = []
    var colors: Array[float] = []
    var indices: Array[int] = []
    for surface: int in node.mesh.get_surface_count():
        if node.mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
            _warnings.append("未导出的非三角Mesh: " + str(node.get_path()))
            continue
        var arrays: Array = node.mesh.surface_get_arrays(surface)
        var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var base: int = vertices.size() / 2
        for vertex: Vector3 in source_vertices:
            vertices.append(_number(vertex.x))
            vertices.append(_number(vertex.y))
            if _capture_model:
                raw_vertices.append_array([float(vertex.x), float(vertex.y)])
        var source_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
        for uv: Vector2 in source_uv:
            uvs.append(_number(uv.x))
            uvs.append(_number(uv.y))
        var source_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
        for index: int in source_vertices.size():
            colors.append_array(_color(source_colors[index] if index < source_colors.size() else Color.WHITE))
        var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
        if source_indices.is_empty():
            for index: int in source_vertices.size():
                indices.append(base + index)
        else:
            for index: int in source_indices:
                indices.append(base + index)
    if vertices.is_empty():
        return {}
    var result: Dictionary = {"type": "mesh", "texture": _texture(node.texture) if node.texture != null else "",
        "vertices": vertices, "uvs": uvs, "indices": indices, "colors": colors}
    if _capture_model:
        result["_rawVertices"] = raw_vertices
    return result

func _texture(texture: Texture2D) -> String:
    var instance: int = texture.get_instance_id()
    if _texture_ids.has(instance):
        return _texture_ids[instance]
    var pixels: Image = texture.get_image()
    if pixels == null or pixels.is_empty():
        _fail("Texture cannot be read: " + texture.resource_path)
        return ""
    pixels.convert(Image.FORMAT_RGBA8)
    var hash_context: HashingContext = HashingContext.new()
    hash_context.start(HashingContext.HASH_SHA256)
    hash_context.update(pixels.get_data())
    var digest: String = "%dx%d_%s" % [pixels.get_width(), pixels.get_height(), hash_context.finish().hex_encode()]
    if _image_ids.has(digest):
        _texture_ids[instance] = _image_ids[digest]
        return _image_ids[digest]
    var identity: String = "tex_" + digest.substr(digest.find("_") + 1, 20)
    var file_name: String = identity + ".png"
    if pixels.save_png(_output.path_join("textures").path_join(file_name)) != OK:
        _fail("Failed to save texture: " + file_name)
    _manifest.textures[identity] = {"url": _prefix + "/textures/" + file_name,
        "width": pixels.get_width(), "height": pixels.get_height(), "source": texture.resource_path}
    _texture_ids[instance] = identity
    _image_ids[digest] = identity
    return identity

func _include_bounds(draw: Dictionary, transform: Transform2D) -> void:
    var points: Array[Vector2] = []
    if draw.type == "sprite":
        var rectangle: Array = draw.destRect
        var position: Vector2 = Vector2(rectangle[0], rectangle[1])
        var size: Vector2 = Vector2(rectangle[2], rectangle[3])
        points = [position, position + size, position + Vector2(size.x, 0), position + Vector2(0, size.y)]
    else:
        var vertices: Array = draw.vertices
        for index: int in range(0, vertices.size(), 2):
            points.append(Vector2(vertices[index], vertices[index + 1]))
    for point: Vector2 in points:
        var actual: Vector2 = transform * point
        if _has_bounds:
            _bounds = _bounds.expand(actual)
        else:
            _bounds = Rect2(actual, Vector2.ZERO)
            _has_bounds = true

func _save_clip(identity: String, clip_id: String, title: String, duration: float, loop: bool,
        frames: Array[Dictionary], origin: String, events: Array[Dictionary], attack_directions: Dictionary = {},
        direction_debug: Dictionary = {}) -> Dictionary:
    var directory: String = _output.path_join("clips").path_join(identity)
    DirAccess.make_dir_recursive_absolute(directory)
    var file_name: String = clip_id.validate_filename() + ".json"
    var bounds: Array = [_number(_bounds.position.x), _number(_bounds.position.y),
        _number(_bounds.end.x), _number(_bounds.end.y)] if _has_bounds else [-50.0, -90.0, 50.0, 10.0]
    var shared: Dictionary = _share_mesh_geometries(frames)
    var data: Dictionary = {"id": clip_id, "duration": duration, "fps": FPS, "loop": loop,
        "bounds": bounds, "events": events, "frames": shared.frames}
    if not direction_debug.is_empty():
        var debug_data: Dictionary = _build_direction_debug(direction_debug, attack_directions)
        if debug_data.has("error"):
            _fail("方向锚点导出失败 %s/%s：%s" % [identity, clip_id, debug_data.error])
        elif debug_data.frames.size() != frames.size():
            _fail("方向锚点源帧数不符 %s/%s" % [identity, clip_id])
        else:
            data["directionDebug"] = debug_data
    attack_directions.erase("_debugVariants")
    if not attack_directions.is_empty():
        if attack_directions.get("mode") == "sampled":
            var mirror_with_target: bool = bool(attack_directions.get("mirrorWithTarget", false))
            var model: Dictionary = attack_directions.get("continuous", {})
            if model.is_empty():
                model = DirectionModel.build(attack_directions.variants, mirror_with_target)
            if model.has("error"):
                _fail("连续方向导出失败 %s/%s：%s" % [identity, clip_id, model.error])
            else:
                model["facingThreshold"] = float(attack_directions.get("facingThreshold", 0.0))
                var model_sources: Dictionary = attack_directions.get("_continuousSources", attack_directions.variants)
                var right_frames: Array = DirectionModel.expand_frames(model_sources.right)
                for direction: String in ATTACK_DIRECTIONS:
                    var vector: Vector2 = ATTACK_DIRECTIONS[direction].normalized()
                    var facing: int = -1 if mirror_with_target and vector.x < -float(model.facingThreshold) else 1
                    var actual_frames: Array = DirectionModel.expand_frames(model_sources[direction])
                    for frame_index: int in right_frames.size():
                        var predicted: Dictionary = DirectionModel.evaluate_frame(right_frames[frame_index], model, frame_index, vector.angle(), facing)
                        var error: float = DirectionModel.compare_frames(actual_frames[frame_index], predicted)
                        if error > DirectionModel.TOLERANCE:
                            _fail("连续方向与正式采样不符 %s/%s %s 帧%d：%f" % [identity, clip_id, direction, frame_index, error])
                            break
                attack_directions["continuous"] = model
            attack_directions.erase("_continuousSources")
        data["attackDirections"] = attack_directions
    if not shared.meshGeometries.is_empty():
        data["meshGeometries"] = shared.meshGeometries
    _write_json(directory.path_join(file_name), data)
    _clip_count += 1
    _frame_count += frames.size()
    return {"id": clip_id, "name": title, "url": _prefix + "/clips/" + identity + "/" + file_name.uri_encode(),
        "duration": duration, "fps": FPS, "frameCount": frames.size(), "loop": loop,
        "origin": origin, "events": events}

func _share_mesh_geometries(frames: Array[Dictionary]) -> Dictionary:
    var geometries: Dictionary = {}
    var identities: Dictionary[String, String] = {}
    var packed_frames: Array[Dictionary] = []
    for frame: Dictionary in frames:
        var packed: Dictionary = frame.duplicate()
        var draws: Array[Dictionary] = []
        for draw: Dictionary in frame.draws:
            var reference: Dictionary = draw.duplicate()
            if draw.get("type", "") == "mesh":
                var geometry: Dictionary = {}
                for field: String in MESH_GEOMETRY_FIELDS:
                    if draw.has(field):
                        geometry[field] = draw[field]
                        reference.erase(field)
                # All numeric arrays participate: AA colors and UVs cannot be merged by position alone.
                var digest: String = JSON.stringify(geometry).sha256_text()
                if not identities.has(digest):
                    var identity: String = "g" + str(geometries.size())
                    identities[digest] = identity
                    geometries[identity] = geometry
                elif geometries[identities[digest]] != geometry:
                    _fail("Mesh geometry digest collision")
                reference["geometryId"] = identities[digest]
            draws.append(reference)
        packed["draws"] = draws
        packed_frames.append(packed)
    return {"frames": packed_frames, "meshGeometries": geometries}

func _write_json(path: String, data: Dictionary) -> void:
    var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
    if file == null:
        _fail("Cannot write " + path)
        return
    file.store_string(JSON.stringify(data))
    file.close()

func _fail(message: String) -> void:
    _failed = true
    push_error(message)
    _warnings.append(message)

func _number(value: float) -> float:
    return snappedf(value, 0.00001)

func _transform(value: Transform2D) -> Array[float]:
    return [_number(value.x.x), _number(value.x.y), _number(value.y.x), _number(value.y.y), _number(value.origin.x), _number(value.origin.y)]

func _raw_transform(value: Transform2D) -> Array[float]:
    return [value.x.x, value.x.y, value.y.x, value.y.y, value.origin.x, value.origin.y]

func _color(value: Color) -> Array[float]:
    return [_number(value.r), _number(value.g), _number(value.b), _number(value.a)]

func _rect(value: Rect2) -> Array[float]:
    return [_number(value.position.x), _number(value.position.y), _number(value.size.x), _number(value.size.y)]

func _vectors(value: PackedVector2Array) -> Array[float]:
    var result: Array[float] = []
    for point: Vector2 in value:
        result.append(_number(point.x))
        result.append(_number(point.y))
    return result
