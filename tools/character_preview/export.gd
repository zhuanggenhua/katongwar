extends SceneTree
## Rebuildable browser data. All poses are evaluated by the formal project's objects.

const FPS: int = 60
const DT: float = 1.0 / FPS
const TRIAL: PackedScene = preload("res://scenes/greatsword_trial.tscn")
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

var _output: String = ""
var _prefix: String = "/data"
var _fingerprint: String = ""
var _manifest: Dictionary = {}
var _texture_ids: Dictionary[int, String] = {}
var _image_ids: Dictionary[String, String] = {}
var _warnings: Array[String] = []
var _draw_order: int = 0
var _bounds: Rect2
var _has_bounds: bool = false
var _clip_count: int = 0
var _frame_count: int = 0
var _failed: bool = false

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
        _reset_bounds()
        for frame_index: int in _samples(duration, loop):
            player.seek(minf(frame_index * DT, maxf(duration - 0.00001, 0.0)), true)
            frames.append({"draws": _capture(actor, actor)})
        item.clips.append(_save_clip(identity, String(clip_name), str(LABELS.get(String(clip_name), clip_name)),
            duration, loop, frames, "原资源动画（可预览；玩法是否使用见来源）", _animation_events(native_clip)))
    if actor is TrainingDummy:
        _export_dummy_impact(actor as TrainingDummy)
    _classify_character_clips(actor, item)
    _manifest.characters.append(item)
    actor.free()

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

func _new_trial() -> Node2D:
    var trial: Node2D = TRIAL.instantiate() as Node2D
    root.add_child(trial)
    _disable_automatic(trial)
    return trial

func _export_hero() -> void:
    var hero_item: Dictionary = _item("greatsword_hero", "大剑英雄", "character", "res://scenes/greatsword_trial.tscn:Actors/Hero", "idle")
    hero_item["driver"] = "实际 GreatswordHero.step＋Skeleton2D/Bone2D＋ArrayMesh刀光"
    for action: String in ["idle", "move", "sweep", "whirlwind"]:
        var trial: Node2D = _new_trial()
        var hero: GreatswordHero = trial.get_node("Actors/Hero") as GreatswordHero
        var field: LegionBattlefield = trial.get_node("Battlefield") as LegionBattlefield
        var duration: float = hero.rig.animation.get_animation(&"Idle").length
        match action:
            "move": duration = hero.rig.animation.get_animation(&"Walk").length
            "sweep":
                duration = hero.rig.animation.get_animation(&"Attack").length
                hero.swing_toward(hero.position + Vector2.RIGHT * 120.0)
            "whirlwind":
                duration = GreatswordHero.SPIN_DURATION
                hero.begin_whirlwind()
        var frames: Array[Dictionary] = []
        _reset_bounds()
        for sample: int in _samples(duration, action in ["idle", "move"]):
            if sample > 0:
                # Actual locomotion receives terrain and its real movement clock.
                hero.step(Vector2.RIGHT if action == "move" else Vector2.ZERO, DT, field)
            frames.append({"draws": _capture(hero, hero)})
        var display_name: String = {"idle": "待机", "move": "移动", "sweep": "横扫", "whirlwind": "旋风斩"}[action]
        var hero_clip: Dictionary = _save_clip("greatsword_hero", action, display_name, duration, action in ["idle", "move"],
            frames, "正式英雄step；仅列实际支持的动作", [])
        hero_clip["usage"] = "game"
        hero_item.clips.append(hero_clip)
        trial.free()
    _manifest.characters.append(hero_item)
    for action: String in ["sweep", "whirlwind"]:
        _export_combo(action)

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

func _capture(node: Node2D, reference: Node2D) -> Array[Dictionary]:
    var draws: Array[Dictionary] = []
    _draw_order = 0
    _collect(node, reference.global_transform.affine_inverse(), 0, Color.WHITE, draws, String(node.name))
    draws.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
        return left._order < right._order if left._z == right._z else left._z < right._z)
    for draw: Dictionary in draws:
        draw.erase("_z")
        draw.erase("_order")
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
            var paint: Color = color * (draw.get("_paint", Color.WHITE) as Color)
            draw["color"] = _color(paint)
            draw.erase("_paint")
            draw["node"] = path
            draw["layer"] = "effect" if "BladeTrail" in path or "/Impact" in path or path == "Impact" else "character"
            draw["_z"] = effective_z
            draw["_order"] = _draw_order
            _draw_order += 1
            if paint.a > 0.0001:
                _include_bounds(draw, transform)
                draws.append(draw)
    var children: Array[Node] = node.get_children()
    if node is Node2D and (node as Node2D).y_sort_enabled:
        children.sort_custom(func(left: Node, right: Node) -> bool:
            var left_y: float = (left as Node2D).position.y if left is Node2D else 0.0
            var right_y: float = (right as Node2D).position.y if right is Node2D else 0.0
            return left_y < right_y)
    for child: Node in children:
        _collect(child, inverse, effective_z, inherited, draws, path + "/" + String(child.name))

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
    if polygon.texture != null or not polygon.skeleton.is_empty():
        var warning: String = "未导出的纹理/蒙皮Polygon2D: " + str(polygon.get_path())
        if warning not in _warnings:
            _warnings.append(warning)
        return {}
    var vertices: PackedVector2Array = polygon.polygon.duplicate()
    for index: int in vertices.size():
        vertices[index] += polygon.offset
    return {"type": "polygon", "vertices": _vectors(vertices),
        "indices": Array(Geometry2D.triangulate_polygon(vertices)), "_paint": polygon.color}

func _mesh(node: MeshInstance2D) -> Dictionary:
    if node.mesh == null or node.mesh.get_surface_count() == 0:
        return {}
    var vertices: Array[float] = []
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
    return {"type": "mesh", "texture": _texture(node.texture) if node.texture != null else "",
        "vertices": vertices, "uvs": uvs, "indices": indices, "colors": colors}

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
        frames: Array[Dictionary], origin: String, events: Array[Dictionary]) -> Dictionary:
    var directory: String = _output.path_join("clips").path_join(identity)
    DirAccess.make_dir_recursive_absolute(directory)
    var file_name: String = clip_id.validate_filename() + ".json"
    var bounds: Array = [_number(_bounds.position.x), _number(_bounds.position.y),
        _number(_bounds.end.x), _number(_bounds.end.y)] if _has_bounds else [-50.0, -90.0, 50.0, 10.0]
    _write_json(directory.path_join(file_name), {"id": clip_id, "duration": duration, "fps": FPS, "loop": loop,
        "bounds": bounds, "events": events, "frames": frames})
    _clip_count += 1
    _frame_count += frames.size()
    return {"id": clip_id, "name": title, "url": _prefix + "/clips/" + identity + "/" + file_name.uri_encode(),
        "duration": duration, "fps": FPS, "frameCount": frames.size(), "loop": loop,
        "origin": origin, "events": events}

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
