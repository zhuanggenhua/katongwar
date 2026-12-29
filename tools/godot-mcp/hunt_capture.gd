extends Node
## 先从排练撤回河谷，点蛙再战。五张讨伐图和镜头检查均来自这次再战。
const Atlas := preload("res://scripts/atlas/atlas.gd")
const Battle := preload("res://scripts/march_battle.gd")
const SCENE := "res://scenes/hunt_rehearsal.tscn"
enum Series { HUNT, CAMERA, ARMY }
var _dir: String
var _size := Vector2i.ZERO
var _views: Array[Dictionary] = []
var _camera_views: Array[Dictionary] = []
var _army_views: Array[Dictionary] = []
var _valley_views: Array[Dictionary] = []

func _ready() -> void:
    _dir = OS.get_environment("GAME_PLAYER_BACKGROUND_DIR").replace("\\", "/").simplify_path()
    if not _valid_output() or DisplayServer.get_name() == "headless":
        _fail("需要后台服务新建的临时目录和真实渲染视口")
        return
    _run.call_deferred()

func _valid_output() -> bool:
    # Windows 的 TEMP 可能是 DOS 短路径，服务也可能传入展开后的用户目录。
    var parent := _dir.get_base_dir().to_lower()
    var leaf := _dir.get_file()
    if not _dir.is_absolute_path() or not leaf.begins_with("game-player-background-"):
        return false
    var id := leaf.trim_prefix("game-player-background-")
    if id.length() != 32 or not id.is_valid_hex_number(false):
        return false
    var temp := OS.get_environment("TEMP")
    var local := OS.get_environment("LOCALAPPDATA").path_join("Temp")
    if parent not in [temp.replace("\\", "/").simplify_path().to_lower(),
            local.replace("\\", "/").simplify_path().to_lower()]:
        return false
    var folder := DirAccess.open(_dir.get_base_dir())
    var project := ProjectSettings.globalize_path("res://").simplify_path().to_lower()
    return folder != null and folder.dir_exists(leaf) and not folder.is_link(leaf) \
        and not (_dir.to_lower() + "/").begins_with(project)

func _fail(reason: String) -> void:
    push_error("讨伐战场采集失败 " + reason)
    get_tree().quit(1)

func _tap(code: Key) -> void:
    for pressed: bool in [true, false]:
        var key := InputEventKey.new()
        key.keycode = code
        key.pressed = pressed
        get_tree().root.push_input(key, true)

func _click(at: Vector2) -> void:
    for pressed: bool in [true, false]:
        var event := InputEventMouseButton.new()
        event.position = at
        event.button_index = MOUSE_BUTTON_LEFT
        if pressed: event.button_mask = MOUSE_BUTTON_MASK_LEFT
        event.pressed = pressed
        get_tree().root.push_input(event, true)

func _scroll(pivot: Vector2, steps: int) -> void:
    for i in absi(steps):
        var wheel := InputEventMouseButton.new()
        wheel.position = pivot
        wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN if steps > 0 else MOUSE_BUTTON_WHEEL_UP
        wheel.pressed = true
        get_tree().root.push_input(wheel, true)
        wheel.pressed = false
        get_tree().root.push_input(wheel, true)

func _run() -> void:
    var tree := get_tree()
    for i in 8:
        await tree.process_frame
    var atlas := tree.current_scene as Atlas
    if not atlas or atlas.scene_file_path != SCENE or not atlas.encounter:
        _fail("未从正式讨伐排练场景进入")
        return
    if not _opening(atlas.encounter):
        _fail("排练没有从三对三暂停状态开始")
        return
    if not await _return_and_reengage(atlas): return
    var field := atlas.encounter
    var battle := field.session.battle
    await RenderingServer.frame_post_draw
    if not _save("opening.png", battle): return
    if not await _inspect_camera(field, battle): return
    await tree.process_frame
    _tap(KEY_SPACE)
    if battle.phase.current_state_name != &"battle":
        _fail("空格未能恢复战斗")
        return
    var deadline := Time.get_ticks_msec() + 60000
    var attack_frame := -1
    while Time.get_ticks_msec() < deadline:
        await RenderingServer.frame_post_draw
        if tree.current_scene != atlas or atlas.encounter != field or not field.meadow.current:
            _fail("场景或战场镜头已改变")
            return
        if not field.report.is_empty():
            if _views.size() != 4 or battle.winner != 0:
                _fail("未能依次观察到接近、攻击、交战和小队获胜")
                return
            for i in 12:
                await RenderingServer.frame_post_draw
            if _save("victory.png", battle):
                await _capture_army(atlas)
            return
        if _views.size() == 1 and battle.frame >= 48 and battle.first_hit < 0:
            if not _save("approach.png", battle): return
        elif _views.size() == 2 and _open_mouth(battle):
            attack_frame = battle.frame
            if not _save("attack.png", battle): return
        elif _views.size() == 3 and battle.hits.min() > 0 and battle.frame >= attack_frame + 36:
            if not _save("combat.png", battle): return
    _fail("等待战斗结束超时")

func _opening(field: Atlas.HuntField) -> bool:
    if not field or not field.session.started or field.session.army or not field.meadow.current: return false
    var battle := field.session.battle
    return battle.actors.size() == 6 and _alive(battle) == [3, 3] \
        and battle.phase.current_state_name == &"paused" and battle.frame == 0

func _return_and_reengage(atlas: Atlas) -> bool:
    var tree := get_tree()
    var spot := atlas.player
    var clock := atlas.march.clock
    var retreat := atlas.encounter.ui.get_node("%Retreat") as Button
    _click(retreat.get_global_rect().get_center())
    if atlas.encounter.report.is_empty() or not atlas.encounter.back.is_visible_in_tree():
        _fail("点击撤退后没有返回按钮")
        return false
    _tap(KEY_ENTER)
    if atlas.encounter or not atlas.camera.current:
        _fail("撤退后没有恢复河谷视角")
        return false
    if not atlas.march.paused: _tap(KEY_P)
    # 先让原战场和界面正常离树，再核对实际绘制的热区。
    await tree.process_frame
    await tree.process_frame
    await RenderingServer.frame_post_draw
    if not atlas.march.paused or atlas.player != spot or atlas.march.clock != clock \
            or not atlas.book.hunt.can_fight() or not atlas.quarry_body.is_visible_in_tree():
        _fail("撤退后交会点、行军时钟或可见蛙群不符")
        return false
    var at := atlas.quarry_body.position + Vector2.UP * atlas.hud.quarry_height * .5
    if not tree.root.get_visible_rect().has_point(at) or atlas.hud.hit(at) != "hunt_route":
        _fail("河谷上的蛙身没有可点击的讨伐目标")
        return false
    if not _save_valley("valley_return.png", atlas): return false
    await tree.process_frame
    # 正常行军离开交会点。暂停后点击移动的蛙群，经过实际追踪和接触再战。
    var waypoint := atlas.camera.unproject_position(atlas._surface(Vector2(-2., 8.)))
    _click(waypoint)
    _tap(KEY_P)
    var deadline := Time.get_ticks_msec() + 12000
    while atlas.player.distance_to(spot) < 6. and Time.get_ticks_msec() < deadline:
        await tree.process_frame
    _tap(KEY_P)
    await RenderingServer.frame_post_draw
    var here := atlas.quarry_body.position + Vector2.UP * atlas.hud.quarry_height * .5
    if atlas.player.distance_to(spot) < 6. or not atlas.quarry_body.is_visible_in_tree() or atlas.hud.hit(here) != "hunt_route":
        _fail("未能正常离开交会点并看到蛙群")
        return false
    await tree.process_frame
    _click(here)
    await RenderingServer.frame_post_draw
    if not atlas.quarry.following or atlas.path.is_empty() or atlas.encounter:
        _fail("暂停追踪没有给出行军路径")
        return false
    if not _save_valley("valley_track.png", atlas): return false
    _valley_views[-1]["click"] = str(here)
    await tree.process_frame
    _tap(KEY_P)
    while not atlas.encounter and Time.get_ticks_msec() < deadline:
        await RenderingServer.frame_post_draw
    if not atlas.encounter or not atlas.encounter.session.started:
        _fail("追踪未能引发实际接触")
        return false
    if atlas.encounter.session.battle.phase.current_state_name == &"battle": _tap(KEY_SPACE)
    await tree.process_frame
    if not _opening(atlas.encounter):
        _fail("再战未在首个战斗步前暂停")
        return false
    return true

func _capture_army(atlas: Atlas) -> void:
    var tree := get_tree()
    await tree.process_frame
    _tap(KEY_ENTER)
    await tree.process_frame
    if atlas.encounter or not atlas.camera.current:
        _fail("讨伐结束后未回到河谷")
        return
    await tree.process_frame
    await RenderingServer.frame_post_draw
    if not atlas.book.hunt.ready_to_claim() or atlas.quarry_body.is_visible_in_tree():
        _fail("清除后蛙群仍可见或未进入待领奖状态")
        return
    if not _save_valley("valley_cleared.png", atlas): return
    await tree.process_frame
    _tap(KEY_F6)
    # 等待实际场景切换和 GF 注册完成，不能在旧镜头上读新战斗状态。
    for i in 60:
        await tree.process_frame
        if atlas.encounter and atlas.encounter.session.started: break
    var field := atlas.encounter
    if not field or not field.session.started or not field.session.army or not field.meadow.current:
        _fail("F6 未进入百人会战")
        return
    var battle := field.session.battle
    if battle.frame != 0 or battle.phase.current_state_name != &"paused" \
            or battle.actors.size() != 100 or _alive(battle) != [50, 50]:
        _fail("百人会战未以双方各五十人暂停开场")
        return
    await RenderingServer.frame_post_draw
    if not _save("army_opening.png", battle, Series.ARMY): return
    await tree.process_frame
    _tap(KEY_SPACE)
    if battle.phase.current_state_name != &"battle":
        _fail("百人会战未恢复")
        return
    var deadline := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < deadline:
        await RenderingServer.frame_post_draw
        if atlas.encounter != field or not field.meadow.current or not field.report.is_empty():
            _fail("尚未观察到双方交锋，百人会战已结束或视角已改变")
            return
        if _army_views.size() == 1 and battle.frame >= 48 and battle.first_hit < 0:
            if not _save("army_approach.png", battle, Series.ARMY): return
        elif _army_views.size() == 2 and battle.hits.min() > 0 and battle.frame >= battle.first_hit + 18:
            if not _save("army_combat.png", battle, Series.ARMY): return
            var zoom := field.zoom
            await tree.process_frame
            _scroll(field.ui.size * .5, -3)
            await tree.create_timer(.65).timeout
            await RenderingServer.frame_post_draw
            if atlas.encounter != field or not field.meadow.current or field.zoom >= zoom \
                    or battle.phase.current_state_name != &"battle" or battle.frame <= _army_views[-1].frame:
                _fail("百人会战近景未能保持正常交战")
                return
            if not _save("army_close.png", battle, Series.ARMY): return
            if await _return_for_reward(atlas): _report()
            return
    _fail("等待百人会战接近与双方命中超时")

func _alive(battle: Battle) -> Array[int]:
    var live: Array[int] = [0, 0]
    for actor in battle.actors:
        if actor.alive: live[actor.regiment.team] += 1
    return live

func _inspect_camera(field: Atlas.HuntField, battle: Battle) -> bool:
    # 从游戏视口送入正常操作，在暂停时检查远、近、转向，回到同一开场机位再开始战斗。
    var tree := get_tree()
    var start := field.meadow.global_transform
    var origin_fov := field.meadow.fov
    var pivot := field.ui.size * .5
    for wide: bool in [true, false]:
        await tree.process_frame
        _scroll(pivot, 8 if wide else -12)
        if not wide:
            var turn := InputEventMouseMotion.new()
            turn.position = pivot
            turn.button_mask = MOUSE_BUTTON_MASK_RIGHT
            turn.relative = Vector2(-167., 0.)
            tree.root.push_input(turn, true)
        await tree.create_timer(.75).timeout
        await RenderingServer.frame_post_draw
        if battle.frame != 0 or ((field.meadow.fov <= origin_fov) if wide else
                (field.meadow.fov >= origin_fov or start.basis.is_equal_approx(field.meadow.global_basis))):
            _fail("变焦、旋转或暂停异常")
            return false
        if not _save("overview.png" if wide else "close.png", battle, Series.CAMERA): return false
    await tree.process_frame
    _tap(KEY_HOME)
    await RenderingServer.frame_post_draw
    if not field.meadow.global_transform.is_equal_approx(start) or not is_equal_approx(field.meadow.fov, origin_fov):
        _fail("开场取景未复位")
        return false
    # 仅在后台暂停时用低机位检查地形起伏，不计入玩家可操作的视角。
    await tree.process_frame
    field.set_process(false)
    var center := Battle.ARENA.get_center()
    var focus := Vector3(center.x, 1.25, center.y)
    field.meadow.global_position = focus + Vector3(-16., 10.7, 26.)
    field.meadow.look_at(focus)
    field.meadow.fov = 34.
    field.guards.refresh()
    field.frogs.refresh()
    for shadow in field.shadows:
        shadow.refresh()
    await RenderingServer.frame_post_draw
    var saved := _save("slope.png", battle, Series.CAMERA)
    if saved: _camera_views[-1]["diagnostic"] = true
    field.meadow.global_transform = start
    field.meadow.fov = origin_fov
    field.set_process(true)
    return saved

func _open_mouth(battle: Battle) -> bool:
    for actor in battle.actors:
        if actor.regiment.team == 1 and actor.alive and actor.animation.current_animation == &"Attack":
            var seconds := actor.animation.current_animation_position
            if seconds >= 0.16 and seconds < 0.29: return true
    return false

func _save_viewport(file: String) -> bool:
    var target := _dir.path_join(file)
    var image := get_tree().root.get_texture().get_image()
    if not image or image.is_empty() or FileAccess.file_exists(target):
        _fail("视口为空或输出文件已存在 " + file)
        return false
    if _size == Vector2i.ZERO: _size = image.get_size()
    if image.get_size() != _size or image.save_png(target) != OK:
        _fail("视口尺寸变化或写入失败 " + file)
        return false
    return true

func _save_valley(file: String, atlas: Atlas) -> bool:
    if atlas.encounter or not atlas.camera.current or not atlas.hud.is_visible_in_tree():
        _fail("当前视口没有显示旅程及操作界面")
        return false
    if not _save_viewport(file): return false
    var view := {"file":file, "clock":atlas.march.clock, "paused":atlas.march.paused,
        "inside":atlas.inside, "room":atlas.room, "dialog":atlas.hud.dialog, "coins":atlas.book.coins,
        "following":atlas.quarry.following, "route":atlas.march.label,
        "player":str(atlas.player), "camera":str(atlas.camera.global_transform), "zoom":atlas.zoom,
        "kills":atlas.book.hunt.kills(), "can_claim":atlas.book.hunt.ready_to_claim(),
        "tongues":atlas.book.hunt.proof_count(),
        "quarry_visible":atlas.quarry_body.is_visible_in_tree()}
    if atlas.quarry_body.is_visible_in_tree():
        view["quarry"] = str(atlas.quarry.pursuit.pos)
        view["anchor"] = str(atlas.hud.quarry_anchor)
        view["marker"] = str(atlas.quarry_body.position)
    _valley_views.append(view)
    return true

func _save(file: String, battle: Battle, series := Series.HUNT) -> bool:
    if not _save_viewport(file): return false
    var lens := get_tree().root.get_camera_3d()
    var view := {"file":file, "frame":battle.frame, "phase":battle.phase.current_state_name,
        "camera":str(lens.global_transform), "fov":lens.fov,
        "hits":battle.hits.duplicate(), "winner":battle.winner}
    if series == Series.ARMY:
        view["alive"] = _alive(battle)
        view["first_hit"] = battle.first_hit
        view["deployed"] = battle.actors.size()
        _army_views.append(view)
        return true
    var poses: Array[Dictionary] = []
    for actor in battle.actors:
        poses.append({"team":actor.regiment.team, "hp":actor.health,
            "clip":actor.animation.current_animation, "seconds":actor.animation.current_animation_position})
    var records := _camera_views if series == Series.CAMERA else _views
    view["attack"] = _open_mouth(battle)
    view["actors"] = poses
    records.append(view)
    return true

func _report() -> void:
    var path := _dir.path_join("report.json")
    var out := FileAccess.open(path, FileAccess.WRITE) if not FileAccess.file_exists(path) else null
    if not out:
        _fail("无法创建采集记录")
        return
    var report := {"engine":Engine.get_version_info().string,
        "project":ProjectSettings.globalize_path("res://"), "scene":get_tree().current_scene.scene_file_path,
        "renderer":RenderingServer.get_current_rendering_method(), "pid":OS.get_process_id(),
        "width":_size.x, "height":_size.y, "views":_views, "army_views":_army_views,
        "valley_views":_valley_views}
    if not _camera_views.is_empty(): report["camera_views"] = _camera_views
    out.store_string(JSON.stringify(report, "  "))
    out.flush()
    var status := out.get_error()
    out.close()
    if status != OK:
        _fail("无法写入采集记录")
        return
    get_tree().quit(0)

func _return_for_reward(atlas: Atlas) -> bool:
    # 百人排练结束后继续同一旅程。只通过任务栏、城门确认和实际前台按钮操作。
    var tree := get_tree()
    var coins := atlas.book.coins
    var delivery := atlas.book.stage
    await tree.process_frame
    var retreat := atlas.encounter.ui.get_node("%Retreat") as Button
    _click(retreat.get_global_rect().get_center())
    if atlas.encounter.report.is_empty() or not atlas.encounter.back.is_visible_in_tree():
        _fail("百人会战点击撤退后未出现离场按钮")
        return false
    _tap(KEY_ENTER)
    if atlas.encounter or atlas.inside or not atlas.book.hunt.ready_to_claim():
        _fail("百人排练离场后未保留河谷中的待领奖委托")
        return false
    return await _walk_for_reward(atlas,coins,delivery)

func _walk_for_reward(atlas: Atlas, coins: int, delivery: int) -> bool:
    var tree := get_tree()
    var hud := atlas.hud
    var deadline := Time.get_ticks_msec() + 30000
    if atlas.march.paused: _tap(KEY_P)
    for action: String in ["city", "guild", "serve"]:
        await tree.process_frame
        await RenderingServer.frame_post_draw
        var panel := hud._hunt_box()
        var point := panel.position + panel.size * Vector2(.75, .5)
        if hud.hit(point) != action:
            _fail("返程任务栏缺少可点击步骤 " + action)
            return false
        await tree.process_frame
        _click(point)
        while true:
            await RenderingServer.frame_post_draw
            if Time.get_ticks_msec() >= deadline:
                _fail("返程步行超时 " + action)
                return false
            if not atlas.inside and atlas.march.choosing:
                await tree.process_frame
                if not _click_hud(hud, "direct"): return false
                continue
            if atlas.crossing != Atlas.Threshold.NONE or not atlas.path.is_empty(): continue
            if action == "city" and hud.dialog == "city":
                await tree.process_frame
                _tap(KEY_ENTER)
                if not atlas.inside:
                    _fail("确认城门后没有进入晴钟城")
                    return false
                break
            if action == "guild" and atlas.room == "guild" and hud.dialog.is_empty(): break
            if action == "serve" and atlas.room == "guild" and hud.dialog == "serve": break
    if atlas.book.coins != coins or atlas.book.stage != delivery or not atlas.book.hunt.ready_to_claim():
        _fail("步行到前台时委托或金币意外变化")
        return false
    var items:=atlas.book.hunt.proof_count()
    if not _save_valley("guild_desk.png", atlas): return false
    await tree.process_frame
    if not _click_hud(hud, "hunt_claim"): return false
    await RenderingServer.frame_post_draw
    if not hud.dialog.is_empty() or atlas.book.hunt.stage != Atlas.Journey.HuntContract.Stage.PAID \
            or atlas.book.coins != coins + Atlas.Journey.HuntContract.REWARD or atlas.book.stage != delivery \
            or atlas.book.hunt.proof_count()!=items-Atlas.Journey.HuntContract.COUNT:
        _fail("前台领取讨伐报酬后金币、委托或送货状态不符")
        return false
    return _save_valley("guild_reward.png", atlas)

func _click_hud(hud: Atlas.HUD, action: String) -> bool:
    var index := hud.actions.find(action)
    if index >= 0:
        var point := hud.targets[index].get_center()
        if hud.hit(point) == action:
            _click(point)
            return true
    _fail("当前界面缺少可点击按钮 " + action)
    return false
