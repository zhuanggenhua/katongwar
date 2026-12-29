extends "res://tools/godot-mcp/hunt_capture.gd"
## 正常河谷开局，在拜访公会前直接点场景中的蛙群。全程只发游戏输入。
const VALLEY := "res://scenes/atlas.tscn"
var _first_frame := 0

func _run() -> void:
    var tree:=get_tree()
    for i in 10: await tree.process_frame
    var atlas:=tree.current_scene as Atlas
    if not atlas or atlas.scene_file_path!=VALLEY or atlas.start_at_hunt or atlas.inside \
            or atlas.encounter or atlas.player!=Atlas.Places.START or not atlas.quarry_body.is_visible_in_tree():
        _fail("普通行军开局缺少可见的蛙群")
        return
    var coins:=atlas.book.coins
    var delivery:=atlas.book.stage
    await RenderingServer.frame_post_draw
    if not _record(atlas,"sighting"): return
    await tree.process_frame
    var spot:=atlas.hud._quarry_body(atlas.hud.quarry_point).get_center()
    if not tree.root.get_visible_rect().has_point(spot) or atlas.hud.hit(spot)!="hunt_route":
        _fail("河谷中看得到巨蛙，却无法点中")
        return
    _click(spot)
    await RenderingServer.frame_post_draw
    if not _record(atlas,"tracking"): return
    if not await _inspect_march(atlas): return
    var deadline:=Time.get_ticks_msec()+45000
    var fought:=false
    while Time.get_ticks_msec()<deadline:
        await RenderingServer.frame_post_draw
        if not atlas.encounter or not atlas.encounter.session.started: continue
        var battle:=atlas.encounter.session.battle
        if not fought and battle.hits[0]>0 and battle.hits[1]>0:
            if not _record(atlas,"combat"): return
            fought=true
        if atlas.encounter.report.is_empty(): continue
        if not fought or atlas.encounter.report.winner!=0:
            _fail("未取得完整野战胜利")
            return
        if not _record(atlas,"victory"): return
        _views[-1]["skills"] = atlas.encounter.session.skill_uses()
        _views[-1]["practice"] = atlas.encounter.report.get("practice",{})
        await tree.process_frame
        _tap(KEY_ENTER)
        await RenderingServer.frame_post_draw
        if atlas.encounter or atlas.quarry_body.is_visible_in_tree() or not atlas.book.hunt.ready_to_claim():
            _fail("未登记的战果未能回写")
            return
        if not _record(atlas,"cleared"): return
        if not await _walk_for_reward(atlas,coins,delivery): return
        if await _inspect_returning_member(atlas): _report()
        return
    _fail("未在时限内完成遭遇战")

# 每次在输入前留一份行军状态，退出的同一帧检查。恢复行军后允许路径随蛙群移动更新。
func _inspect_march(atlas: Atlas) -> bool:
    var page:=atlas.hud.requests.dossier
    var roster:=atlas.book.roster
    var original:=roster.snapshot()
    var steps: Array[Dictionary]=[]
    for exit_key: String in ["escape","board_back","toggle"]:
        await get_tree().process_frame
        var position_before:=atlas.player
        var clock_before:=atlas.march.clock
        var path_before:=atlas.path.duplicate()
        if not atlas.quarry.following or path_before.is_empty() or not atlas.hud.actions.has("party"):
            _fail("追踪途中缺少队伍入口或已失去原路线")
            return false
        if exit_key=="board_back":
            if not _click_hud(atlas.hud,"party"): return false
        else:
            _tap(KEY_C)
        for i in 7: await RenderingServer.frame_post_draw
        var grid:=page.squad
        if atlas.hud.dialog!="party" or not grid.is_visible_in_tree() or grid.review or grid.selected \
                or grid.roster!=roster or not grid.stage or grid.stage.count_visible()!=roster.strength() \
                or atlas.player!=position_before or atlas.march.clock!=clock_before or atlas.path!=path_before:
            _fail("追踪时打开正式队伍没有保持原位置、时钟、路线或编制")
            return false
        if exit_key=="escape" and not _save_viewport("valley_army.png"): return false
        await get_tree().process_frame
        match exit_key:
            "escape": _tap(KEY_ESCAPE)
            "board_back":
                if not _click_hud(atlas.hud,"board_back"): return false
            "toggle":
                if not await _prepare_specialties(atlas): return false
                _tap(KEY_C)
        if atlas.hud.dialog!="" or page.is_visible_in_tree() or not atlas.quarry.following \
                or atlas.player!=position_before or atlas.march.clock!=clock_before \
                or atlas.path!=path_before or roster.snapshot()!=original:
            _fail("退出队伍时未保持原有位置、时钟、路线或名册 "+exit_key)
            return false
        steps.append({"open":"party" if exit_key=="board_back" else "C","close":exit_key,
            "position":str(position_before),"clock":clock_before,"path_size":path_before.size()})
        await RenderingServer.frame_post_draw
        if exit_key=="board_back" and not _save_viewport("valley_exit.png"): return false
    _views[-1]["party_path"]=steps
    return true

func _choose(atlas: Atlas, key: String) -> bool:
    await get_tree().process_frame
    if not _click_hud(atlas.hud,key): return false
    for i in 4: await RenderingServer.frame_post_draw
    return atlas.hud.dialog=="party"

func _prepare_specialties(atlas: Atlas) -> bool:
    for key: String in ["member_0","tab_skills","skill_riposte","learn_skill","member_next","skill_cover","learn_skill"]:
        if not await _choose(atlas,key): return false
    var team:=atlas.book.roster
    if team.player.specialty!="riposte" or team.companion.specialty!="cover":
        _fail("分配同职业专长未生效")
        return false
    return _save_viewport("before_hunt_skills.png")

func _inspect_returning_member(atlas: Atlas) -> bool:
    var spot := atlas.player
    var member := atlas.book.roster.companion
    var gear := atlas.book.roster.loadouts()
    await get_tree().process_frame
    _tap(KEY_P)
    for i in 4: await RenderingServer.frame_post_draw
    await get_tree().process_frame
    if not _click_hud(atlas.hud, "member_1"): return false
    for i in 6: await RenderingServer.frame_post_draw
    if atlas.hud.requests.dossier.member != 1 or member.memory.is_empty() \
            or not atlas.player.is_equal_approx(spot) or atlas.book.roster.loadouts() != gear:
        _fail("回城查看同伴时战斗经历、位置或装备不符")
        return false
    if not _save_viewport("gear_after_battle.png"): return false
    _views[-1]["companion"] = {"id":member.id, "health":member.health, "memory":member.memory}
    var team:=atlas.book.roster
    var money:=atlas.book.coins
    var count:=team.strength()
    var original:=team.snapshot()
    _views[-1]["levels"]=[team.player.level,member.level]
    if not await _choose(atlas,"tab_skills"): return false
    if not await _choose(atlas,"skill_heavy"): return false
    if not _save_viewport("hero_teaching.png"): return false
    for key: String in ["learn_skill","member_prev","skill_assault","learn_skill","army","unit_1","train"]:
        if not await _choose(atlas,key): return false
    if not await _choose(atlas,"train_assault"): return false
    if not _save_viewport("train_assault.png"): return false
    if not await _choose(atlas,"train_heavy"): return false
    if not _save_viewport("train_options.png"): return false
    if not await _choose(atlas,"commit_train"): return false
    if atlas.book.coins != money-Atlas.Journey.TRAINING_COST or team.strength()!=count or team.snapshot()!=original \
            or team.companies[0].stats!=team.HEAVY:
        _fail("实际教习后金币、伤势、人数或兵种错误")
        return false
    if not _save_viewport("train_complete.png"): return false
    _views[-1]["training"]={"coins":atlas.book.coins, "count":count, "after":team.snapshot(), "troop":team.HEAVY.resource_path}
    await get_tree().process_frame
    _tap(KEY_P)
    await RenderingServer.frame_post_draw
    return atlas.hud.dialog == ""

func _record(atlas: Atlas, phase: String) -> bool:
    var hunt:=atlas.book.hunt
    var file:=phase+".png"
    if not _save_viewport(file): return false
    if _views.is_empty(): _first_frame=Engine.get_frames_drawn()
    _views.append({"file":file,"phase":phase,"frame":Engine.get_frames_drawn()-_first_frame,
        "tongues":hunt.proof_count(),"required":hunt.COUNT,
        "registered":hunt.stage!=Atlas.Journey.HuntContract.Stage.AVAILABLE,
        "has_notice":hunt.has_notice,"following":atlas.quarry.following,"coins":atlas.book.coins,
        "claimable":hunt.ready_to_claim(),"reward":hunt.REWARD,"kills":hunt.kills(),
        "hits":atlas.encounter.session.battle.hits.duplicate() if atlas.encounter else [],
        "winner":atlas.encounter.report.get("winner",-1) if atlas.encounter else -1})
    return true
