extends SceneTree
## 真实旅程的角色创建、转职、专长、装备和战报边界。
const Contract := preload("res://scripts/atlas/hunt_contract.gd")
const Roster := Contract.Roster
const DATA := Roster.Adventurer.DATA
var checked := 0
var failures := PackedStringArray()

func _check(ok: bool, label: String) -> void:
    checked += 1
    if not ok: failures.append(label)

func _initialize() -> void:
    _backgrounds()
    _jobs()
    _battle()
    _skills()
    print("角色检查 %d 项，失败 %s" % [checked, failures])
    quit(int(not failures.is_empty()))

func _backgrounds() -> void:
    _check(DATA.validate() and DATA.baseline.size() == 9, "九项基础值和配置引用")
    var sample := DATA.leader.duplicate(true)
    sample.id = "visitor"
    sample.world = "异世界"
    for way: String in ["召唤", "穿越", "跨界", "转生"]:
        sample.arrival = way
        var guest := Roster.make_adventurer(sample)
        _check(guest.world == "异世界" and guest.arrival == way and guest.origin == "commoner"
            and guest.main_job == "adventurer" and not guest.learn_job("hero"), way + "不自动授予勇者出身或职业")
    for key: String in DATA.races:
        sample.race = key
        var guest := Roster.make_adventurer(sample)
        _check(guest.race == key and guest.main_job == "adventurer" and guest.origin == "commoner", key + "独立于起源")
    sample.race = "elf"
    var elf := Roster.make_adventurer(sample)
    sample.race = "dwarf"
    var dwarf := Roster.make_adventurer(sample)
    _check(elf.race == "elf" and elf.stats.health == 95.0 and dwarf.stats.health == 115.0
        and elf.attributes()["灵巧"] > dwarf.attributes()["灵巧"], "相同起源、职业、天赋时仍有种族差异")
    sample.race = "human"
    for key: String in DATA.origins:
        sample.origin = key
        var person := Roster.make_adventurer(sample)
        if key in ["chosen", "blessed"]:
            _check(person == null and key not in DATA.common_origins(), "普通来源排除 " + key)
            person = Roster.make_adventurer(sample, true)
        _check(person != null and person.main_job == DATA.origins[key].job, key + "授予初始职业")
    sample.origin = "chosen"
    var chosen := Roster.make_adventurer(sample, true)
    _check(chosen.change_job("warrior") and chosen.origin == "chosen" and chosen.origin_job == "hero"
        and chosen.change_job("hero"), "勇者起源保留，允许转职后换回")
    for bad: Dictionary in [{"id":"guard_3"}, {"race":"?"}, {"origin":"?"}, {"talent":"?"}, {"arrival":"?"},
            {"learned":["hero"]}, {"learned":[42]}, {"learned":"warrior"}, {"name":"  "}]:
        _check(Roster.make_adventurer(DATA.leader.merged(bad, true)) == null, "拒绝非法建档 " + str(bad))
    var same := Roster.make_adventurer(DATA.leader.merged({"talent":"vigorous"}, true))
    var lead := Roster.make_adventurer(DATA.leader)
    _check(same.origin == lead.origin and same.race == lead.race and same.main_job == lead.main_job
        and same.stats.health == 115.0 and lead.stats.health == 105.0, "同族同出身同职，个人天赋独立")
    var isolated := lead.attributes()
    isolated["力量"] = 999
    lead.known_jobs().clear()
    _check(lead.attributes()["力量"] == 10 and lead.known_jobs().size() == 3, "外部读取不改变人物")

func _jobs() -> void:
    var roster := Roster.new()
    var hero := roster.player
    var peer := roster.companion
    var base := roster.loadouts()
    _check(peer.main_job == hero.main_job and peer.origin != hero.origin and peer.talent != hero.talent,
        "初始两名人类冒险者各自保留经历")
    _check(hero.breakdown("灵巧") == "基础 10　平民 +1　冒险者 +2" and hero.battle_effect("灵巧") == "攻击间隔 -6%",
        "属性解释取自实际参与计算的来源")
    _check(not hero.change_job("officer") and not hero.change_job("")
        and not hero.change_job("hero") and roster.loadouts() == base, "非法切换无副作用")
    _check(hero.learn_job("hunter") and not hero.learn_job("hunter") and "hunter" not in peer.known_jobs(), "学职只授予个人一次")
    hero.health = 42.
    _check(hero.change_job("warrior") and hero.stats.health == 115. and hero.health == 46.,
        "转职保留受伤比例")
    var before := roster.loadouts()
    _check(hero.background().ends_with("初职 冒险者") and hero.breakdown("敏捷") == "基础 10　轻足 +2",
        "改修后保留原出身、天赋")
    _check(before[hero.id].damage == 15. and is_equal_approx(before[hero.id].move_scale, 1.08)
        and before[peer.id] == base[peer.id] and Roster.GUARD.health == 105., "只计算当前职业，不影响同伴与制式兵")
    var preview := roster.gear.preview(hero.id, "copper_sword")
    _check(preview.damage == 18. and roster.loadouts() == before and roster.gear.equip(hero.id,"copper_sword")
        and roster.loadouts()[hero.id] == preview, "换装预览和穿戴各应用一次属性")
    for i in 40:
        hero.change_job("scout")
        hero.change_job("adventurer")
    _check(is_equal_approx(hero.health,42.) and hero.stats.health == 105. and roster.loadouts()[hero.id].damage == 16.,
        "反复转职不叠伤害或治疗")
    hero.health = 0.
    _check(hero.change_job("warrior") and hero.health == 0. and roster.ready() == 2, "重伤者转职不能复活")
    roster.heal()
    _check(hero.health == 115. and peer.health == 105. and not roster.wounded(), "按现职个人上限治疗")

func _battle() -> void:
    var book := Contract.new()
    var friend := book.roster.companion
    var ticket := book.begin()
    book.cancel(ticket+1)
    _check(not friend.change_job("guardian") and not friend.learn_job("scout")
        and not book.resolve(ticket,{}) and friend.deployed, "无效战报或编号不解除出战锁")
    book.cancel(ticket)
    _check(friend.change_job("guardian") and friend.change_job("adventurer"), "取消遭遇可重新转职")
    ticket = book.begin()
    var report := book.party
    report[friend.id] = 56.0 * 105.0 / 115.0
    _check(book.resolve(ticket,{"party":report,"enemies":book.enemies.duplicate()})
        and friend.change_job("warrior") and is_equal_approx(friend.health,56.), "已结算伤势随职业延续")
    var actor := preload("res://scripts/soldier_combat.gd").new()
    actor.reset(friend.health, Roster.GUARD.shield, 0, 0)
    var killed := false
    for i in 7:
        var side := Vector2.RIGHT if i < 6 else Vector2.LEFT
        killed = actor.receive_hit(Contract.MONSTER.damage,Vector2.RIGHT,side,false,.1,3).killed
    _check(killed and not actor.alive and actor.health == 0., "生命正好扣尽时不能因浮点尾差仍然可战")
    ticket = book.begin()
    report = book.party
    report[friend.id] = actor.health
    _check(book.resolve(ticket,{"party":report,"enemies":book.enemies.duplicate()}) and book.healthy_count()==2
        and friend.health==0., "战报、名册和下次出战人数一致")
    _check(not CombatDamage.resolve(14.001,0.,14.,true,false).killed, "保留确实大于零的生命")

func _skills() -> void:
    var book := Contract.new()
    var p := book.roster.player
    var friend := book.roster.companion
    _check(p.level==1 and p.skill_points==1 and not p.learn_skill("opening") and not p.learn_skill("heavy"),
        "初始一点只能选择专长，不能购买职业技或跳过前置")
    _check(p.learn_skill("riposte") and friend.learn_skill("cover") and not p.learn_skill("cover")
        and not p.learn_skill("riposte") and p.skill_points==0, "同职业两人选择互斥，不能重复消费")
    _check(p.change_job("scout") and p.profession_skill=="ambush" and p.specialty=="riposte"
        and p.change_job("adventurer") and p.profession_skill=="opening", "换职业同步招式，个人专长保留")
    var id := book.begin()
    var report := {"party":book.party,"enemies":book.enemies.duplicate(),"practice":{}}
    report.party.guard_1 -= 2.
    report.party.guard_2 -= 3.
    report.enemies.frog_1 -= 20.
    for bad: Variant in [null,{"guard_1":{"frog_4":1}},{"guard_3":{"frog_1":1}},{"guard_1":{"frog_1":7}},
            {"guard_1":{"frog_2":1}},{"guard_1":true},{"guard_2":{"frog_1":"1"}}]:
        report.practice=bad
        _check(not book.resolve(id,report) and p.experience==0 and book.party.guard_1==105.,
            "拒绝伪造或无效成长，保留原伤势和待结算状态")
    report.practice={"guard_1":{"frog_1":3},"guard_2":{"frog_1":2}}
    _check(book.resolve(id,report) and p.experience==2 and p.level==2 and friend.experience==1
        and friend.level==1 and not book.resolve(id,report), "战果按实际命中与格挡分别计入本人")
    _check(not p.learn_skill("heavy") and p.learn_skill("assault") and p.can_train("assault")
        and not p.learn_skill("riposte_plus"), "二级时教习和专精竞争同一点数")
    id = book.begin()
    _check(not p.can_train("assault") and not p.learn_skill("riposte_plus") and p.record_practice({"frog_2":3})==0,
        "战中不可训练、学技或绕过战报")
    report.party.guard_1 -= 1.
    report.party.guard_2 -= 1.
    report.enemies.frog_1 -= 10.
    _check(book.resolve(id,report) and p.experience==2 and friend.experience==1, "同一巨蛙撤退再战不重复成长")
    id = book.begin()
    report.party.guard_1 -= 2.
    report.party.guard_2 -= 3.
    report.enemies.frog_2 -= 20.
    report.practice={"guard_1":{"frog_2":3},"guard_2":{"frog_2":3}}
    _check(book.resolve(id,report) and p.level==3 and p.learn_skill("riposte_plus")
        and p.mastered and friend.learn_skill("heavy") and friend.can_train("heavy"), "第二个敌人带来不同成长，精通与教习各自生效")
    var kits := book.roster.loadouts()
    _check(kits[p.id].mastered and kits[p.id].specialty=="riposte" and kits[friend.id].specialty=="cover"
        and not kits[friend.id].mastered, "技能和精通不串人")
    _check(p.practice_gain({"frog_3":3})==0 and p.experience==4, "本阶段经验封顶不溢出")
