extends SceneTree
## Read back the formal CanvasItem._draw implementation; no effect formulas are copied.

const OVERLAY: GDScript = preload("res://scripts/tactical_overlay.gd")
const BATTLE: PackedScene = preload("res://scenes/battle.tscn")
const FPS: int = 60
const SIZE: Vector2i = Vector2i(256, 256)
const COLUMNS: int = 8

var _output: String = ""
var _prefix: String = "/data"
var _viewport: SubViewport
var _manifest: Dictionary
var _failed: bool = false

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # The process is launched off screen and never receives focus. Only its SubViewport renders.
    AudioServer.set_bus_mute(0, true)
    var arguments: PackedStringArray = OS.get_cmdline_user_args()
    for index: int in range(0, arguments.size() - 1, 2):
        if arguments[index] == "--output":
            _output = arguments[index + 1]
        elif arguments[index] == "--url-prefix":
            _prefix = arguments[index + 1]
    var manifest_path: String = _output.path_join("manifest.json")
    if _output.is_empty() or not FileAccess.file_exists(manifest_path):
        push_error("Render-effects stage requires the completed headless manifest.")
        quit(2)
        return
    _manifest = JSON.parse_string(FileAccess.get_file_as_string(manifest_path)) as Dictionary
    _viewport = SubViewport.new()
    _viewport.size = SIZE
    _viewport.transparent_bg = true
    _viewport.world_2d = World2D.new()
    _viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    _viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
    root.add_child(_viewport)
    for identity: String in ["battle_arrow", "tower_arrow", "battle_hit", "battle_block", "shockwave"]:
        await _export_effect(identity)
    await _export_hit_audit()
    if not _failed:
        _manifest["counts"]["textures"] = _manifest.textures.size()
        var file: FileAccess = FileAccess.open(manifest_path, FileAccess.WRITE)
        file.store_string(JSON.stringify(_manifest))
        file.close()
        print("PREVIEW_DRAW_EXPORT ", JSON.stringify(_manifest.counts))
    quit(1 if _failed else 0)

func _export_hit_audit() -> void:
    # 仅作可重建视觉验收：实际节点、原贴图和同一Animation资源，无第二套动作公式。
    var directory: String = _output.path_join("audit")
    DirAccess.make_dir_recursive_absolute(directory)
    _viewport.size = Vector2i(640, 320)
    _viewport.transparent_bg = false
    RenderingServer.set_default_clear_color(Color(0.78, 0.8, 0.78, 1.0))
    var actors: Array[Node2D] = []
    var native: LegionSoldier = (load("res://scenes/units/character_3.tscn") as PackedScene).instantiate()
    var dummy: TrainingDummy = (load("res://scenes/units/training_dummy.tscn") as PackedScene).instantiate()
    for actor: Node2D in [native, dummy]:
        var mount: Node2D = Node2D.new()
        mount.position = Vector2(170 if actors.is_empty() else 470, 260)
        mount.scale = Vector2(2.5, 2.5)
        _viewport.add_child(mount)
        mount.add_child(actor)
        _disable_automatic(actor)
        actors.append(actor)
        var anchor: Line2D = Line2D.new()
        var visual: Node2D = actor.get_node("Visual") as Node2D
        var support: Vector2 = visual.transform * Vector2(0.6000102, 6.40001)
        anchor.points = PackedVector2Array([support - Vector2(4, 0), support + Vector2(4, 0)])
        anchor.default_color = Color(0.7, 0.2, 0.15, 0.75)
        anchor.width = 0.6
        mount.add_child(anchor)
    var regiment: LegionRegiment = LegionRegiment.new()
    regiment.stats = load("res://data/shield_guard.tres")
    regiment.initial_count = 1
    native.initialize(regiment, Vector2.ZERO, 0)
    var duration: float = native.animation.get_animation(&"reactions/Hit").length
    for index: int in range(ceili(duration * FPS) + 1):
        for actor: Node2D in actors:
            var player: AnimationPlayer = actor.get_node("AnimationPlayer") as AnimationPlayer
            player.play(&"RESET")
            player.advance(0.0)
            if actor is LegionSoldier:
                (actor as LegionSoldier)._apply_appearance()
            player.play(&"reactions/Hit")
            player.seek(minf(index / float(FPS), duration), true)
        await RenderingServer.frame_post_draw
        _viewport.get_texture().get_image().save_png(directory.path_join("hit_%02d.png" % index))
    for actor: Node2D in actors:
        actor.get_parent().free()

func _export_effect(identity: String) -> void:
    var overlay: LegionTacticalOverlay
    var battle: LegionBattle
    var target: Node2D
    var ranged: bool = identity.ends_with("arrow")
    var duration: float = 0.7 if identity == "shockwave" else (0.6 if ranged else LegionTacticalOverlay.HIT_DURATION)
    var count: int = ceili(duration * FPS) + 1
    var source: String = "res://scripts/tactical_overlay.gd"
    if identity == "shockwave":
        source = "res://scripts/battle.gd"
        battle = BATTLE.instantiate() as LegionBattle
        _viewport.add_child(battle)
        _disable_automatic(battle)
        for child: Node in battle.get_children():
            if child is CanvasItem:
                (child as CanvasItem).hide()
            elif child is CanvasLayer:
                (child as CanvasLayer).hide()
        battle.camera.enabled = false
        var spell_center: Vector2 = Vector2(-10000, -10000)
        battle.position = Vector2(SIZE) * 0.5 - spell_center
        battle.started = true
        battle.spell_targeting = true
        battle.cast_spell(spell_center)
        target = battle
    else:
        overlay = OVERLAY.new() as LegionTacticalOverlay
        overlay.position = Vector2(SIZE) * 0.5
        _viewport.add_child(overlay)
        overlay.set_process(false)
        if ranged:
            overlay.show_arrow(Vector2(-90, 22), Vector2(90, 22), duration, identity == "tower_arrow")
        else:
            overlay.show_hit(Vector2(-40, 0), Vector2(0, 0), identity == "battle_block")
        target = overlay
    var rows: int = ceili(float(count) / COLUMNS)
    var atlas: Image = Image.create(SIZE.x * COLUMNS, SIZE.y * rows, false, Image.FORMAT_RGBA8)
    atlas.fill(Color.TRANSPARENT)
    var frames: Array[Dictionary] = []
    var nonempty: int = 0
    for sample: int in count:
        if sample > 0:
            if battle != null:
                battle._physics_process(1.0 / FPS)
            else:
                overlay.advance_effects(1.0 / FPS)
        target.queue_redraw()
        await RenderingServer.frame_post_draw
        var frame: Image = _viewport.get_texture().get_image()
        if frame == null or frame.is_empty():
            push_error("GPU did not return the actual overlay image: " + identity)
            _failed = true
            target.free()
            return
        if frame.get_pixel(0, 0).a > 0.001:
            push_error("Overlay readback is not transparent: " + identity)
            _failed = true
            target.free()
            return
        if frame.get_used_rect().has_area():
            nonempty += 1
        var position: Vector2i = Vector2i((sample % COLUMNS) * SIZE.x, (sample / COLUMNS) * SIZE.y)
        atlas.blit_rect(frame, Rect2i(Vector2i.ZERO, SIZE), position)
        frames.append({"draws": [{"type": "sprite", "texture": identity + "_atlas",
            "transform": [1, 0, 0, 1, 0, 0],
            "sourceRect": [position.x, position.y, SIZE.x, SIZE.y],
            "destRect": [-SIZE.x * 0.5, -SIZE.y * 0.5, SIZE.x, SIZE.y],
            "color": [1, 1, 1, 1], "flipH": false, "flipV": false, "layer": "effect",
            "node": source + "#_draw（实际GPU采样）"}]})
    target.free()
    if nonempty == 0:
        push_error("Actual overlay produced no visible pixels: " + identity)
        _failed = true
        return
    var texture_name: String = identity + "_atlas.png"
    if atlas.save_png(_output.path_join("textures").path_join(texture_name)) != OK:
        push_error("Could not save overlay atlas: " + identity)
        _failed = true
        return
    _manifest.textures[identity + "_atlas"] = {"url": _prefix + "/textures/" + texture_name,
        "width": atlas.get_width(), "height": atlas.get_height(),
        "source": source + "#_draw"}
    var title: String = {"battle_arrow": "普通弓箭", "tower_arrow": "塔上箭矢", "battle_hit": "战场命中火花", "battle_block": "盾牌格挡火花", "shockwave": "Q·震慑冲击"}[identity]
    var directory: String = _output.path_join("clips").path_join(identity)
    DirAccess.make_dir_recursive_absolute(directory)
    var file: FileAccess = FileAccess.open(directory.path_join("effect.json"), FileAccess.WRITE)
    file.store_string(JSON.stringify({"id": "effect", "duration": duration, "fps": FPS, "loop": false,
        "bounds": [-SIZE.x * 0.5, -SIZE.y * 0.5, SIZE.x * 0.5, SIZE.y * 0.5], "events": [], "frames": frames}))
    file.close()
    _manifest.effects.append({"id": identity, "name": title, "kind": "effect", "defaultClip": "effect",
        "source": source, "driver": "原CanvasItem._draw，透明SubViewport实际渲染",
        "clips": [{"id": "effect", "name": title, "url": _prefix + "/clips/" + identity + "/effect.json",
            "duration": duration, "fps": FPS, "loop": false, "frameCount": count, "events": [],
            "origin": "正式cast_spell＋_physics_process；GPU采样" if identity == "shockwave" else "正式战场show_arrow/show_hit/advance_effects；GPU采样，不是网页重写"}]})
    _manifest.counts.clips += 1
    _manifest.counts.frames += count
    print("PREVIEW_DRAW ", identity, " ", nonempty, "/", count, " visible frames")

func _disable_automatic(node: Node) -> void:
    node.set_process(false)
    node.set_physics_process(false)
    node.set_process_input(false)
    node.set_process_unhandled_input(false)
    for child: Node in node.get_children():
        _disable_automatic(child)
