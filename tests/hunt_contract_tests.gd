extends SceneTree
## 只验证本次旅程的委托和公会面板，遭遇战的实际伤害另由战斗测试覆盖。
const Journey := preload("res://scripts/atlas/journey.gd")
const HUD := preload("res://scripts/atlas/hud.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func verify(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        push_error(label)

func _run() -> void:
    _roster()
    for source: String in ["notices", "master"]:
        _contract(source)
    _field_kills()
    _proof_payout()
    await _hud_buttons()
    print("讨伐委托检查 %d 项，失败 %d 项" % [checks, failed])
    quit(1 if failed > 0 else 0)

func _roster() -> void:
    var book := Journey.new()
    var team := book.roster
    var snapshot := book.hunt.party
    verify(team == book.hunt.roster and team.player.id != team.companion.id and
        team.guards.total() == 1 and team.ready() == 3, "同行名册为两人一队，和讨伐共用")
    snapshot[team.companion.id] = 0.
    snapshot.guard_3 = 34.25
    verify(not team.wounded(), "战场修改快照不预扣旅程生命")
    var turn := book.hunt.begin()
    var foes := book.hunt.enemies.duplicate()
    var partial := {"party":snapshot,"enemies":foes}
    snapshot.guard_3 = INF
    verify(not book.hunt.resolve(turn,partial) and not team.wounded(),"普通兵异常时个人档案也不改")
    snapshot.guard_3 = 34.25
    verify(book.hunt.resolve(turn,partial) and team.ready()==2 and team.companion.health==0.
        and team.guards.injured()==1 and team.guards.ready()==1, "同伴重伤与卫队轻伤分别结算")
    verify(book.hunt.party.guard_3==34.25 and team.player.health==team.player.stats.health,
        "普通兵的残余生命原样带回，不按兵力百分比摊给主角")
    verify(Journey.new().roster.ready()==3 and not Journey.new().roster.wounded(),
        "另一次旅程独立")
    verify(not book.transact_hunt("serve","hunt_heal").is_empty() and team.guards.healthy()==1
        and team.ready()==3 and not team.wounded(),"一次疗伤同时更新个人和部队")
    var many := Journey.Roster.new(98)
    var battle := Journey.HuntContract.new(book.inventory,many)
    var report := {"party":battle.party, "enemies":battle.enemies.duplicate()}
    verify(report.party.size()==100 and many.guards.total()==98, "两份档案与九十八名普通兵按需展开")
    report.party.guard_3 = 0.
    report.party.guard_6 = 0.
    report.party.guard_80 = 12.5
    report.party.guard_24 = 12.5
    verify(battle.resolve(battle.begin(),report) and many.guards.healthy()==94 and
        many.guards.incapacitated()==2 and many.guards.injured()==4 and many.ready()==98,
        "同型兵归队按伤情计数，重伤不再参战")
    var second := battle.party
    verify(second.values().count(12.5)==2 and second.values().count(0.)==2 and second.size()==100,
        "重新展开不丢弃轻伤、不复活重伤")
    verify(battle.resolve(battle.begin(),{"party":second, "enemies":report.enemies}) and many.ready()==98,
        "再次无损返回保留分类和人数")
    many.heal()
    verify(many.guards.healthy()==98 and many.ready()==100 and not many.wounded(), "整队疗伤人数守恒")
    var pair := Journey.Roster.new(0)
    pair.heal()
    verify(pair.snapshot().size()==2 and pair.guards.total()==0, "空编制疗伤不生成普通兵")

func _contract(source: String) -> void:
    var book := Journey.new()
    var hunt := book.hunt
    var initial := book.coins
    verify(hunt.PROOF==&"frog_tongue" and hunt.proof_count()==0, "新旅程未携带巨蛙舌")
    verify(not hunt.has_notice and not hunt.active() and hunt.can_fight(), "未接单也可遭遇野外蛙群")
    verify(book.transact_hunt("serve","hunt_accept")=="", "没有委托单时前台不能登记")
    verify(book.transact_hunt("notices","hunt_accept")=="", "不能在板前直接登记")
    var desk := "master"
    if source == "notices":
        desk = "serve"
        verify(hunt.take_notice() and hunt.has_notice, "取下巨蛙委托单")
        verify(not hunt.take_notice() and not hunt.active() and hunt.can_fight(), "拿单不算接取，也不改变交战能力")
        verify(book.transact_hunt("notices","hunt_accept")=="" and hunt.has_notice,
            "持有委托单仍不能在板前办理")
        verify(hunt.action_at("serve")=="hunt_accept" and not book.hunt_goal().is_empty(),
            "持单后可到前台登记")
    verify(book.transact_hunt(desk,"hunt_accept")!="" and hunt.active() and not hunt.has_notice,
        "从%s登记，完成后不保留委托单"%desk)
    verify(not hunt.take_notice() and book.transact_hunt("serve","hunt_accept")==""
        and book.transact_hunt("master","hunt_accept")=="" and hunt.kills()==0, "不可重复取纸或登记")
    verify(book.transact_hunt("serve","hunt_claim")=="" and book.coins==initial, "不可提前领奖")
    verify(hunt.party.size()==3 and hunt.enemies.size()==hunt.COUNT, "初始编制")
    book.transact(source)
    book.transact("mill")
    verify(book.stage==Journey.Stage.COLLECTED and hunt.can_fight(), "可同时接取送货")
    var abandoned := hunt.begin()
    hunt.cancel(abandoned)
    var id := hunt.begin()
    verify(id>abandoned and hunt.begin()==0, "同一时间只允许一场遭遇")
    var result := {"party":hunt.party.duplicate(), "enemies":hunt.enemies.duplicate(), "winner":0}
    result.enemies.frog_1 = 0.0
    verify(not hunt.resolve(abandoned,result) and hunt.proof_count()==0, "已撤销的战报不能发放巨蛙舌")
    result.party.guard_2 = 0.0
    result.enemies.frog_2 = NAN
    verify(not hunt.resolve(id,result) and not hunt.wounded() and hunt.kills()==0 and hunt.proof_count()==0,
        "异常生命值不回写伤亡，也不部分发放掉落物")
    result.enemies.erase("frog_2")
    verify(not hunt.resolve(id,result) and hunt.proof_count()==0, "拒绝缺员快照，不发放掉落物")
    result.enemies.frog_2 = 7.0
    verify(hunt.resolve(id,result) and hunt.kills()==1 and not hunt.ready_to_claim(), "击退方存活者不算击杀")
    verify(hunt.proof_count()==1 and book.inventory.get(hunt.PROOF,0)==1, "仅击杀的巨蛙掉落一条舌头")
    result.enemies.frog_2 = 0.0
    verify(not hunt.resolve(id,result) and hunt.enemies.frog_2==7.0 and hunt.proof_count()==1,
        "篡改已结算的战报不能覆盖旧伤或追加掉落")
    verify(hunt.healthy_count()==2 and hunt.party.guard_2==0.0, "保留负伤队员编号")
    var next := hunt.begin()
    result.party.guard_1 = 0.0
    result.party.guard_3 = 0.0
    result.winner = 1
    verify(hunt.resolve(next,result) and hunt.kills()==2 and hunt.active(), "败退保留实际击杀")
    verify(hunt.proof_count()==2, "战败也保留新掉落，先前已死的巨蛙不重复掉落")
    verify(not hunt.can_fight() and hunt.begin()==0, "全员负伤不能再战")
    verify(book.transact_hunt(source,"hunt_heal")=="", "任务板与会长不能疗伤")
    verify(book.transact_hunt("serve","hunt_heal")!="" and not hunt.wounded(), "公会可全队疗伤")
    verify(hunt.can_fight() and hunt.kills()==2 and book.coins==initial and hunt.proof_count()==2,
        "疗伤免费，战果和背包保留")
    result.party = hunt.party.duplicate()
    result.enemies.frog_3 = 0.0
    result.winner = 0
    verify(hunt.resolve(hunt.begin(),result) and hunt.ready_to_claim() and hunt.begin()==0, "清除后停战")
    verify(book.transact_hunt(source,"hunt_claim")=="" and hunt.proof_count()==hunt.COUNT
        and book.coins==initial, "只有前台可收凭证和付款")
    verify(book.transact_hunt("serve","hunt_claim")!="" and book.coins==initial+hunt.REWARD
        and hunt.proof_count()==0 and book.inventory.get(hunt.PROOF,0)==0, "前台领赏扣足三条巨蛙舌")
    verify(book.transact_hunt("serve","hunt_claim")=="" and book.coins==initial+hunt.REWARD, "防重复领奖")
    verify(not hunt.take_notice() and not hunt.has_notice, "结清后不可再取同一张委托单")
    book.transact("serve")
    verify(book.stage==Journey.Stage.PAID and book.coins==initial+hunt.REWARD+book.DELIVERY_REWARD, "送货独立交付")

func _field_kills() -> void:
    for register: bool in [false,true]:
        var book:=Journey.new()
        var hunt:=book.hunt
        var gold:=book.coins
        book.inventory[&"iron_ore"]=4
        var serial:=hunt.begin()
        verify(serial>0 and not hunt.take_notice() and book.transact_hunt("master","hunt_accept")=="",
            "无委托可开战，作战中不可办委托")
        var report:={"party":hunt.party.duplicate(),"enemies":hunt.enemies.duplicate()}
        report.enemies.frog_1=0.
        report.enemies.frog_2=3.
        report.party.guard_1=0.
        verify(hunt.drops_in(report.enemies)==1 and hunt.proof_count()==0,
            "战果预览只统计本场新击杀，返回前不写背包")
        verify(hunt.resolve(serial,report) and not hunt.active() and hunt.kills()==1
            and book.transact_hunt("serve","hunt_claim")=="", "未登记也保存双方战果，清剿前不能领取")
        verify(hunt.proof_count()==1 and book.inventory.get(hunt.PROOF,0)==1 and book.coins==gold,
            "没取单也能拾取巨蛙舌，数量不足时前台不收")
        var retreat:=hunt.begin()
        var unchanged:=report.duplicate(true)
        unchanged.winner=-1
        unchanged.drops=99
        verify(hunt.drops_in(unchanged.enemies)==0 and hunt.resolve(retreat,unchanged)
            and not hunt.resolve(retreat,unchanged) and hunt.proof_count()==1,
            "带伤再战后原样撤出，伪造掉落数量或重复结算均不能刷凭证")
        verify(hunt.take_notice() and hunt.can_heal_at("serve") and hunt.action_at("serve")=="hunt_accept",
            "中途取单可自行选择登记或疗伤")
        if register:
            verify(book.transact_hunt("serve","hunt_accept")!="" and hunt.active()
                and hunt.kills()==1 and hunt.enemies.frog_2==3. and hunt.party.guard_1==0.,
                "登记不清空先前击杀，不恢复任何一方的生命")
        verify(book.transact_hunt("serve","hunt_heal")!="" and hunt.active()==register
            and hunt.has_notice!=register and hunt.enemies.frog_2==3., "前台疗伤不要求登记，不代为接单")
        verify(hunt.proof_count()==1 and book.inventory.get(&"iron_ore",0)==4, "取单、登记和治疗不影响背包")
        report.party=hunt.party.duplicate()
        report.enemies.frog_2=0.
        report.enemies.frog_3=0.
        verify(hunt.resolve(hunt.begin(),report) and hunt.ready_to_claim() and not hunt.has_notice
            and not hunt.can_fight() and not hunt.take_notice() and book.coins==gold
            and hunt.proof_count()==hunt.COUNT, "再战只新增两条巨蛙舌，持单或登记均可报功")
        verify(book.transact_hunt("master","hunt_accept")=="" and book.transact_hunt("serve","hunt_accept")==""
            and book.transact_hunt("master","hunt_claim")=="" and book.coins==gold, "不接空委托，无越权领奖")
        # 战果仍是三只，但手头少了一条。验收必须重新核对背包。
        book.inventory[hunt.PROOF]=hunt.COUNT-1
        var short_bag:=book.inventory.duplicate()
        verify(not hunt.ready_to_claim() and hunt.action_at("serve")!="hunt_claim"
            and book.transact_hunt("serve","hunt_claim")=="" and book.coins==gold and book.inventory==short_bag,
            "已清剿但交不齐凭证时不付款、不扣物品")
        book.inventory[hunt.PROOF]+=1
        verify(book.transact_hunt("serve","hunt_claim")!="" and book.transact_hunt("serve","hunt_claim")==""
            and not hunt.ready_to_claim() and book.coins==gold+hunt.REWARD and hunt.proof_count()==0
            and book.inventory.get(&"iron_ore",0)==4, "补足凭证后只兑付一次，其他材料不变")

func _proof_payout() -> void:
    var book:=Journey.new()
    var hunt:=book.hunt
    var gold:=book.coins
    # 用背包夹具把「实际击杀」与「可交付的凭证」分开，余量故意仍够再交一份。
    book.inventory[&"iron_ore"]=7
    book.inventory[hunt.PROOF]=hunt.COUNT*2+1
    verify(not hunt.has_notice and not hunt.active() and hunt.kills()==0 and hunt.ready_to_claim()
        and hunt.action_at("serve")=="hunt_claim", "前台按背包凭证验收，无需取单、登记或本场击杀记录")
    verify(book.transact_hunt("serve","hunt_claim")!="" and book.coins==gold+hunt.REWARD
        and hunt.proof_count()==hunt.COUNT+1 and book.inventory.get(hunt.PROOF,0)==hunt.COUNT+1
        and book.inventory.get(&"iron_ore",0)==7, "超额携带只扣一份巨蛙舌，保留余量和其他材料")
    var after:=book.inventory.duplicate()
    verify(not hunt.ready_to_claim() and book.transact_hunt("serve","hunt_claim")==""
        and book.coins==gold+hunt.REWARD and book.inventory==after, "结清后即使凭证仍够也不会再次扣除或付款")

func _hud_buttons() -> void:
    var hud := HUD.new()
    hud.book = Journey.new()
    hud.inside = true
    hud.room = "guild"
    hud.dialog = "serve"
    hud.size = Vector2(1600,1000)
    root.add_child(hud)
    await process_frame
    await process_frame
    verify(not hud.actions.has("hunt_accept") and not hud.actions.has("confirm"), "未取委托单时前台不能接取")
    _button(hud,"cancel")
    hud.dialog = "master"
    await process_frame
    await process_frame
    _button(hud,"hunt_accept")
    _button(hud,"confirm")
    verify(not hud.requests.visible and not hud.book.hunt.active() and hud.book.stage==Journey.Stage.AVAILABLE,
        "会长分别提供讨伐和送货，打开对话不接单")
    verify(hud.book.hunt.take_notice(), "取一张待登记的委托单")
    hud.dialog = "serve"
    await process_frame
    await process_frame
    _button(hud,"hunt_accept")
    verify(not hud.actions.has("confirm"), "前台持讨伐单时不夹带麦风急送")
    hud.book.transact_hunt("serve","hunt_accept")
    hud.dialog = "party"
    await process_frame
    await process_frame
    verify(hud.requests.visible and not hud.actions.has("hunt_accept") and hud.book.hunt.active()
        and not hud.book.hunt.has_notice and hud.book.stage==Journey.Stage.AVAILABLE,
        "查看队伍不触发委托操作")
    hud.room = ""
    hud.dialog = ""
    hud.inside = false
    hud.march = HUD.March.new()
    hud.scouting = HUD.Scouting.new()
    var region := HUD.Scouting.Region.new()
    hud.sight = HUD.Sight.new(HUD.Sight.Terrain.new(region))
    hud.quarry_point = Vector2(600,600)
    hud.queue_redraw()
    await process_frame
    await process_frame
    verify(hud.hit(hud.quarry_point-Vector2(0,35))=="hunt_route", "魔物本体可点击")
    verify(hud.hit(hud.quarry_point-Vector2(0,89))=="hunt_route", "魔物标签可点击")
    verify(hud.hit(hud._hunt_box().end-Vector2(75,24))=="hunt_route", "可点击前往讨伐地")
    _button(hud,"pause")
    _button(hud,"speed")
    hud.quarry_point = Vector2.INF
    hud.queue_redraw()
    await process_frame
    await process_frame
    verify(hud.hit(Vector2(600,565))=="", "视野外的魔物不遮挡地图")
    var hunt := hud.book.hunt
    var report := {"party":hunt.party.duplicate(), "enemies":hunt.enemies.duplicate(), "winner":1}
    report.party.guard_1 = 0.0
    verify(hunt.resolve(hunt.begin(),report), "战后返回")
    hud.inside = true
    hud.room = "guild"
    hud.dialog = "serve"
    hud.queue_redraw()
    await process_frame
    await process_frame
    _button(hud,"hunt_heal")
    verify(not hud.actions.has("hunt_route"), "对话框内隐藏讨伐寻路")
    hud.book.transact_hunt("serve","hunt_heal")
    hud.book.transact("master")
    hud.book.transact("mill")
    report.party = hunt.party.duplicate()
    for enemy: String in report.enemies:
        report.enemies[enemy] = 0.0
    report.winner = 0
    verify(hunt.resolve(hunt.begin(),report), "疗伤后再战")
    hud.queue_redraw()
    await process_frame
    await process_frame
    _button(hud,"hunt_claim")
    _button(hud,"confirm")
    hud.book.transact_hunt("serve","hunt_claim")
    hud.queue_redraw()
    await process_frame
    await process_frame
    verify(not hud.actions.has("hunt_claim"), "领取后不再显示讨伐报酬")
    _button(hud,"confirm")
    hud.free()
    region.free()

func _button(hud: HUD, key: String) -> void:
    var index := hud.actions.find(key)
    verify(index>=0 and hud.hit(hud.targets[index].get_center())==key, "按钮可点击 "+key)
