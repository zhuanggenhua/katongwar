extends RefCounted
## 在同一 Atlas 实例内接取、行军、撤退、再战、回城，沿用地图回归的逐步行走方式。
const Atlas := preload("res://scripts/atlas/atlas.gd")
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const STEP := Atlas.HuntField.Battle.STEP
const Battle := Atlas.HuntField.Battle
const View := preload("res://scripts/march_fighter_view.gd")
var host: Atlas
var check: Callable
var _meadow_vertices := PackedVector3Array()
var _meadow_indices := PackedInt32Array()
var _meadow_plants: Dictionary = {}

func _walk(key: String) -> void:
    host.travel(Vector2.ZERO, key)
    _finish_walk()

func _finish_walk() -> void:
    for i in 1000:
        if host.march.choosing: host._march_action("direct")
        host._process(0.05)
        if host.path.is_empty() or host.encounter: break

func _guide(key: String, walk := true) -> void:
    # 只点右上角追踪栏，避免同名地点、蛙身或名字让按钮测试误通过。
    host._markers()
    await host.get_tree().process_frame
    await host.get_tree().process_frame
    var point := host.hud._hunt_box().end - Vector2(75, 24)
    check.call(host.hud.hit(point) == key, "追踪栏真实按钮 " + key)
    var event := InputEventMouseButton.new()
    event.position = point
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    host._unhandled_input(event)
    if walk: _finish_walk()

func _wait_for_trays() -> void:
    var grid:=host.hud.requests.dossier.squad
    var until:=Time.get_ticks_msec()+2000
    while grid.in_transit() and Time.get_ticks_msec()<until:
        await host.get_tree().process_frame
    check.call(not grid.in_transit(),"检阅镜头停靠后再点队伍")

func _tray_key(code: Key, shift: bool = false) -> void:
    var key:=InputEventKey.new()
    key.keycode=code
    key.shift_pressed=shift
    key.pressed=true
    host._unhandled_input(key)

func _tray_wheel(button: MouseButton) -> void:
    var mouse:=InputEventMouseButton.new()
    mouse.position=host.hud.requests.dossier.to_global(Vector2(800,500))
    mouse.button_index=button
    mouse.pressed=true
    host._unhandled_input(mouse)

func _drag_tray_scrollbar() -> void:
    var page:=host.hud.requests.dossier
    var grid:=page.squad
    var press:=InputEventMouseButton.new()
    press.position=page.to_global(grid.thumb().get_center())
    press.button_index=MOUSE_BUTTON_LEFT
    press.pressed=true
    host._unhandled_input(press)
    var motion:=InputEventMouseMotion.new()
    motion.button_mask=MOUSE_BUTTON_MASK_LEFT
    motion.position=page.to_global(grid.thumb().get_center()+Vector2(0,grid.TRACK.size.y/14.))
    host._unhandled_input(motion)
    check.call(is_equal_approx(grid.stage.offset,grid.STEP*.5) and page.zones.has("unit_1")
        and page.zones.has("unit_24") and is_equal_approx(page.zones.unit_1.size.y,grid.STEP*.5)
        and is_equal_approx(page.zones.unit_24.size.y,grid.STEP*.5),"拖到半行时首尾队伍命中区按可见高度裁切")
    motion.position=page.to_global(Vector2(grid.thumb().get_center().x,grid.TRACK.end.y-1.))
    host._unhandled_input(motion)
    press.pressed=false
    press.position=motion.position
    host._unhandled_input(press)

func _tray_option(key: String) -> void:
    var page:=host.hud.requests.dossier
    _tray_key(KEY_F)
    await _click(key)
    check.call(not page.zones.has(key) and page.squad.selected==null,"调整后收起菜单并清空选中 "+key)

# 按预期行号独立推导范围，避免镜头、点击区同时错一行却相互吻合。
func _check_trays(row: int) -> void:
    await _wait_for_trays()
    var page:=host.hud.requests.dossier
    var grid:=page.squad
    var start:=row*6
    var stop:=mini(start+18,grid.results.size())
    var feet: Dictionary[int,int]={}
    var total:=0
    var matches:=grid.first_row==row
    for i in grid.results.size():
        var unit:=grid.results[i]
        var in_view:=i>=start and i<stop
        if page.zones.has("unit_%d"%unit.number)!=in_view: matches=false
        if in_view:
            feet[unit.number]=0
            total+=unit.total()
    check.call(matches,"检阅第 %d 行起，只有可见队伍可点"%(row+1))
    check.call(grid.stage.count_visible()==total,"原分件人数等于当前三行各队实有人数之和")
    var unique:=true
    for soldier: Node3D in grid.stage.ranks.get_children():
        if not grid.stage.foot_visible(soldier.global_position): continue
        var anchor:=grid.stage.camera.unproject_position(soldier.global_position)
        var hits:=0
        for number: int in feet:
            var box: Rect2=page.zones.get("unit_%d"%number,Rect2())
            if box.has_point(anchor):
                feet[number]+=1
                hits+=1
        if hits!=1: unique=false
    check.call(unique,"每名可见士兵脚点只命中一个阵台")
    for i in range(start,stop):
        var unit:=grid.results[i]
        check.call(feet[unit.number]==unit.total(),"第 %d 队脚点均在本队阵台点击区"%unit.number)

func _click(key: String) -> void:
    if key.begins_with("unit_"): await _wait_for_trays()
    host._markers()
    await host.get_tree().process_frame
    await host.get_tree().process_frame
    var index := host.hud.actions.find(key)
    check.call(index >= 0, "当前面板有按钮 " + key)
    if index < 0: return
    var mouse := InputEventMouseButton.new()
    mouse.button_index = MOUSE_BUTTON_LEFT
    mouse.pressed = true
    mouse.position = host.hud.targets[index].get_center()
    check.call(host.hud.hit(mouse.position) == key, "实际点击区域可用 " + key)
    host._unhandled_input(mouse)

func _wait_for_encounter() -> bool:
    for i in 400:
        if host.encounter: break
        host._process(0.05)
    check.call(host.encounter != null, "实际接触后进入野战")
    if not host.encounter: return false
    check.call(host.encounter.session.started, "GF 遭遇会话已就绪")
    if not host.encounter.session.started: return false
    host.encounter.set_physics_process(false)
    return true

func _return() -> void:
    var field := host.encounter
    var point := host.player
    var clock := host.march.clock
    var key := InputEventKey.new()
    key.pressed = true
    key.keycode = KEY_ENTER
    host._unhandled_input(key)
    check.call(not host.encounter and host.camera.current and host.hud.visible and host.region.visible
        and host.camera.get_node("Outline").visible, "返回行军镜头、河谷地形、描边和操作界面")
    check.call(host.player == point and host.march.clock == clock and host.path.is_empty(), "交会位置不变且没有旧目的地")
    await host.get_tree().process_frame
    await host.get_tree().process_frame
    check.call(not is_instance_valid(field), "离场后释放战场、动画和 GF 会话")

func _full_battle() -> bool:
    var field := host.encounter
    for i in 1800:
        field._physics_process(STEP)
        if not field.report.is_empty(): break
    check.call(not field.report.is_empty(), "战斗结束出现结算")
    return not field.report.is_empty()

func _check_dossier() -> void:
    var roster := host.book.roster
    var gear := roster.gear
    var original := roster.loadouts()
    var initial_bag := gear.bag()
    var ledger := host.hud.requests
    var page := ledger.dossier
    var grid := page.squad
    var position := host.player
    var standing := host.indoor_cast.idle
    var original_party := roster.snapshot()
    var guard_cell: Rect2 = page.zones.get("unit_1", Rect2())
    check.call(grid.is_visible_in_tree() and grid.roster == roster and not grid.review and not grid.selected
        and grid.stage.count_visible() == roster.strength() and guard_cell.has_area()
        and page.zones.has("board_back") and not page.zones.has("close_party"),
        "正式队伍从当前旅程的未选中总览开始，右上角仅有关闭入口")
    await _click("unit_1")
    check.call(grid.is_visible_in_tree() and grid.selected == roster.companies[0] and not page.figure.visible
        and grid.state == page.Roll.State.LIST and page.zones.has("close_party") and page.zones.has("board_back")
        and not page.zones.has("details") and not page.zones.has("split") and not page.zones.has("merge")
        and not page.zones.has("bag_0"), "一人盾卫队点选即显示兵种，不提供二次展开、分合或个人换装")
    await _click("member_1")
    check.call(page.member == 1 and page.figure.visible and not page.squad.visible and not page.heroes[0].visible,
        "同伴进入个人装备，隐藏总览和军队")
    check.call(page.ValleyUI.health_text(0.001) == "<0.01" and page.ValleyUI.health_text(0.) == "0"
        and page.ValleyUI.health_text(24.5) == "24.5", "名册和战场保留非零生命，不误写为重伤")
    await _click("tab_stats")
    var inspect := InputEventMouseMotion.new()
    inspect.position = page.to_global(page.ATTRIBUTE_GRID.get_center())
    host._unhandled_input(inspect)
    await host.get_tree().process_frame
    await host.get_tree().process_frame
    check.call(page.hovered == "智力" and page.figure.visible, "悬停属性检查来源，保持在成员页")
    await _click("tab_skills")
    check.call(page.zones.has("job_guardian") and page.zones.has("skill_cover") and not page.zones.has("job_secondary")
        and not page.zones.has("bag_0"), "同页选择职业及专长，隐藏无关的背包操作")
    await _click("skill_heavy")
    check.call(not page.zones.has("learn_skill"), "未达条件的重盾教习可查但不可学")
    await _click("skill_cover")
    check.call(page.zones.has("learn_skill") and roster.companion.specialty=="", "查看专长不消耗技能点")
    inspect.position = page.to_global(page.zones.job_guardian.get_center())
    host._unhandled_input(inspect)
    await host.get_tree().process_frame
    await host.get_tree().process_frame
    _tray_key(KEY_ENTER)
    check.call(page.hovered=="job_guardian" and roster.companion.skill_points==1
        and roster.companion.specialty=="", "预览别的职业时不可通过回车误学已选专长")
    await _click("job_guardian")
    check.call(roster.companion.main_job=="guardian" and roster.companion.profession_skill=="brace"
        and page.figure.max_health == 115.0 and roster.player.stats.health == 105.0, "护卫改变职业招式和体质，领队没有变化")
    await _click("member_prev")
    check.call(page.section=="skills" and page.zones.has("job_scout") and not page.zones.has("job_guardian"),
        "保持技能页并按人切换已学职业")
    await _click("member_next")
    await _click("job_adventurer")
    await _click("tab_kit")
    check.call(roster.loadouts() == original and roster.snapshot() == original_party, "换回原职业，装备和伤势未变")
    await _click("bag_0")
    check.call(page.figure.base_damage == 16. and roster.loadouts() == original
        and gear.bag() == initial_bag, "预览改变角色展示，但不改变装备归属")
    await _click("gear_cancel")
    check.call(page.figure.base_damage == 13. and page.selection.is_empty(), "取消试穿还原预览")
    await _click("member_prev")
    await _click("slot_helmet")
    await _click("gear_remove")
    check.call(not page.figure.get_node("Visual/Body/Head/Helmet").visible
        and page.figure.get_node("Visual/Body/Head/Hair").visible, "卸盔显示头发")
    await _click("board_back")
    check.call(page.heroes[0].visible and not page.get_node("Guard1/Visual/Body/Head/Helmet").visible,
        "返回名册更新领队缩略图")
    check.call(page.squad.visible and page.heroes[0].visible and page.heroes[1].visible and not page.figure.visible and not page.zones.has("gear_give"),
        "返回同屏编队页，没有普通兵个人换装操作")
    check.call(grid.selected == roster.companies[0] and page.zones.get("unit_1") == guard_cell
        and page.zones.has("close_party") and not page.zones.has("bag_0"),
        "从编队直达同伴装备并切换角色，返回仍选中原阵台")
    _tray_key(KEY_ESCAPE)
    check.call(grid.is_visible_in_tree() and not grid.selected and page.zones.get("unit_1") == guard_cell
        and not page.zones.has("close_party") and host.hud.dialog == "party",
        "从兵种详情按 Esc 仅取消选中，保留编队总览")
    await _click("heroes")
    check.call(not page.squad.visible and page.heroes[0].visible,"英雄装备总览仍可查看")
    await _click("army")
    check.call(page.squad.visible and page.squad.state==page.Roll.State.LIST,"英雄页可返回编队")
    page.squad.bind(Roster.new(0),page.font,page._ink)
    page.act("army")
    check.call(not page.zones.has("split") and not page.zones.has("merge") and page.squad.results.is_empty(),"空编制不显示虚构的兵员和命令")
    await _click("board_back")
    check.call(host.hud.dialog.is_empty() and not ledger.visible and host.indoor_cast.idle != standing
        and host.travelers.idle == host.indoor_cast.idle and host.residents.moving == host.indoor_cast.moving,
        "总览右上角关闭，同步城内、公会、河谷的角色")
    standing = host.indoor_cast.idle
    _tray_key(KEY_C)
    await _click("member_0")
    await _click("tab_skills")
    await _click("job_warrior")
    await _click("close_party")
    check.call(host.indoor_cast.idle == standing and roster.player.main_job == "warrior",
        "仅改职业保留城内、河谷已有的行军动画")
    _tray_key(KEY_C)
    await _click("member_0")
    await _click("tab_skills")
    await _click("job_adventurer")
    await _click("close_party")
    _tray_key(KEY_F7, true)
    var initial_cells: Array=[page.zones.unit_1,page.zones.unit_2,page.zones.unit_3]
    var original_three:=grid.roster.snapshot()
    check.call(grid.stage.stands.get_child_count()==3 and grid.stage.count_visible()==98 and not page.zones.has("unit_4"),
        "小编制完整显示三队九十八人，空位不可点击")
    check.call(grid.selected==null and not page.zones.has("split") and not page.zones.has("merge"),"小编制不预选部队")
    await _click("unit_1")
    await _click("split")
    var archer:=grid.stage.ranks.get_child(42).get_node("Body") as MeshInstance3D
    check.call(archer.material_override!=null,"分队时只将不可操作的其他分件队伍淡化")
    check.call(not page.zones.has("field") and not page.zones.has("trays"),"分队时没有多余的检阅视图切换")
    await _click("details")
    check.call(archer.material_override==null and grid.roster.snapshot()==original_three,"取消分队还原分件颜色和编制")
    await _click("split")
    check.call(archer.material_override!=null,"再次分队重新标识不可操作的编队")
    await _click("amount_7")
    await _click("commit_split")
    check.call(archer.material_override==null,"确认拆分后恢复其他阵台的角色材质")
    check.call(grid.selected.total()==7 and page.zones.has("unit_4") and initial_cells==[page.zones.unit_1,page.zones.unit_2,page.zones.unit_3],"三队变四队原有三格固定")
    check.call(grid.stage.stands.get_child_count()==4 and grid.stage.count_visible()==98,"拆分后的四队全部入镜，仍为九十八人")
    await _click("merge")
    check.call(grid.candidate.number==1 and page.zones.has("commit_merge"),"唯一同兵种目标自动预选")
    await _click("details")
    check.call(grid.roster.companies.size()==4 and grid.selected.number==4,"取消合并原位返回")
    await _click("merge")
    await _click("commit_merge")
    check.call(grid.roster.snapshot()==original_three and grid.roster.companies.size()==3,"三队分合前后伤情一致")
    _tray_key(KEY_ESCAPE)
    check.call(host.hud.dialog.is_empty() and not ledger.visible, "小编制排练选中编队时按 Esc 直接退出")
    _tray_key(KEY_F7)
    var n := grid.roster.strength()
    var before := grid.roster.snapshot()
    var rehearsal := grid.roster
    _tray_key(KEY_TAB)
    check.call(grid.is_visible_in_tree() and grid.review and grid.roster == rehearsal and rehearsal != roster
        and not page.figure.visible and not page.zones.has("heroes") and not page.zones.has("member_0")
        and not page.zones.has("member_1") and roster.snapshot() == original_party,
        "F7 排练按 Tab 仍留在排练阵台，不显示正式人物和装备入口")
    check.call(grid.selected==null and not page.zones.has("split") and not page.zones.has("merge"),"初次检阅不预选部队")
    for key: String in ["jump_0","next_page","prev_page","sort_2","filter_5"]:
        check.call(not page.zones.has(key),"总览没有常驻控件 "+key)
    check.call(grid.results.size()==42 and grid.first_row==0 and page.zones.has("unit_18") and not page.zones.has("unit_19"),
        "四十二队独立编号，首屏十八队")
    check.call(not page.heroes[0].visible and not page.heroes[1].visible and grid.stage.ranks.get_child_count()==n,
        "检阅场只排普通兵，每名士兵有独立三维节点")
    check.call(not page.zones.has("field") and not page.zones.has("trays") and not page.zones.has("models"),
        "检阅仅有立体阵台，未保留旧视图切换入口")
    var first_eye:=grid.stage.camera.global_transform
    var first_cell: Rect2=page.zones["unit_1"]
    check.call(grid.stage.camera.projection==Camera3D.PROJECTION_ORTHOGONAL and first_cell.size==page.zones["unit_13"].size,
        "正交镜头下首排和末排的阵台可点击区域等大")
    check.call(grid.stage.count_visible()==201 and page.zones.has("unit_18") and not page.zones.has("unit_19"),
        "首屏正好容纳第 1 至 18 队的 201 名分件兵")
    var point_at:=InputEventMouseMotion.new()
    for center: Vector2 in [page.zones.options.get_center(),Vector2(450,42),Vector2(1220,38),first_cell.get_center()]:
        point_at.position=page.to_global(center)
        host._unhandled_input(point_at)
        check.call(page.zones.has("sort_2")==(not first_cell.has_point(center)),"标题直达筛选和排序，经过空隙保留，移出收起")
    _tray_key(KEY_RIGHT)
    check.call(grid.selected!=null and grid.selected.number==1,"未选中时方向键从首队起")
    _tray_key(KEY_DOWN)
    check.call(grid.selected!=null and grid.selected.number==7,"向下选中同列下一队")
    await _click("unit_6")
    check.call(grid.selected!=null and grid.selected.number==6,"首排阵台可直接选中")
    await _click("unit_6")
    check.call(grid.selected==null and not page.zones.has("split") and not page.zones.has("merge"),
        "再次点选回到总览，分合操作同时收起")
    await _click("unit_17")
    check.call(grid.selected.number==17 and grid.stage.stands.get_child_count()==42,"选择末排阵台保留完整四十二队")
    check.call(not grid.in_transit() and grid.stage.camera.global_transform.is_equal_approx(first_eye)
        and page.zones["unit_1"]==first_cell,"同页换队不移动镜头和点击区")
    await _check_trays(0)
    await _tray_option("sort_2")
    check.call(grid.results[0].number==32 and grid.results[0].ready()==0,"按伤员数降序后第 32 队排在首位")
    await _tray_option("filter_5")
    check.call(grid.results.size()==18 and grid.results[0].number==32,"只看含伤员的 18 支编队")
    _tray_wheel(MOUSE_BUTTON_WHEEL_DOWN)
    await _check_trays(0)
    await _tray_option("filter_0")
    await _tray_option("sort_0")
    await _click("unit_17")
    _tray_wheel(MOUSE_BUTTON_WHEEL_DOWN)
    await _check_trays(1)
    check.call(page.zones.get("unit_7")==first_cell and grid.selected.number==17
        and not grid.stage.camera.global_transform.is_equal_approx(first_eye),"滚轮一步前进一行，保留原队选择")
    _tray_wheel(MOUSE_BUTTON_WHEEL_UP)
    await _wait_for_trays()
    check.call(grid.first_row==0 and grid.stage.camera.global_transform.is_equal_approx(first_eye),"向上滚动返回首行")
    _tray_key(KEY_PAGEDOWN)
    await _wait_for_trays()
    check.call(grid.first_row==3 and grid.selected.number==17 and page.zones.get("unit_19")==first_cell,
        "向下翻三行，选中的队伍离开画面也不自动切队")
    await _click("unit_36")
    check.call(grid.selected.number==36 and grid.first_row==3,"滚动后末排点选不跳动")
    _tray_key(KEY_PAGEUP)
    await _wait_for_trays()
    check.call(grid.first_row==0 and grid.selected.number==36,"向上翻三行，选择不变")
    _tray_key(KEY_END)
    await _check_trays(4)
    check.call(page.zones.get("unit_25")==first_cell and grid.roster.snapshot()==before,"沉底显示 25 至 42 队，浏览不修改名册")
    _tray_key(KEY_HOME)
    await _wait_for_trays()
    check.call(grid.first_row==0 and grid.stage.camera.global_transform.is_equal_approx(first_eye)
        and page.zones.get("unit_1")==first_cell,"返回首行后镜头和点击区归位")
    _drag_tray_scrollbar()
    await _check_trays(4)
    check.call(grid.selected!=null and grid.selected.number==36,"拖曳滚动条到底部仍保留选择")
    await _click("unit_42")
    check.call(grid.first_row==4 and grid.selected.number==42,"沉底后可选最后一队")
    await _click("split")
    await _click("commit_split")
    check.call(grid.selected.number==43 and grid.roster.strength()==n and grid.roster.companies.size()==43
        and page.zones.has("unit_43") and not grid.in_transit(),"分队保留人数并立即定位新队")
    await _check_trays(5)
    await _click("merge")
    check.call(not page.zones.has("unit_43") and grid.results.all(func(u: Roster.Company) -> bool: return not page.zones.has("unit_%d"%u.number) or u.stats==grid.selected.stats),"合并只能选择同兵种其他队")
    await _click("unit_42")
    await _click("commit_merge")
    check.call(grid.selected.number==42 and grid.roster.snapshot()==before,"合并回原队后全部生命记录保持不变")
    await _check_trays(4)
    await _tray_option("filter_5")
    await _tray_option("sort_2")
    check.call(grid.results[0].ready()==0 and grid.results.all(func(u: Roster.Company) -> bool: return u.injured()>0),"筛出有伤员的编队并按伤员人数排序")
    check.call(roster.strength()==1 and roster!=grid.roster,"排练不覆盖当前旅程")
    var counts := grid.roster.snapshot()
    check.call(counts.guard_3==Roster.GUARD.health*.5 and counts.guard_4==0. and counts.guard_5==Roster.GUARD.health,
        "一队原有轻伤、重伤各一，战报第五位仍健康")
    counts.guard_5=0.
    counts.guard_11=10.
    grid.roster.apply_validated(counts)
    var first := grid.roster.companies[0]
    var second := grid.roster.companies[1]
    check.call(first.incapacitated()==2 and second.injured()==1,"跨编队按阵位回写伤情")
    var reserve := grid.roster.split(first,first.total()-1)
    check.call(first.incapacitated()==1 and reserve.incapacitated()==1 and reserve.injured()==2,
        "分队不丢失轻伤或重伤成员")
    check.call(not grid.roster.merge(first,second) and grid.roster.merge(reserve,first) and first.incapacitated()==2 and first.injured()==3,
        "拒绝跨兵种合并，合并原队保留每档伤势")
    grid.roster.heal()
    check.call(not grid.roster.wounded() and grid.roster.ready()==n+2,"全军治疗不改变编队规模")
    _tray_key(KEY_ESCAPE)
    check.call(host.hud.dialog.is_empty() and not ledger.visible and roster.snapshot() == original_party,
        "退出大编制排练后保留正式旅程的伤势和人数")
    await _click("party")
    check.call(grid.is_visible_in_tree() and grid.roster == roster and not grid.review and not grid.selected
        and page.zones.get("unit_1") == guard_cell, "重新点击队伍按钮回到正式阵台，不沿用排练名册和选择")
    await _click("heroes")
    await _click("quick_helmet")
    check.call(page.figure.visible and page.slot=="helmet" and page.member==0,"总览头盔直达领队的头部装备槽")
    await _click("bag_%d" % initial_bag.size())
    await _click("gear_equip")
    await _click("board_back")
    check.call(page.heroes[0].is_visible_in_tree() and not grid.visible and not page.figure.visible
        and page.zones.has("army") and page.zones.has("quick_helmet"),
        "从角色名册进入的装备页按返回回到名册")
    _tray_key(KEY_ESCAPE)
    check.call(host.hud.dialog == "party" and grid.is_visible_in_tree() and grid.roster == roster
        and not grid.selected and page.zones.has("unit_1") and not page.zones.has("quick_helmet"),
        "从角色名册按 Esc 回到队伍总览")
    check.call(roster.loadouts() == original and gear.bag() == initial_bag and host.player == position
        and host.path.is_empty(), "重开名册可以从行囊取回原盔，原地操作不移动")

func run(atlas: Atlas, verify: Callable) -> void:
    host = atlas
    check = verify
    var hunt := host.book.hunt
    var coins := host.book.coins
    var delivery := host.book.stage
    check.call(host.inside and not host.quarry_body.visible and not hunt.active(), "城内不显示野外蛙群")
    await _unregistered_quarry(atlas.get_tree())
    _walk("guild")
    _walk("notices")
    var board_pos := host.player
    check.call(host.hud.dialog == "notices" and host.hud.requests.page == Atlas.HUD.Requests.Page.BOARD,
        "走到任务板，先看张贴的委托")
    host._action("hunt_accept")
    check.call(not hunt.has_notice and not hunt.active() and host.hud.dialog == "notices",
        "任务板不能直接登记讨伐")
    var keyboard := InputEventKey.new()
    keyboard.pressed = true
    keyboard.keycode = KEY_RIGHT
    host._unhandled_input(keyboard)
    keyboard.keycode = KEY_ENTER
    host._unhandled_input(keyboard)
    check.call(host.hud.requests.page == Atlas.HUD.Requests.Page.DELIVERY and host.book.stage == delivery,
        "方向键选择与回车查看不误接送货")
    keyboard.keycode = KEY_ESCAPE
    host._unhandled_input(keyboard)
    check.call(host.hud.dialog == "notices" and host.hud.requests.page == Atlas.HUD.Requests.Page.BOARD,
        "从送货详情退回任务板")
    host._unhandled_input(keyboard)
    check.call(host.hud.dialog.is_empty() and not host.hud.requests.visible and host.path.is_empty()
        and host.player.is_equal_approx(board_pos), "离开任务板仍停在原地")
    _walk("notices")
    await _click("board_delivery")
    check.call(host.hud.requests.page == Atlas.HUD.Requests.Page.DELIVERY and not hunt.has_notice,
        "点击送货单只打开麦风急送详情")
    await _click("board_back")
    await _click("board_hunt")
    check.call(host.hud.requests.page == Atlas.HUD.Requests.Page.HUNT and not hunt.has_notice,
        "阅读讨伐详情不自动取纸")
    host._action("hunt_accept")
    check.call(not hunt.active() and not hunt.has_notice and host.hud.dialog == "notices",
        "讨伐详情也不能越过前台登记")
    await _click("take_notice")
    check.call(hunt.has_notice and not hunt.active() and hunt.can_fight()
        and host.book.stage == delivery and host.book.coins == coins, "拿到委托单，尚未接下讨伐")
    check.call(host.hud.dialog.is_empty() and not host.hud.requests.visible and host.path.is_empty()
        and host.destination.is_empty() and host.player.is_equal_approx(board_pos), "取纸后留在板前，自由行动")
    _walk("notices")
    var bills:=host.hud.requests
    check.call(not bills.papers[0].visible and bills.papers[1].visible, "已经拿走的委托不会再挂在板上")
    host._action("board_hunt")
    check.call(bills.page==Atlas.HUD.Requests.Page.BOARD, "取纸后没有可重复打开的隐藏按钮")
    host._action("board_back")
    await _click("party")
    host._process(.016)
    check.call(hunt.has_notice and not hunt.active() and bills.dossier.is_visible_in_tree() and bills.dossier.heroes[0].visible and not host.active.hero.visible,
        "登记前可从公会队伍按钮查看名册，遮挡高亮不穿透队伍页")
    await _click("member_0")
    check.call(bills.dossier.figure.is_visible_in_tree() and bills.dossier.member == 0,
        "队伍总览的领队入口直达本人装备")
    await _click("close_party")
    check.call(not bills.visible and host.hud.dialog.is_empty() and host.player.is_equal_approx(board_pos)
        and hunt.has_notice and not hunt.active(), "装备页右上角可直接关闭队伍并留在任务板前")
    _walk("serve")
    check.call(bills.papers[0].visible and not bills.papers[0].shade.visible, "柜台展示携带的委托单")
    host._action("cancel")
    check.call(hunt.has_notice and not hunt.active() and not bills.papers[0].visible and host.path.is_empty(),
        "柜台告辞后保留手里的委托单，尚未接取")
    _walk("serve")
    var desk_pos := host.player
    check.call(host.hud.dialog == "serve" and hunt.has_notice and not hunt.active()
        and not desk_pos.is_equal_approx(board_pos), "自行走到前台，手中的委托单尚未登记")
    await _click("hunt_accept")
    check.call(hunt.active() and not hunt.has_notice and host.book.stage == delivery and host.book.coins == coins,
        "前台登记收走委托单，讨伐与送货独立")
    check.call(host.hud.dialog.is_empty() and host.path.is_empty() and host.destination.is_empty()
        and host.player.is_equal_approx(desk_pos), "登记结束留在前台，不自动出发")
    check.call(bills.papers[0].visible and bills.papers[0].transform.is_equal_approx(bills.papers[0].pin),
        "登记后由柜台将已受理的公示挂回原位")
    keyboard.keycode = KEY_P
    host._unhandled_input(keyboard)
    check.call(host.hud.dialog == "party" and host.hud.requests.visible, "P 独立查看队伍")
    keyboard.keycode = KEY_ESCAPE
    host._unhandled_input(keyboard)
    check.call(host.hud.dialog.is_empty() and not host.hud.requests.visible and host.path.is_empty()
        and host.destination.is_empty() and host.player.is_equal_approx(desk_pos) and hunt.active(),
        "关闭队伍不改变位置和委托")
    await _guide("party", false)
    check.call(host.hud.dialog == "party" and host.path.is_empty() and host.player.is_equal_approx(desk_pos),
        "追踪栏可直接查看同伴，不会带队离开公会")
    await _check_dossier()
    host._unhandled_input(keyboard)
    check.call(host.hud.dialog.is_empty() and not bills.visible and host.path.is_empty()
        and host.player.is_equal_approx(desk_pos) and hunt.active(), "从队伍总览再按 Esc，退出到原柜台位置")
    _walk("exit")
    check.call(host.room.is_empty() and host.inside, "出公会后仍在城内")
    await _guide("gate")
    check.call(host.hud.dialog == "gate", "追踪栏沿街道抵达南门并保留出城确认")
    host._action("confirm")
    check.call(not host.inside and host.quarry.pursuit.pos.is_finite(), "南门出城，目标进入行军时间轴")
    host.march.paused = true
    await _guide("hunt_route", false)
    var start := host.player
    host._process(3.)
    check.call(not host.encounter and host.player == start and not host.path.is_empty(),
        "暂停时只规划路线，寻路与发现均不记击杀")
    host.march.paused = false
    host.march.rate = 2.
    var route := host.path.duplicate()
    var clock := host.march.clock
    _tray_key(KEY_C)
    host._process(.5)
    check.call(bills.dossier.squad.is_visible_in_tree() and bills.dossier.squad.roster == host.book.roster
        and not bills.dossier.squad.selected and host.march.clock == clock and host.player == start
        and host.quarry.following and host.path == route, "追踪途中 C 打开正式队伍，冻结时钟且保留路线")
    _tray_key(KEY_C)
    check.call(host.hud.dialog.is_empty() and not bills.visible and host.march.clock == clock
        and host.player == start and host.path == route and host.quarry.following and not host.march.paused,
        "再次按 C 原地退出，延续原追踪和行军状态")
    var plotted := host.path[-1]
    var updated := false
    for i in 80:
        host._process(.025)
        if host.encounter: break
        if not host.path.is_empty() and host.path[-1] != plotted:
            updated = true
            break
    check.call(updated and host.quarry.following and host.sight.sees(host.quarry.pursuit.pos)
        and host.path[-1].distance_to(host.quarry.pursuit.pos) < Atlas.Terrain.STEP,
        "主动追踪时按新发现的坐标修正落点")
    if not _wait_for_encounter(): return
    var field := host.encounter
    var frozen := host.march.clock
    var spot := host.player
    _check_field(field)
    host._process(30.)
    check.call(spot.distance_to(host.quarry.pursuit.pos) <= Atlas.ValleyMarch.REACH,
        "快进接触不穿过目标")
    check.call(host.march.clock == frozen and host.player == spot and not host.hud.visible
        and not host.travelers.visible and not host.quarry_body.visible, "野战冻结区域并隐藏大地图角色")
    var key := InputEventKey.new()
    key.pressed = true
    key.keycode = KEY_SPACE
    host._unhandled_input(key)
    field._physics_process(1.)
    check.call(field.session.battle.frame == 0, "战斗暂停不触发大地图空格操作")
    host._unhandled_input(key)
    for i in 1600:
        field._physics_process(STEP)
        if field.session.battle.roster.opposition.troop.living_count() < hunt.COUNT: break
    field.retreat()
    check.call(field.report.winner == -1 and hunt.kills() == 0 and hunt.proof_count()==0
        and field.info.text.contains(hunt.PROOF_NAME), "撤退时预览本场掉落，返回前不改旅程")
    await _return()
    check.call(hunt.active() and hunt.kills() > 0 and hunt.proof_count()==hunt.kills() and hunt.wounded(),
        "撤退保留伤势，每只击杀带回一条巨蛙舌")
    var prior := hunt.kills()
    host._process(10.)
    check.call(not host.encounter and hunt.kills() == prior, "停在交会处不被重复拉回战斗")
    host._march_action("hunt_route")
    if not _wait_for_encounter(): return
    check.call(host.encounter.session.battle.actors.size() == hunt.healthy_count() + hunt.COUNT - prior,
        "战后再入只部署存活双方")
    if not _full_battle(): return
    await _return()
    check.call(hunt.ready_to_claim() and hunt.proof_count()==hunt.COUNT
        and host.book.coins == coins and not host.quarry_body.visible, "再战不重发掉落，凭证齐全但金币不变")
    host._process(15.)
    check.call(not host.encounter and not host.hud.quarry_point.is_finite(), "清除后不再触发")
    await _guide("city")
    host._action("confirm")
    await _guide("guild")
    await _guide("serve")
    check.call(host.hud.dialog == "serve", "沿原行走入口返回公会受理台")
    await _click("hunt_claim")
    _walk("serve")
    host._action("hunt_claim")
    check.call(host.book.coins == coins + hunt.REWARD and host.book.stage == delivery, "报酬只领取一次，原委托不变化")
    host._action("hunt_heal")
    check.call(not hunt.wounded(), "负伤队伍可在前台恢复")
    await _defeat(atlas.get_tree())
    var input_enabled := atlas.is_processing_unhandled_input()
    atlas.set_process_unhandled_input(false)
    await _rehearsal(atlas.get_tree())
    atlas.set_process_unhandled_input(input_enabled)

func _unregistered_quarry(tree: SceneTree) -> void:
    var original := host
    # 分别从新旅程开始，避免把上一场的追踪意图或撤退保护带入路过测试。
    for click_frog: bool in [true, false]:
        host = preload("res://scenes/atlas.tscn").instantiate() as Atlas
        tree.root.add_child(host)
        host.set_process(false)
        if not click_frog:
            host._process(10.)
            check.call(not host.encounter and not host.hud.quarry_alert
                and host.quarry.pursuit.state == Atlas.ValleyMarch.Pursuit.State.PATROL,
                "开局停在路上看见巨蛙，不会立即引发追击")
            host._switch(false, Vector2(-2., 10.))
        var hunt := host.book.hunt
        var start := host.quarry.pursuit.pos
        check.call(not hunt.has_notice and not hunt.active() and hunt.can_fight()
            and host.quarry_body.visible and host.sight.sees(start)
            and host.player.distance_to(start) > Atlas.ValleyMarch.REACH, "未登记时在交战距离外发现蛙群")
        if click_frog:
            await tree.process_frame
            await tree.process_frame
            var mouse := InputEventMouseButton.new()
            mouse.position = host.hud._quarry_body(host.quarry_body.position).get_center()
            mouse.button_index = MOUSE_BUTTON_LEFT
            mouse.pressed = true
            check.call(host.hud.hit(mouse.position) == "hunt_route", "未登记时可直接点中野外蛙身")
            host._unhandled_input(mouse)
            check.call(host.quarry.following and not host.path.is_empty() and not host.encounter
                and host.quarry.last_sighting == start, "点击后按目击位置追踪，尚未接触不开战")
            await _guide("stop",false)
            check.call(not host.quarry.following and host.path.is_empty() and not hunt.active(),
                "未接单的临时追踪可主动取消")
            host._unhandled_input(mouse)
        else:
            host._process(Atlas.ValleyMarch.Pursuit.NOTICE + .1)
            check.call(host.quarry.pursuit.state == Atlas.ValleyMarch.Pursuit.State.CHASE
                and host.hud.quarry_alert, "未登记且没点过蛙群，也会被发现并追击")
            host.travel(Atlas.Quarry.AREA)
            check.call(not host.quarry.following and not host.path.is_empty(), "路过草地只下达普通行军命令")
        if _wait_for_encounter():
            var field := host.encounter
            var contact := host.player
            check.call(not hunt.active() and not field.session.army and field.meadow.current
                and field.frogs._fighters.size() == hunt.COUNT
                and contact.distance_to(host.quarry.pursuit.pos) <= Atlas.ValleyMarch.REACH,
                "未登记时追踪接敌进入正式野战" if click_frog else "未登记时路过接敌进入正式野战")
            field.retreat()
            check.call(field.report.winner == -1, "未登记也可撤出遭遇战")
            await _return()
            host._process(10.)
            check.call(not host.encounter and not hunt.active() and hunt.can_fight()
                and not host.quarry.separated and not host.quarry.following and host.player == contact,
                "撤退后停在交会点不被拉回战斗，仍未登记")
            if click_frog:
                await _wild_bounty()
                host.free()
                continue
            host.travel(Vector2(-2., 8.))
            for i in 120:
                host._process(.05)
                if host.quarry.separated or host.encounter: break
            check.call(host.quarry.separated and not host.encounter
                and host.player.distance_to(contact) > Atlas.ValleyMarch.REACH, "走离交会点后解除撤退保护")
        host._switch(false, Atlas.Places.REGION.mine[2])
        check.call(not host.quarry_body.visible and not host.hud.quarry_point.is_finite(),
            "未登记时离开视野，蛙群与标记一同消失")
        host._march_action("hunt_route")
        check.call(not host.quarry.following and host.path.is_empty(),"未登记时无法指向视野外的未知蛙群")
        host.free()
    host = original
    host.camera.make_current()

func _wild_bounty() -> void:
    var hunt:=host.book.hunt
    var initial:=host.book.coins
    host._march_action("hunt_route")
    if not _wait_for_encounter() or not _full_battle(): return
    await _return()
    check.call(not hunt.active() and hunt.stage==Atlas.Journey.HuntContract.Stage.AVAILABLE
        and hunt.ready_to_claim() and not hunt.present() and not host.quarry_body.visible
        and hunt.proof_count()==hunt.COUNT and host.book.coins==initial,"路遇后全歼，未登记也掉落巨蛙舌，野外不发钱")
    await _guide("city")
    host._action("confirm")
    await _guide("guild")
    _walk("notices")
    await _click("board_hunt")
    host._action("take_notice")
    check.call(not hunt.has_notice and not host.hud.actions.has("take_notice"),
        "清剿后任务板不再发出重复委托")
    host._action("board_back")
    host._action("board_back")
    await _guide("serve")
    await _click("hunt_claim")
    _walk("serve")
    host._action("hunt_claim")
    check.call(host.book.coins==initial+hunt.REWARD and hunt.proof_count()==0 and not hunt.ready_to_claim()
        and not hunt.present() and not hunt.can_fight(), "实际走回前台只领一次，原蛙群不重生")

func _ground_world(field: Atlas.HuntField, point: Vector2) -> Vector3:
    var y := field.ground.surface_y(point.x, point.y)
    return field.ground.to_global(Vector3(point.x, y, point.y))

func _ground_screen(field: Atlas.HuntField, point: Vector2) -> Vector2:
    return field.meadow.unproject_position(_ground_world(field, point))

func _check_sward(field: Atlas.HuntField) -> void:
    var ground := field.ground
    if ground.mesh == null or ground.mesh.get_surface_count() == 0:
        check.call(false, "草原网格没有可供取样的表面")
        return
    var arrays := ground.mesh.surface_get_arrays(0)
    var indexed := (arrays.size() == Mesh.ARRAY_MAX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
        and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array)
    check.call(indexed, "能读取草原实际网格顶点和三角形索引")
    if not indexed: return
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var triangles := not vertices.is_empty() and not indices.is_empty() and indices.size() % 3 == 0
    check.call(triangles, "草原由完整的索引三角面组成")
    if not triangles: return
    var vertex_error := 0.
    for v: Vector3 in vertices:
        vertex_error = maxf(vertex_error, absf(ground.surface_y(v.x, v.z) - v.y))
    check.call(vertex_error < .0001, "顶点与草原高程一致，最大偏差 " + str(vertex_error))
    var face_error := 0.
    var low := INF
    var high := -INF
    for i in range(0, indices.size(), 3):
        # 直接用渲染网格的三个顶点取面内点，独立于地形脚本的选格和对角线算法。
        var a := vertices[indices[i]]
        var b := vertices[indices[i + 1]]
        var c := vertices[indices[i + 2]]
        var p := (a + 2. * b + 5. * c) * .125
        face_error = maxf(face_error, absf(ground.surface_y(p.x, p.z) - p.y))
        if Battle.ARENA.has_point(Vector2(p.x, p.z)):
            low = minf(low, p.y)
            high = maxf(high, p.y)
    check.call(face_error < .0001, "三角面内部与草原高程一致，最大偏差 " + str(face_error))
    check.call(high - low > 1., "交战区内有可辨认的起伏，高差 " + str(high - low))
    if _meadow_vertices.is_empty():
        print("HUNT 草坡 面内采样=", indices.size() / 3, " 战区高差=", high - low, " 最大插值偏差=", face_error)
        _meadow_vertices = vertices
        _meadow_indices = indices
    else:
        check.call(vertices == _meadow_vertices and indices == _meadow_indices, "排练与实际遭遇的草坡网格一致")

func _check_field(field: Atlas.HuntField) -> void:
    var ground := field.ground
    var playing := Battle.ARENA
    check.call(field.meadow.current and field.meadow.projection == Camera3D.PROJECTION_PERSPECTIVE
        and ground.is_visible_in_tree() and ground.mesh != null and ground.mesh.get_aabb().size.y > 0.,
        "透视镜头下加载有起伏的独立草原")
    check.call(not host.region.visible and not host.camera.get_node("Outline").visible
        and not field.field.is_visible_in_tree(), "野战期间隐藏大地图、原镜头描边与二维模拟层")
    var middle := playing.get_center()
    var half_width := Vector2(playing.size.x * .5, 0.)
    var span := _ground_screen(field, middle + half_width).x - _ground_screen(field, middle - half_width).x
    check.call(span > field.ui.size.x * .60, "标准视口野战纵深中线投影超过六成画宽")
    _check_sward(field)
    # 无界面渲染器读回的 MultiMesh 变换全为单位矩阵，比较实际布置数据与实例数。
    var placements: Dictionary = ground.placements()
    check.call(placements.size() >= 2 and ground.get_node("Verge").get_child_count() == placements.size(),
        "两种低草分别成批布置")
    var plants: Dictionary = {}
    for texture: Texture2D in placements:
        var label := texture.resource_path.get_file().get_basename()
        var batch := ground.get_node_or_null("Verge/" + label) as MultiMeshInstance3D
        var mm: MultiMesh = batch.multimesh if batch else null
        check.call(mm != null and mm.mesh is QuadMesh and mm.instance_count > 0
            and mm.instance_count == placements[texture].size(), "低草贴片与布置数量一致 " + label)
        plants[texture.resource_path] = placements[texture]
    if _meadow_plants.is_empty():
        _meadow_plants = plants.duplicate(true)
    else:
        check.call(plants == _meadow_plants, "排练与实际遭遇的低草布置一致")
    for p: Vector2 in [playing.position, playing.end, Vector2(playing.end.x, playing.position.y),
            Vector2(playing.position.x, playing.end.y), middle, middle - half_width, middle + half_width]:
        var pixel := _ground_screen(field, p)
        check.call(field.screen(p).distance_to(pixel) < .05
            and field.ground_point(pixel).distance_to(p) < .005, "战场地面与指挥射线双向对齐 " + str(p))
    _check_fighters(field)

func _check_fighters(field: Atlas.HuntField) -> void:
    var actors := field.session.battle.actors
    var seen := {}
    for f: View.Fighter in field.guards._fighters + field.frogs._fighters:
        var frog := f.actor.regiment.team == 1
        check.call(f.actor in actors and not seen.has(f.actor) and (f in field.frogs._fighters) == frog,
            "战斗成员与三维显示一一对应 " + str(f.actor.name))
        seen[f.actor] = true
        var foot := field.frogs.foot_world(f) if frog else f.body.global_position
        var point := f.actor.position / Battle.PX
        var pixel := _ground_screen(field, point)
        var clear := true
        for vertex: Vector3 in f.vertices:
            var world := f.body.to_global(vertex)
            if world.y < field.ground.surface_y(world.x, world.z):
                clear = false
                break
        check.call(clear, "角色面片不被斜坡裁切 " + str(f.actor.name))
        check.call(f.body.is_visible_in_tree() and f.shadow.is_visible_in_tree() and not f.parts.is_empty()
            and foot.distance_to(_ground_world(field, point)) < .001
            and f.body.global_basis.is_equal_approx(field.meadow.global_basis),
            "角色脚点贴在战区，分件面向镜头，地面影子可见 " + str(f.actor.name))
        check.call(pixel.y > field.header.get_rect().end.y + 108. and pixel.y < field.footer.position.y - 43.
            and pixel.x > 0. and pixel.x < field.ui.size.x, "开场阵列在上下指挥栏之间 " + str(f.actor.name))
    check.call(seen.size() == actors.size(), "全体出战成员均已投放至三维场景")
    var error := 0.
    for shadow in field.shadows:
        for v: Vector3 in shadow._vertices:
            var world := shadow._node.to_global(v)
            var above := world.y - field.ground.surface_y(world.x, world.z)
            error = maxf(error, absf(above - shadow.LIFT))
    check.call(field.shadows.size() == actors.size() and error < .0001, "每个角色的阴影网格随草坡起伏")

func _point_order(at: Vector2) -> void:
    _button(at, MOUSE_BUTTON_LEFT, true)
    _button(at, MOUSE_BUTTON_LEFT, false)

func _button(at: Vector2, button: MouseButton, pressed: bool) -> void:
    var mouse := InputEventMouseButton.new()
    mouse.position = at
    mouse.pressed = pressed
    mouse.button_index = button
    if pressed and button == MOUSE_BUTTON_RIGHT: mouse.button_mask = MOUSE_BUTTON_MASK_RIGHT
    if pressed and button == MOUSE_BUTTON_MIDDLE: mouse.button_mask = MOUSE_BUTTON_MASK_MIDDLE
    host.get_viewport().push_input(mouse, true)

func _drag(button: MouseButton, at: Vector2, delta: Vector2) -> void:
    _button(at, button, true)
    var motion := InputEventMouseMotion.new()
    motion.position = at + delta
    motion.relative = delta
    motion.button_mask = MOUSE_BUTTON_MASK_RIGHT if button == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_MIDDLE
    host.get_viewport().push_input(motion, true)
    _button(motion.position, button, false)

func _check_camera(field: Atlas.HuntField, goal: Vector2) -> void:
    var camera := field.meadow
    var pose := camera.global_transform
    var fov := camera.fov
    var pivot := field.ui.size * .5
    var before := _ground_screen(field, goal)
    _drag(MOUSE_BUTTON_RIGHT, pivot, Vector2(80, 0))
    field._process(STEP)
    var after := _ground_screen(field, goal)
    check.call(not pose.basis.is_equal_approx(camera.global_basis) and before.distance_to(after) > 2.
        and field.ground_point(after).distance_to(goal) < .005
        and field.markers.destination.distance_to(after) < .05, "右拖旋转时目标环跟随地面")
    _check_fighters(field)
    var next := Vector2(29., 4.)
    _point_order(_ground_screen(field, next))
    var anchor := field.ground_point(pivot)
    var pan := Vector2(-52, 26)
    _drag(MOUSE_BUTTON_MIDDLE, pivot, pan)
    field._process(STEP)
    check.call(field.ground_point(pivot).distance_to(anchor) > .1
        and field.ground_point(pivot + pan).distance_to(anchor) < .005, "中键平移时原草坡抓点跟随鼠标")
    var moved := _ground_screen(field, next)
    check.call(field.ground_point(moved).distance_to(next) < .005
        and field.markers.destination.distance_to(moved) < .05, "旋转后重新点地，中键平移保留落点")
    _button(pivot, MOUSE_BUTTON_WHEEL_UP, true)
    _button(pivot, MOUSE_BUTTON_WHEEL_UP, false)
    field._process(.1)
    var zoomed := _ground_screen(field, next)
    check.call(camera.fov < fov and field.ground_point(zoomed).distance_to(next) < .005
        and field.markers.destination.distance_to(zoomed) < .05,
        "滚轮拉近后目标环仍贴合地面")
    # 最低和最高俯角下分别旋转一周，检查可见坡面的点选、角色分件和阴影贴地。
    for wheel: MouseButton in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
        for tick in 16:
            _button(pivot, wheel, true)
            _button(pivot, wheel, false)
        field._process(1.)
        var max_error := 0.
        var clearance := INF
        var lift_error := 0.
        for turn in 8:
            _drag(MOUSE_BUTTON_RIGHT, pivot, Vector2(45. / .22, 0.))
            field._process(STEP)
            for x in 9:
                for z in 7:
                    var p := Battle.ARENA.position + Battle.ARENA.size * Vector2(x / 8., z / 6.)
                    var pixel := _ground_screen(field, p)
                    if field.get_viewport().get_visible_rect().has_point(pixel):
                        max_error = maxf(max_error, field.ground_point(pixel).distance_to(p))
            for fighter: View.Fighter in field.guards._fighters + field.frogs._fighters:
                for v in fighter.vertices:
                    var p := fighter.body.to_global(v)
                    clearance = minf(clearance, p.y - field.ground.surface_y(p.x, p.z))
            for shadow in field.shadows:
                for v in shadow._vertices:
                    var p := shadow._node.to_global(v)
                    lift_error = maxf(lift_error, absf(p.y - field.ground.surface_y(p.x, p.z) - shadow.LIFT))
        check.call(max_error < .005 and lift_error < .0001 and clearance > 0.,
            "环视坡地，指令偏差、投影误差、分件最低净空 %s" % str([max_error, lift_error, clearance]))
    var home := InputEventKey.new()
    home.keycode = KEY_HOME
    for pressed: bool in [true, false]:
        home.pressed = pressed
        host.get_viewport().push_input(home, true)
    field._process(STEP)
    check.call(camera.global_transform.is_equal_approx(pose) and is_equal_approx(camera.fov, fov)
        and field.markers.destination.distance_to(_ground_screen(field, next)) < .05
        and field.session.battle.frame == 0, "Home 恢复开场镜头，暂停期间未推进战斗")

func _rehearsal(tree: SceneTree) -> void:
    host = preload("res://scenes/hunt_rehearsal.tscn").instantiate() as Atlas
    tree.root.add_child(host)
    host.set_process(false)
    var field := host.encounter
    check.call(field != null and field.session.started, "排练入口加载实际讨伐会话")
    if not field or not field.session.started:
        host.free()
        return
    field.set_physics_process(false)
    await tree.process_frame
    await tree.process_frame
    var battle := field.session.battle
    var coins := host.book.coins
    check.call(not host.region.visible and field.meadow.current
        and host.player.distance_to(host.quarry.pursuit.pos) <= Atlas.ValleyMarch.REACH,
        "排练使用真实河谷与交会点，切换到草地镜头")
    check.call(host.book.hunt.active() and battle.actors.size() == 6
        and battle.roster.line.troop.living_count() == 3 and battle.roster.opposition.troop.living_count() == 3,
        "排练从三对三初始阵容开始")
    field._physics_process(STEP)
    check.call(battle.frame == 0 and field.pause.visible and field.orders.visible, "排练首帧保持暂停并显示指令")
    _check_field(field)
    var line := battle.roster.line
    var before := line.troop.destination
    var click := Vector2(23.0, -2.25)
    var projected := _ground_screen(field, click)
    _point_order(projected)
    check.call(field.markers.destination.distance_to(projected) < .05 and line.troop.destination == before
        and battle.frame == 0, "暂停点地可看落点，未移动演员或执行指令")
    for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
        var outside := Battle.ARENA.get_center() + side * (Battle.ARENA.size * .5 + Vector2.ONE * .1)
        _point_order(_ground_screen(field, outside))
        check.call(field.markers.destination.distance_to(projected) < .05, "点击战区外不改目标 " + str(side))
    _check_camera(field, click)
    var hold := field.ui.get_node("%Hold") as Button
    _point_order(hold.get_global_rect().get_center())
    check.call(not field.markers.destination.is_finite() and field.caption.text.contains("坚守"),
        "点击坚守取消移动标记，按钮不透传地面")
    click = Vector2(24.5, 3.0)
    projected = _ground_screen(field, click)
    _point_order(projected)
    _point_order(field.pause.get_global_rect().get_center())
    field._physics_process(STEP)
    check.call(battle.frame > 0 and battle.last_order == 1, "点击继续只提交最后一条预令")
    check.call(line.order == Battle.Order.MOVE and line.troop.destination.distance_to(click * Battle.PX) < .05
        and field.markers.destination.distance_to(projected) < .05, "恢复时落点与最后一次改令一致")
    for i in 100:
        field._physics_process(STEP)
        if line.order == Battle.Order.HOLD: break
    check.call(line.order == Battle.Order.HOLD and not field.markers.destination.is_finite(),
        "到位后转为坚守并撤去落点提示")
    field.retreat()
    check.call(not field.markers.visible, "撤退界面没有行军提示")
    await _return()
    await _verify_tracking()
    host._process(1.0)
    check.call(not host.encounter and host.book.hunt.active() and host.book.hunt.kills() == 0
        and host.book.coins == coins, "排练撤出后继续正常旅程，不重入、不预发报酬")
    await _army_rehearsal(tree)
    host.free()

func _verify_tracking() -> void:
    var hud := host.hud
    var quarry := host.quarry
    var at := host.player
    host.march.paused = true
    for z: float in [.59, 1., 1.48]:
        host.zoom = z
        host._process(.1)
        await host.get_tree().process_frame
        await host.get_tree().process_frame
        var body := hud._quarry_body(host.quarry_body.position)
        check.call(not body.intersects(hud.leader_bounds)
            and hud.hit(body.get_center()) == "hunt_route"
            and hud.hit(hud.quarry_point - Vector2(0, hud.quarry_height + 20.)) == "hunt_route"
            and hud.quarry_anchor.distance_to(host.camera.unproject_position(host._surface(at))) < .01,
            "交会图标避让队长，原落点、名字和本体一致 " + str(z))
        var below := Vector2(hud.leader.x, hud.leader_bounds.end.y + 10. + hud.quarry_height)
        var label := hud._quarry_label(below)
        check.call(not label.intersects(hud.leader_bounds) and label.position.y > below.y
            and label.position.y - below.y < 10., "蛙群在队长下方时名牌紧贴蛙身 " + str(z))
    host.zoom = 1.
    await _guide("hunt_route", false)
    check.call(quarry.following and not quarry.separated and not host.encounter, "暂停预定再战保留分离保护")
    await _guide("stop", false)
    host.march.paused = false
    host._process(.2)
    check.call(not host.encounter and not quarry.following and host.player == at,
        "撤退后取消再战，恢复行军不重新入场")
    host.march.paused = true
    await _guide("hunt_route", false)
    var space := InputEventKey.new()
    space.keycode = KEY_SPACE
    space.pressed = true
    host._unhandled_input(space)
    check.call(not quarry.following and not quarry.separated and host.path.is_empty(), "空格取消追踪意图")
    await _guide("hunt_route", false)
    host.travel(Vector2(-2., 8.))
    check.call(not quarry.following and not quarry.separated and not host.path.is_empty(), "改点地面取消再战")
    host._stop()
    host.march.paused = false
    var unseen := Atlas.Quarry.new()
    unseen.pursuit.pos = Vector2(20., -10.)
    check.call(unseen.observe_target(host.sight) == Atlas.Quarry.AREA and not unseen.last_sighting.is_finite(),
        "未知位置只能前往委托公开区域")
    unseen.pursuit.pos = at
    var sighting := unseen.observe_target(host.sight)
    unseen.pursuit.pos = Vector2(20., -12.)
    check.call(sighting == at and unseen.observe_target(host.sight) == at, "离开视野只保留最后发现位置")

func _army_rehearsal(tree: SceneTree) -> void:
    var before := host.book.hunt.party.duplicate()
    var monsters := host.book.hunt.enemies.duplicate()
    host.quarry.separated = true
    host.quarry.pursuit.state = Atlas.ValleyMarch.Pursuit.State.CHASE
    host.quarry.pursuit.last_seen = host.player
    var coins := host.book.coins
    var msaa := tree.root.msaa_3d
    var key := InputEventKey.new()
    key.keycode = KEY_F6
    key.pressed = true
    tree.root.push_input(key, true)
    key.pressed = false
    tree.root.push_input(key, true)
    var field := host.encounter
    check.call(field != null and field.session.started and field.session.army, "从排练河谷进入独立百人会战")
    if not field or not field.session.started: return
    field.set_physics_process(false)
    await tree.process_frame
    await tree.process_frame
    var battle := field.session.battle
    check.call(battle.frame == 0 and battle.phase.current_state_name == &"paused"
        and field.caption.text.contains("草原会战") and not field.caption.text.contains("讨伐"),
        "百人排练首帧暂停且只显示会战信息")
    check.call(field.guards._fighters.size() == 100 and field.frogs._fighters.is_empty()
        and field.shadows.size() == 100, "战斧按士兵显示，百名角色各有一份投影")
    _check_sward(field)
    var visible := 0
    var teams := [0, 0]
    for fighter: View.Fighter in field.guards._fighters:
        var p := fighter.actor.position / Battle.PX
        var pixel := _ground_screen(field, p)
        teams[fighter.actor.regiment.team] += 1
        if fighter.body.is_visible_in_tree() and fighter.shadow.is_visible_in_tree() \
                and fighter.body.global_position.distance_to(_ground_world(field, p)) < .001 \
                and field.ground_point(pixel).distance_to(p) < .005 \
                and pixel.y > field.header.get_rect().end.y + 60. and pixel.y < field.footer.position.y \
                and pixel.x > 40. and pixel.x < field.ui.size.x - 40.:
            visible += 1
    check.call(teams == [50, 50] and visible == 100, "两侧完整布阵，脚点与坡面双向对齐 " + str(visible))
    field.toggle_pause()
    for i in 300:
        field._physics_process(STEP)
        if battle.hits.min() > 0: break
    check.call(battle.hits.min() > 0 and field.report.is_empty(), "百人会战真实接敌并且双方命中")
    field.retreat()
    await _return()
    check.call(tree.root.msaa_3d == msaa and host.book.hunt.active() and host.book.coins == coins
        and host.book.hunt.party == before and host.book.hunt.enemies == monsters,
        "会战离场恢复河谷渲染，讨伐名册、敌人和报酬保持原状")
    check.call(host.quarry.separated and host.quarry.pursuit.state == Atlas.ValleyMarch.Pursuit.State.CHASE
        and host.quarry.pursuit.last_seen == host.player, "会战不打断蛙群追击或重置分离冷却")

func _defeat(tree: SceneTree) -> void:
    # 从 RunTown 的正式入口出发。用一名已负伤的队员验证败退与救治。
    host = preload("res://scenes/town.tscn").instantiate() as Atlas
    tree.root.add_child(host)
    host.set_process(false)
    var hunt := host.book.hunt
    _walk("guild")
    _walk("master")
    var master_pos := host.player
    check.call(host.hud.dialog == "master" and not host.hud.requests.visible and not hunt.has_notice,
        "直接拜访二楼会长，打开人物对话")
    await _click("hunt_accept")
    check.call(hunt.active() and not hunt.has_notice and host.book.stage == Atlas.Journey.Stage.AVAILABLE,
        "会长可直接登记讨伐，不误接麦风急送")
    check.call(host.hud.dialog.is_empty() and host.player.is_equal_approx(master_pos)
        and host.path.is_empty() and host.destination.is_empty(), "会长登记后仍停在办公室")
    _walk("master")
    await _click("confirm")
    check.call(host.book.stage == Atlas.Journey.Stage.ACCEPTED and hunt.active(),
        "会长的麦风急送仍可独立接取")
    var survivors := hunt.party
    survivors.guard_1 = 1.0
    survivors.guard_2 = 0.0
    survivors.guard_3 = 0.0
    check.call(hunt.resolve(hunt.begin(), {"party":survivors, "enemies":hunt.enemies.duplicate()}),
        "一次遭遇后只剩主角可战")
    _walk("exit")
    check.call(host.room.is_empty() and host.inside, "主动从二楼沿楼梯离开")
    _walk("gate")
    host._action("confirm")
    var waiting := Vector2(-2, 10)
    host.travel(waiting)
    if not _wait_for_encounter():
        host.free()
        return
    check.call(host.player == waiting and host.quarry.pursuit.state == Atlas.ValleyMarch.Pursuit.State.CHASE,
        "巨蛙追到原地等候的小队，开战前未归队")
    if not _full_battle():
        host.free()
        return
    check.call(host.encounter.report.winner == 1, "重伤小队战败")
    await _return()
    check.call(not hunt.can_fight() and hunt.active() and hunt.healthy_count() == 0, "全员负伤，委托仍可继续")
    host._process(10.)
    check.call(not host.encounter, "负伤时不会再次被拉入战斗")
    var saved := hunt.enemies.duplicate()
    await _guide("city")
    host._action("confirm")
    await _guide("guild")
    await _guide("serve")
    check.call(host.hud.dialog == "serve" and hunt.healthy_count() == 0,
        "全员负伤时自行走到前台，不自动治疗")
    await _click("hunt_heal")
    check.call(hunt.can_fight() and not hunt.wounded() and hunt.enemies == saved, "治疗不重置怪物状态")
    host.free()
