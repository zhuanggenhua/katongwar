extends SceneTree
## 训练走正式旅程、技能判定、阵台和战报入口。战场命中与格挡另由讨伐战斗测试验证。
const Journey := preload("res://scripts/atlas/journey.gd")
const Roster := Journey.Roster
const Requests := preload("res://scripts/atlas/guild_requests.gd")
const PANEL := preload("res://scenes/guild_requests.tscn")
var checked: int = 0
var failures: PackedStringArray = []

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    checked += 1
    if not ok: failures.append(label)

func _run() -> void:
    _check(_eligibility(), "训练权限检查完整执行")
    _check(_wounds(), "伤势与战报检查完整执行")
    _check(_panel(), "阵台操作检查完整执行")
    print("兵种训练检查 %d 项，失败 %s" % [checked,failures])
    quit(int(not failures.is_empty()))

func _teach(book: Journey) -> bool:
    var team: Roster = book.roster
    var ticket: int = book.hunt.begin()
    var party: Dictionary = book.hunt.party
    var enemies: Dictionary = book.hunt.enemies.duplicate()
    var practice: Dictionary = {}
    for person: Roster.Adventurer in [team.player,team.companion]:
        party[person.id] -= 1.
        practice[person.id] = {"frog_1": Roster.Adventurer.HIT | Roster.Adventurer.BLOCK}
    enemies.frog_1 -= 2.
    if not book.hunt.resolve(ticket,{"party":party,"enemies":enemies,"practice":practice}): return false
    return team.player.learn_skill("cover") and team.player.learn_skill("heavy") \
        and team.companion.learn_skill("riposte") and team.companion.learn_skill("assault")

func _eligibility() -> bool:
    var book: Journey = Journey.new()
    var team: Roster = book.roster
    var unit: Roster.Company = team.guards
    var coins: int = book.coins
    _check(team.loadouts().size() == 2 and book.train(unit,"heavy",1) == null and book.coins == coins,
        "无教习不能训练，普通盾卫没有个人装具")
    if not _teach(book): return false
    _check(team.instructor("heavy") == team.player and team.instructor("assault") == team.companion,
        "不同教习可由不同成员担任")
    team.player.health = 0.
    _check(not team.instructor("heavy") and book.train(unit,"heavy",1) == null and team.instructor("assault") != null,
        "重伤教官只影响对应路线")
    team.heal()
    var wrong: Roster.Company = team.enlist(preload("res://data/archers.tres"),2)
    var outsider: Roster.Company = Roster.new().guards
    _check(not book.train(wrong,"heavy",1) and not book.train(outsider,"heavy",1) and not book.train(unit,"other",1)
        and not book.train(unit,"heavy",-1) and not book.train(unit,"heavy",0) and book.coins == coins,
        "只接受本次名册的制式盾卫、合法路线和正数量")
    var reserve: Roster.Company = team.enlist(Roster.GUARD,2)
    var ticket: int = book.hunt.begin()
    book.hunt.cancel(ticket + 1)
    _check(team.deployed and not team.enlist(Roster.GUARD,1) and not team.split(reserve,1)
        and not team.merge(reserve,unit) and not book.train(unit,"heavy",1) and book.coins == coins,
        "遭遇锁保护阵位，不接受错误战斗编号解除")
    book.hunt.cancel(ticket)
    var before: Dictionary = team.snapshot()
    _check(book.train(unit,"heavy",1) == unit and unit.number == 1 and unit.stats == Roster.HEAVY
        and book.coins == coins - 10 and team.snapshot() == before,"整队晋升保留阵位和队号，只扣实际费用")
    _check(not book.train(unit,"assault",1) and not team.merge(reserve,unit) and book.coins == coins - 10,
        "不重复训练或跨兵种合并")
    var kit: Dictionary = team.loadouts()
    _check(kit.size() == 3 and kit.guard_3 == {"troop":Roster.HEAVY} and not kit.has("guard_4"),
        "首位特殊兵只传兵种，后续普通兵不加字段")
    for stats: TroopStats in [Roster.HEAVY,Roster.ASSAULT]:
        _check(stats.role == Roster.GUARD.role and stats.health == Roster.GUARD.health
            and stats.visual_scene == Roster.GUARD.visual_scene,stats.title + "共用原动作及生命上限")
    _check(Roster.HEAVY.shield > Roster.GUARD.shield and Roster.ASSAULT.shield < Roster.GUARD.shield
        and Roster.HEAVY.damage < Roster.GUARD.damage and Roster.ASSAULT.damage > Roster.GUARD.damage
        and Roster.HEAVY.speed < Roster.GUARD.speed and Roster.ASSAULT.speed > Roster.GUARD.speed,
        "重盾卫和突击剑士在防护、攻击和机动上各有取舍")
    return true

func _wounds() -> bool:
    var book: Journey = Journey.new()
    if not _teach(book): return false
    var team: Roster = book.roster
    var unit: Roster.Company = team.enlist(Roster.GUARD,4)
    team.enlist(Roster.GUARD,1)
    var party: Dictionary = book.hunt.party
    party.guard_4 = 0.
    party.guard_5 = 67.25
    if not book.hunt.resolve(book.hunt.begin(),{"party":party,"enemies":book.hunt.enemies.duplicate()}): return false
    book.coins = 29
    var assault: Roster.Company = book.train(unit,"assault",99)
    _check(assault != null and assault.healthy() == 2 and unit.injured() == 2 and book.coins == 9
        and not book.train(unit,"heavy",1),"按余款限额并优先调出健康兵，余额不足不再扣费")
    book.coins = 60
    var heavy: Roster.Company = book.train(unit,"heavy",4)
    _check(heavy != null and heavy.ready() == 1 and heavy.healthy() == 0 and unit.incapacitated() == 1
        and not book.train(unit,"assault",1) and book.coins == 50 and team.strength() == 6 and team.ready() == 7,
        "轻伤可训练，重伤留队，总人数与可战人数不变")
    party = book.hunt.party
    var kits: Dictionary = team.loadouts()
    _check(party.guard_4 == 0. and party.guard_8 == 67.25 and kits.size() == 5 and not kits.has("guard_5")
        and kits.guard_6.troop == Roster.ASSAULT and kits.guard_7.troop == Roster.ASSAULT
        and kits.guard_8.troop == Roster.HEAVY,"跨过重伤和普通兵后，特殊兵快照逐位对应")
    party.guard_7 = 0.
    party.guard_8 = 22.125
    _check(book.hunt.resolve(book.hunt.begin(),{"party":party,"enemies":book.hunt.enemies.duplicate()})
        and team.snapshot().guard_8 == 22.125 and assault.incapacitated() == 1 and heavy.ready() == 1,
        "返程按原编队回写不同兵种伤势")
    _check(not book.transact_hunt("serve","hunt_heal").is_empty() and team.ready() == 8
        and heavy.healthy() == 1 and assault.healthy() == 2 and team.loadouts().guard_8.troop == Roster.HEAVY,
        "公会治疗恢复伤势并保留训练结果")
    return true

func _panel() -> bool:
    var book: Journey = Journey.new()
    var unit: Roster.Company = book.roster.enlist(Roster.GUARD,5)
    var panel: Requests = PANEL.instantiate() as Requests
    root.add_child(panel)
    panel.open(book,"party",ThemeDB.fallback_font)
    var page: Requests.Dossier = panel.dossier
    _check(not page.zones.has("train"),"总览不放常驻训练操作")
    panel.choose("unit_2")
    _check(page.zones.has("train") and page.squad.selected == unit,"选择兵源才出现训练入口")
    panel.choose("train")
    _check(page.squad.state == page.Roll.State.TRAIN and not page.zones.has("train_heavy")
        and not page.zones.has("train_assault") and not page.zones.has("commit_train"),"未学可进详情，但不能提交")
    panel.choose("board_back")
    _check(page.squad.selected == unit and page.zones.has("train"),"返回原兵源")
    if not _teach(book):
        panel.free()
        return false
    book.roster.player.health = 0.
    panel.choose("train")
    _check(not page.zones.has("train_heavy") and page.zones.has("train_assault")
        and page.squad.route == "assault","重伤教官不能指导，仍可选另一教官")
    panel.choose("board_back")
    book.roster.heal()
    book.coins = 9
    panel.choose("train")
    _check(not page.zones.has("commit_train") and not page.zones.has("plus")
        and page.zones.has("details"),"不足一人的费用时仅查看分支")
    panel.choose("confirm")
    panel.choose("details")
    _check(book.coins == 9 and unit.total() == 5,"确认键不能越过费用限制")
    book.coins = 60
    panel.choose("train")
    _check(page.zones.has("train_heavy") and page.zones.has("train_assault"),"同屏可选两条路线")
    panel.choose("train_assault")
    panel.choose("plus")
    var stage := page.squad.stage
    var tray := stage._platforms[unit.number]
    var reserve := book.roster.gear.bag()
    _check(tray.members[0].get_parent().poses == stage._uniforms[Roster.ASSAULT]
        and tray.members[1].get_parent().poses == stage._uniforms[Roster.ASSAULT]
        and tray.members[2].get_parent().poses == stage._uniforms[Roster.GUARD],
        "五人阵台预览两个突击剑士，其余保留盾卫")
    _check(page.squad.amount == 2 and page.squad.route == "assault" and book.coins == 60,
        "预览人数和方向不支付")
    panel.choose("cancel")
    _check(tray.members[0].get_parent().poses == stage._uniforms[Roster.GUARD]
        and tray.members[1].get_parent().poses == stage._uniforms[Roster.GUARD], "取消预览还原制式分件")
    _check(page.squad.selected == unit and book.coins == 60 and unit.total() == 5,"取消不拆队")
    panel.choose("train")
    panel.choose("train_heavy")
    panel.choose("amount_3")
    panel.choose("commit_train")
    panel.choose("commit_train")
    _check(page.squad.selected.stats == Roster.HEAVY and page.squad.selected.total() == 3
        and unit.total() == 2 and book.coins == 30 and not page.zones.has("train"),"确认一次扣费并选中新队")
    var new_tray := stage._platforms[page.squad.selected.number]
    _check(new_tray.members[2].get_parent().poses == stage._uniforms[Roster.HEAVY]
        and book.roster.gear.bag() == reserve, "正式受训三人穿戴重盾制式外观且不消耗背包装备")
    page.review_army(true)
    panel.choose("unit_1")
    panel.choose("train")
    _check(not page.zones.has("train") and page.squad.journey == null and page.squad.state == page.Roll.State.LIST
        and book.coins == 30 and book.roster.strength() == 6,"F7 排练与正式旅程隔离")
    panel.close()
    panel.free()
    return true
