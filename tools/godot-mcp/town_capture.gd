extends "res://tools/godot-mcp/hunt_capture.gd"
## 沿用后台采集的目录检查、视口读回和输入。此入口从晴钟城开始，不预接委托。
const RankView := preload("res://scripts/march_garrison.gd")
const TOWN_SCENE := "res://scenes/town.tscn"
var _start_frame := 0
var _coins := 0

func _fail(reason: String) -> void:
    push_error("公会接取采集失败 " + reason)
    get_tree().quit(1)

func _run() -> void:
    var tree := get_tree()
    for i in 8:
        await tree.process_frame
    var atlas := tree.current_scene as Atlas
    if not atlas or atlas.scene_file_path != TOWN_SCENE or not atlas.start_in_town \
            or not atlas.inside or not atlas.room.is_empty() or atlas.start_at_hunt:
        _fail("没有从晴钟城的正常入口开始")
        return
    _coins = atlas.book.coins
    if not _valid_journey(atlas, false): return
    await RenderingServer.frame_post_draw
    if not _save_viewport("city.png"): return
    await tree.process_frame
    if not _click_hud(atlas.hud, "guild"): return
    if not await _arrived(atlas, ""): return
    if not _record(atlas, "hall"): return
    # 从门口点击一楼柜台左侧的任务板标签。
    await tree.process_frame
    if not _click_hud(atlas.hud, "notices"): return
    if not await _arrived(atlas, "notices"): return
    if not _record(atlas, "board"): return
    if not await _browse(atlas, "board_delivery"): return
    if not _record(atlas, "delivery"): return
    if not await _browse(atlas, "board_back"): return
    if not await _browse(atlas, "board_hunt"): return
    if not _record(atlas, "detail"): return
    # 取纸和登记各自只改变委托状态，两次操作都不应替玩家移动。
    var board: Vector2 = atlas.player
    await tree.process_frame
    if not _click_hud(atlas.hud, "take_notice"): return
    if not await _stay(atlas, board, ""): return
    if not _valid_journey(atlas, false, true): return
    await tree.process_frame
    if not _click_hud(atlas.hud, "serve"): return
    if atlas.destination != "serve" or atlas.path.is_empty():
        _fail("点击前台标记后没有步行前往登记")
        return
    if not await _arrived(atlas, "serve"): return
    var counter: Vector2 = atlas.player
    if not counter.is_equal_approx(Atlas.G.STOPS.serve[1]):
        _fail("登记面板没有在前台打开")
        return
    if not _record(atlas, "counter"): return
    await tree.process_frame
    if not _click_hud(atlas.hud, "hunt_accept"): return
    if not await _stay(atlas, counter, ""): return
    if not _record(atlas, "accepted"): return
    if not await _open_from_hud(atlas, counter): return
    await tree.process_frame
    _tap(KEY_P)
    if not await _stay(atlas, counter, "party"): return
    if not _record(atlas, "party"): return
    if not await _check_party_path(atlas, counter): return
    if not await _check_equipment(atlas, counter): return
    if not await _party_click(atlas, counter, "army"): return
    if not _regular_army(atlas): return
    await tree.process_frame
    _tap(KEY_ESCAPE)
    if not await _stay(atlas, counter, ""): return
    if not _save_viewport("party_exit.png"): return
    _views[-1]["party_path"].append("party_exit.png")
    if not await _walk_floor(atlas, counter): return
    if not await _run_army_review(atlas): return
    _report()

func _tray_view(atlas: Atlas, label: String, row: int, pick: Array[int]=[]) -> bool:
    var page:=atlas.hud.requests.dossier
    var grid:=page.squad
    var stage:=grid.stage
    var until:=Time.get_ticks_msec()+2200
    for i in 3: await RenderingServer.frame_post_draw
    while grid.in_transit() and Time.get_ticks_msec()<until: await RenderingServer.frame_post_draw
    if grid.in_transit() or stage.camera.projection!=Camera3D.PROJECTION_ORTHOGONAL or stage.stands.get_child_count()!=grid.results.size():
        _fail("立体阵台的正交镜头未停稳或阵台数不符")
        return false
    if grid.first_row!=row:
        _fail("%s 当前首行 %d，预期 %d"%[label,grid.first_row,row])
        return false
    for key: String in ["field","trays","models","jump_0","next_page","prev_page","filter_5","sort_2"]:
        if page.zones.has(key) or atlas.hud.actions.has(key):
            _fail("检阅仍保留常驻菜单或翻页入口 "+key)
            return false
    var by_unit: Dictionary[int,int]={}
    var points: Dictionary[int,Vector2]={}
    var start:=row*6
    for i in grid.results.size():
        var number:=grid.results[i].number
        var key:="unit_%d"%number
        var in_view:=i>=start and i<start+18
        if page.zones.has(key)!=in_view or atlas.hud.actions.has(key)!=in_view:
            _fail("%s 编队点击区与可见行不一致 "%label+key)
            return false
        if in_view: by_unit[number]=0
    for actor: RankView.Soldier in stage.ranks.get_children():
        if not stage.foot_visible(actor.global_position): continue
        var foot:=stage.camera.unproject_position(actor.global_position)
        var hits:=0
        for number: int in by_unit:
            if not page.zones["unit_%d"%number].has_point(foot): continue
            hits+=1
            by_unit[number]+=1
            points[number]=foot
        if hits!=1:
            _fail("阵台上的士兵脚点无法唯一选中 "+str(foot))
            return false
    var total:=0
    for unit in grid.results:
        if not by_unit.has(unit.number): continue
        total+=unit.total()
        if by_unit[unit.number]!=unit.total():
            _fail("阵台命中人数不符 "+str(by_unit))
            return false
    if stage.count_visible()!=total:
        _fail("阵台可见人数不符 "+str(total))
        return false
    if not _save_viewport(label+".png"): return false
    var eye:=stage.camera.global_transform
    _views[-1][label]={"companies":by_unit.size(),"visible":total,"camera":str(stage.camera.global_position),
        "angle":stage.camera.rotation_degrees.x,"projection":"orthogonal","first_row":grid.first_row,
        "units":by_unit.keys(),"selected":grid.selected.number if grid.selected else null}
    # 不经过队签或按钮中心，逐次点实际投影脚点。
    for number: int in pick:
        if not points.has(number):
            _fail("当前可见行缺少点兵样本 "+str(number))
            return false
        await get_tree().process_frame
        _click(page.to_global(points[number]))
        for i in 3: await RenderingServer.frame_post_draw
        if not grid.selected or grid.selected.number!=number or grid.in_transit() or not stage.camera.global_transform.is_equal_approx(eye):
            _fail("同屏点兵选错编队或镜头偏移 "+str(number))
            return false
    return true

func _run_army_review(atlas: Atlas) -> bool:
    var old := atlas.book.roster.snapshot()
    await get_tree().process_frame
    for down: bool in [true,false]:
        var event := InputEventKey.new()
        event.keycode=KEY_F7
        event.shift_pressed=true
        event.pressed=down
        get_tree().root.push_input(event,true)
    for i in 4: await RenderingServer.frame_post_draw
    var small:=atlas.hud.requests.dossier
    if small.squad.roster.strength()!=98 or small.squad.results.size()!=3:
        _fail("三队排练人数不符")
        return false
    if small.squad.selected or small.zones.has("split") or small.zones.has("merge"):
        _fail("三队排练打开时已预选部队或显示分合操作")
        return false
    if not await _tray_view(atlas,"army_three",0,[3,1]): return false
    var first_box: Rect2=small.zones["unit_1"]
    var small_hp:=small.squad.roster.snapshot()
    for key: String in ["split","amount_7","commit_split","merge","commit_merge"]:
        await get_tree().process_frame
        if not _click_hud(atlas.hud,key): return false
        for i in 3: await RenderingServer.frame_post_draw
        if small.zones.get("unit_1",first_box)!=first_box:
            _fail("部队格位在分合时变化")
            return false
        if key=="amount_7" and not _save_viewport("pick_seven.png"): return false
        if key=="commit_split":
            if small.squad.results.size()!=4 or small.squad.selected.total()!=7 or small.squad.roster.strength()!=98:
                _fail("调出七人后没有正确展示四队")
                return false
            if not await _tray_view(atlas,"army_four",0,[2,4]): return false
    if small.squad.roster.snapshot()!=small_hp or not _save_viewport("army_rejoined.png"):
        _fail("合并后伤情或人数变化")
        return false
    await get_tree().process_frame
    _tap(KEY_ESCAPE)
    for i in 2: await RenderingServer.frame_post_draw
    await get_tree().process_frame
    _tap(KEY_F7)
    for i in 5: await RenderingServer.frame_post_draw
    var grid := atlas.hud.requests.dossier.squad
    if not grid.review or not grid.is_visible_in_tree() or grid.roster.companies.size()!=42 \
            or grid.selected or small.zones.has("split") or small.zones.has("merge"):
        _fail("未打开独立的四十二队排练")
        return false
    var n := grid.roster.strength()
    var original:=grid.roster.snapshot()
    if not grid.stage or not grid.stage.camera.current or grid.stage.ranks.get_child_count()!=n:
        _fail("三维检阅未就绪")
        return false
    var first_eye:=grid.stage.camera.global_position
    var on_screen:=grid.stage.count_visible()
    var expected:=0
    for j in grid.PAGE: expected+=grid.results[j].total()
    if on_screen!=expected:
        _fail("默认阵台显示人数与首屏队伍不符")
        return false
    if not await _tray_view(atlas,"army_42",0): return false
    await get_tree().process_frame
    _tap(KEY_TAB)
    for i in 3: await RenderingServer.frame_post_draw
    if not grid.review or not grid.is_visible_in_tree() or grid.roster==atlas.book.roster \
            or small.zones.has("heroes") or small.zones.has("member_0") or grid.roster.snapshot()!=original:
        _fail("排练中按 Tab 误入正式名册或更改了编队")
        return false
    var first:=grid.stage.ranks.get_child(0) as RankView.Soldier
    var pose:=first.body.mesh
    var playing:=false
    await get_tree().process_frame
    if not _click_hud(atlas.hud,"unit_17"): return false
    for i in 5:
        await RenderingServer.frame_post_draw
        if first.body.mesh!=pose: playing=true
    if not grid.selected or grid.selected.number!=17 or grid.stage.ranks.get_child_count()!=n or not grid.stage.camera.global_position.is_equal_approx(first_eye):
        _fail("选中第十七队后编制或镜头发生变化")
        return false
    if not _save_viewport("inspection_unit_17.png"): return false
    if not await _tray_view(atlas,"inspection_trays",0,[6,17]): return false
    playing=playing or first.body.mesh!=pose
    var idle_count:=first.poses.frames.size()
    if not first.body.visible or idle_count<=1 or not playing:
        _fail("原分件待机未更新")
        return false
    await get_tree().process_frame
    _scroll(Vector2(400,400),1)
    for i in 2: await RenderingServer.frame_post_draw
    if not _save_viewport("inspection_moving.png"): return false
    if not await _tray_view(atlas,"inspection_page2",1,[7,24,17]): return false
    if grid.stage.camera.global_position.is_equal_approx(first_eye):
        _fail("滚轮后正交镜头没有随队列移动")
        return false
    await get_tree().process_frame
    _tap(KEY_PAGEUP)
    if not await _tray_view(atlas,"inspection_return",0): return false
    if not grid.stage.camera.global_position.is_equal_approx(first_eye):
        _fail("PageUp 未返回首屏")
        return false
    await get_tree().process_frame
    _tap(KEY_PAGEDOWN)
    if not await _tray_view(atlas,"army_page2",3): return false
    await get_tree().process_frame
    _tap(KEY_END)
    if not await _tray_view(atlas,"army_last",4): return false
    if not grid.selected or grid.selected.number!=17 or grid.roster.snapshot()!=original:
        _fail("滚动时切换队伍或修改了排练名册")
        return false
    for step: Array in [["unit_42","army_stats"],["split","army_split"],["plus",""],
            ["commit_split","army_split_done"],["merge",""],["unit_42","army_merge"],["commit_merge",""]]:
        await get_tree().process_frame
        if not _click_hud(atlas.hud,step[0]): return false
        if step[0]=="commit_split":
            if not await _tray_view(atlas,step[1],5): return false
            if not grid.selected or grid.selected.number!=43 or not small.zones.has("unit_43"):
                _fail("分出第 43 队后未定位到新队")
                return false
            continue
        for i in 3: await RenderingServer.frame_post_draw
        if step[1]!="" and not _save_viewport(step[1]+".png"): return false
    if not grid.selected or grid.selected.number!=42 or grid.roster.snapshot()!=original:
        _fail("末队合并后人数、伤情或选中对象发生变化")
        return false
    for step: Array in [["filter_5","army_injured"],["sort_2","army_sorted"]]:
        await get_tree().process_frame
        if step[0]=="filter_5":
            var motion:=InputEventMouseMotion.new()
            motion.position=small.to_global(small.zones.options.get_center())
            get_tree().root.push_input(motion,true)
        else:
            _tap(KEY_F)
        for i in 3: await RenderingServer.frame_post_draw
        if step[0]=="filter_5" and not _save_viewport("army_options.png"): return false
        await get_tree().process_frame
        if not _click_hud(atlas.hud,step[0]): return false
        if not await _tray_view(atlas,step[1],0): return false
        if grid.selected or grid.results.size()!=18:
            _fail("筛选排序后未清空选择或伤员编队数错误")
            return false
    if grid.roster.strength()!=n or grid.roster.companies.size()!=42 or grid.results[0].ready()!=0:
        _fail("分队、合并、筛选或重伤排序未保持排练编制")
        return false
    _views[-1]["review"]={"companies":42,"strength":n,"wounded":grid.results.size(),"rows":7,"visible_rows":3,
        "first_camera":str(first_eye),"soldiers_on_first_page":on_screen,"idle_poses":idle_count}
    await get_tree().process_frame
    _tap(KEY_ESCAPE)
    for i in 3: await RenderingServer.frame_post_draw
    if atlas.hud.dialog!="" or atlas.book.roster.snapshot()!=old:
        _fail("排练影响了正式旅程")
        return false
    return true

# 保持 _record 的七个主要阶段不变，入口、返回和试穿的全幅图另存。
func _regular_army(atlas: Atlas) -> bool:
    var page:=atlas.hud.requests.dossier
    var grid:=page.squad
    if atlas.hud.dialog!="party" or not grid.is_visible_in_tree() or grid.review or grid.selected \
            or grid.roster!=atlas.book.roster or not grid.stage or not grid.stage.camera.current \
            or grid.stage.count_visible()!=atlas.book.roster.strength() or not page.zones.has("unit_1") \
            or not page.zones.has("member_0") or not page.zones.has("member_1") or not page.zones.has("heroes"):
        _fail("正式队伍未显示本次旅程的阵台、人物入口或意外预选了部队")
        return false
    return true

func _open_from_hud(atlas: Atlas, counter: Vector2) -> bool:
    var page:=atlas.hud.requests.dossier
    var before:=atlas.book.roster.snapshot()
    if not _save_viewport("party_hud.png"): return false
    if not await _party_click(atlas,counter,"party") or not _regular_army(atlas): return false
    if not await _party_click(atlas,counter,"member_1"): return false
    if not page.figure.is_visible_in_tree() or page.member!=1 or not page.zones.has("close_party"):
        _fail("从编队直达同伴装备失败或缺少直接关闭按钮")
        return false
    await get_tree().process_frame
    if not _click_hud(atlas.hud,"close_party"): return false
    if not await _stay(atlas,counter,"") or not _valid_journey(atlas,true): return false
    if page.is_visible_in_tree() or atlas.book.roster.snapshot()!=before or not atlas.hud.actions.has("party"):
        _fail("二级页关闭后未回到原先的公会界面")
        return false
    return _save_viewport("party_close.png")

func _check_party_path(atlas: Atlas, counter: Vector2) -> bool:
    if not _regular_army(atlas): return false
    var page:=atlas.hud.requests.dossier
    var grid:=page.squad
    var roster:=atlas.book.roster
    var original:=roster.loadouts()
    var bag:=roster.gear.bag()
    var first: Rect2=page.zones.unit_1
    if not await _party_click(atlas,counter,"unit_1"): return false
    if grid.selected!=roster.companies[0] or not grid.is_visible_in_tree() or page.figure.visible \
            or not page.zones.has("close_party") or not page.zones.has("board_back") \
            or page.zones.has("split") or page.zones.has("merge") or page.zones.has("gear_equip"):
        _fail("点选一人盾卫队没有直接查看兵种或出现无效操作")
        return false
    if not _save_viewport("party_unit.png"): return false
    if not await _party_click(atlas,counter,"member_1"): return false
    if page.member!=1 or not page.figure.is_visible_in_tree() or not page.zones.has("bag_0"):
        _fail("进入同伴装备后人物或行囊不符")
        return false
    if not _save_viewport("party_member.png"): return false
    if not await _party_click(atlas,counter,"bag_0"): return false
    if page.selection!=bag[0] or not page.zones.has("gear_cancel") or roster.loadouts()!=original or roster.gear.bag()!=bag:
        _fail("试穿未进入预览或提前改变正式装备")
        return false
    if not _save_viewport("party_preview.png"): return false
    await get_tree().process_frame
    _tap(KEY_ESCAPE)
    if not await _stay(atlas,counter,"party"): return false
    if not page.selection.is_empty() or not page.figure.is_visible_in_tree() or page.member!=1 \
            or page.zones.has("gear_equip") or roster.loadouts()!=original or roster.gear.bag()!=bag:
        _fail("Esc 没有仅取消试穿并保留原装备")
        return false
    if not _save_viewport("party_cancel.png"): return false
    await get_tree().process_frame
    for down: bool in [true,false]:
        var right:=InputEventMouseButton.new()
        right.button_index=MOUSE_BUTTON_RIGHT
        right.position=page.to_global(Vector2(800,500))
        right.pressed=down
        get_tree().root.push_input(right,true)
    if not await _stay(atlas,counter,"party"): return false
    if not grid.is_visible_in_tree() or grid.selected!=roster.companies[0] or page.zones.get("unit_1")!=first:
        _fail("右键返回没有保留原编队选择和格位")
        return false
    if not _save_viewport("party_restored.png"): return false
    await get_tree().process_frame
    _tap(KEY_ESCAPE)
    if not await _stay(atlas,counter,"party") or not _regular_army(atlas): return false
    _views[-1]["party_path"]=["party_hud.png","party_close.png","party.png","party_unit.png",
        "party_member.png","party_preview.png","party_cancel.png","party_restored.png"]
    return true

func _check_equipment(atlas: Atlas, counter: Vector2) -> bool:
    # 装备操作属于同一处名册，保留后台入口既有的七个主视图。
    _views[-1]["equipment"] = []
    var gear := atlas.book.roster.gear
    var leader_shield := gear.equipped("guard_1", "shield")
    var old_shield := gear.equipped("guard_2", "shield")
    var expected_bag := gear.bag()
    if leader_shield == "" or old_shield == "" or leader_shield == old_shield:
        _fail("转交前两人没有各自的盾")
        return false
    if not await _party_click(atlas, counter, "member_0", "gear_hero"): return false
    var page:=atlas.hud.requests.dossier
    if page.member!=0 or not page.figure.is_visible_in_tree():
        _fail("从编队进入领队装备时显示对象不符")
        return false
    var leader := atlas.book.roster.player
    var before := atlas.book.roster.loadouts()
    var motion := InputEventMouseMotion.new()
    motion.position = page.to_global(page.NAMEPLATE.get_center())
    get_tree().root.push_input(motion,true)
    if not await _stay(atlas,counter,"party"): return false
    if page.hovered != "heritage":
        _fail("姓名栏未显示种族与起源来源")
        return false
    if not _save_viewport("hero_origin.png"): return false
    if not await _party_click(atlas,counter,"tab_stats"): return false
    motion.position = page.to_global(page.ATTRIBUTE_GRID.position + Vector2(97,196))
    get_tree().root.push_input(motion,true)
    if not await _stay(atlas,counter,"party"): return false
    if page.hovered != "灵巧":
        _fail("属性栏没有命中灵巧")
        return false
    if not _save_viewport("hero_attribute.png"): return false
    motion.position = page.to_global(page.zones.tab_skills.get_center())
    get_tree().root.push_input(motion,true)
    if not await _party_click(atlas, counter, "tab_skills"): return false
    if not await _party_click(atlas, counter, "skill_riposte"): return false
    if not _save_viewport("hero_jobs.png"): return false
    if not await _party_click(atlas, counter, "job_warrior"): return false
    if leader.main_job != "warrior" or page.figure.base_damage != before[leader.id].damage + 2.0:
        _fail("转职后，人物展示未应用战士属性")
        return false
    if not _save_viewport("hero_warrior.png"): return false
    if not await _party_click(atlas, counter, "job_adventurer"): return false
    if not await _party_click(atlas, counter, "tab_kit"): return false
    if atlas.book.roster.loadouts() != before:
        _fail("还原职业后，两人属性发生漂移")
        return false
    if not await _party_click(atlas, counter, "gear_give", "gear_given"): return false
    expected_bag.append(old_shield)
    if gear.equipped("guard_1", "shield") != "" or gear.equipped("guard_2", "shield") != leader_shield \
            or gear.bag() != expected_bag:
        _fail("转交后盾的持有人或卸下的盾数量不符")
        return false
    if not await _party_click(atlas, counter, "member_next", "gear_companion"): return false
    var candidate := expected_bag[0]
    var slot: String = gear.item(candidate).slot
    var replaced := gear.equipped("guard_2", slot)
    if not await _party_click(atlas, counter, "bag_0", "gear_preview"): return false
    if gear.bag() != expected_bag or gear.equipped("guard_2", slot) != replaced:
        _fail("查看行囊物品时已经换装")
        return false
    if not await _party_click(atlas, counter, "gear_equip", "gear_equipped"): return false
    expected_bag[0] = replaced
    if gear.equipped("guard_2", slot) != candidate or gear.bag() != expected_bag:
        _fail("罗恩换装后装备或行囊不符")
        return false
    if not await _party_click(atlas, counter, "board_back"): return false
    if not _save_viewport("gear_company.png"): return false
    if "gear_equip" in atlas.hud.actions or "gear_give" in atlas.hud.actions:
        _fail("普通兵显示了个人换装操作")
        return false
    if not await _party_click(atlas, counter, "heroes"): return false
    if page.squad.visible or page.figure.visible or not page.heroes[0].is_visible_in_tree() \
            or not page.heroes[1].is_visible_in_tree() or not page.zones.has("army"):
        _fail("英雄总览必须显示两名同行者并能回到真实军队")
        return false
    if not _save_viewport("party_heroes.png"): return false
    _views[-1]["party_path"].append("party_heroes.png")
    if not await _party_click(atlas, counter, "member_0"): return false
    for part in ["helmet","chest"]:
        if not await _party_click(atlas, counter, "slot_"+part): return false
        if not await _party_click(atlas, counter, "gear_remove", "gear_casual" if part=="chest" else ""): return false
    for id in ["kite_shield","crested_helm"]:
        var index := gear.bag().find(id)
        if not await _party_click(atlas, counter, "bag_%d" % index): return false
        if not await _party_click(atlas, counter, "gear_equip", "gear_alternate" if id=="crested_helm" else ""): return false
    var look: Dictionary = gear.loadouts()[atlas.book.roster.player.id]
    if look.chest != null or look.shield != 60 or look.armor != 2 or look.damage != 10:
        _fail("领队换备用装备后属性不符")
        return false
    return await _party_click(atlas, counter, "board_back", "gear_roster")

func _party_click(atlas: Atlas, counter: Vector2, action: String, phase := "") -> bool:
    await get_tree().process_frame
    if not _click_hud(atlas.hud, action): return false
    if not await _stay(atlas, counter, "party") or not _valid_journey(atlas, true): return false
    if action == "board_back" and "member_0" not in atlas.hud.actions:
        _fail("没有退回同行名册")
        return false
    if phase.is_empty(): return true
    var file := phase + ".png"
    if not _save_viewport(file): return false
    var gear := atlas.book.roster.gear
    _views[-1]["equipment"].append({"file":file, "action":action,
        "frame":Engine.get_frames_drawn() - _start_frame, "player":str(atlas.player),
        "leader_shield":gear.equipped("guard_1", "shield"),
        "companion_shield":gear.equipped("guard_2", "shield"),
        "companion_sword":gear.equipped("guard_2", "sword"), "bag":gear.bag()})
    return true

func _walk_floor(atlas: Atlas, counter: Vector2) -> bool:
    # 点一楼过道的空地，检验同伴页关闭后世界重新接收鼠标输入。
    await get_tree().process_frame
    var goal: Vector2 = counter + Vector2(1.4, 1.2)
    var point: Vector2 = atlas.camera.unproject_position(Vector3(goal.x, Atlas.G.FLOOR, goal.y))
    if not get_tree().root.get_visible_rect().has_point(point) or atlas.hud.hit(point) != "" \
            or atlas._pick(point) != "":
        _fail("柜台旁的行走检查点不在可点击的地面上")
        return false
    _click(point)
    if atlas.path.is_empty() or atlas.destination != "":
        _fail("关闭同伴页后点击地面没有自由行走")
        return false
    if not await _arrived(atlas, ""): return false
    if atlas.player.distance_to(goal) > .1:
        _fail("关闭同伴页后未到达点击的地面")
        return false
    if not _valid_journey(atlas, true): return false
    _views[-1]["walk_to"] = str(atlas.player)
    return _save_viewport("gear_walk.png")

func _stay(atlas: Atlas, spot: Vector2, dialog: String) -> bool:
    if not atlas.path.is_empty() or not atlas.destination.is_empty() or atlas.hud.dialog != dialog:
        _fail("操作后出现自动行走或面板不符，面板 %s，目的地 %s" % [atlas.hud.dialog, atlas.destination])
        return false
    if not await _arrived(atlas, dialog): return false
    if not atlas.player.is_equal_approx(spot):
        _fail("原地操作改变了队长的位置")
        return false
    return true

func _arrived(atlas: Atlas, dialog: String) -> bool:
    var deadline: int = Time.get_ticks_msec() + 20000
    var since: int = 0
    var frames: int = 0
    while Time.get_ticks_msec() < deadline:
        await RenderingServer.frame_post_draw
        if atlas.room != "guild" or atlas.hud.dialog != dialog or atlas.overview \
                or atlas.crossing != Atlas.Threshold.NONE or not atlas.path.is_empty() \
                or atlas.destination != "" or atlas.target.distance_to(atlas._focus()) > .005:
            frames = 0
            continue
        # 跟随镜头停止后再等半秒且至少四帧，让新页面和点击区域同时生效。
        if frames == 0: since = Time.get_ticks_msec()
        frames += 1
        if frames >= 5 and Time.get_ticks_msec() - since >= 500: return true
    _fail("步行或镜头未就绪，当前房间 %s，面板 %s，目的地 %s" % [
        atlas.room, atlas.hud.dialog, atlas.destination])
    return false

func _browse(atlas: Atlas, action: String) -> bool:
    await get_tree().process_frame
    var board: Vector2 = atlas.player
    if not _click_hud(atlas.hud, action): return false
    if not await _stay(atlas, board, "notices"): return false
    return _valid_journey(atlas, false)

func _valid_journey(atlas: Atlas, accepted: bool, has_notice: bool = false) -> bool:
    var book := atlas.book
    if get_tree().current_scene != atlas or not atlas.inside or atlas.encounter \
            or book.coins != _coins or book.stage != Atlas.Journey.Stage.AVAILABLE \
            or book.hunt.has_notice != has_notice or book.hunt.active() != accepted or book.hunt.kills() != 0 \
            or book.hunt.wounded() or book.hunt.healthy_count() != book.hunt.party.size() \
            or (not accepted and book.hunt.stage != Atlas.Journey.HuntContract.Stage.AVAILABLE):
        _fail("城镇、委托、金币或小队状态与接取步骤不符")
        return false
    return true

func _record(atlas: Atlas, phase: String) -> bool:
    if not _valid_journey(atlas, phase in ["accepted", "party"], phase == "counter"): return false
    if not atlas.camera.current or not atlas.hud.is_visible_in_tree() or atlas.hud.hud_hidden:
        _fail("当前视口缺少镜头或界面 " + phase)
        return false
    var file := phase + ".png"
    if not _save_viewport(file): return false
    if _views.is_empty(): _start_frame = Engine.get_frames_drawn()
    _views.append({"file":file, "phase":phase, "frame":Engine.get_frames_drawn() - _start_frame,
        "inside":atlas.inside, "room":atlas.room, "dialog":atlas.hud.dialog,
        "player":str(atlas.player), "camera":str(atlas.camera.global_transform),
        "actions":atlas.hud.actions.duplicate(), "coins":atlas.book.coins,
        "delivery_available":atlas.book.stage == Atlas.Journey.Stage.AVAILABLE,
        "has_notice":atlas.book.hunt.has_notice, "path_size":atlas.path.size(),
        "accepted":atlas.book.hunt.active(), "ready":atlas.book.hunt.healthy_count(),
        "party":atlas.book.hunt.party.duplicate()})
    return true
