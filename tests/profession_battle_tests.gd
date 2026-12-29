extends SceneTree
## 只替换出战快照，用正式 GF 遭遇、接触队列与战报验证个人能力。
const Hunt := preload("res://scripts/atlas/hunt_battle.gd")
const BODY := preload("res://scenes/monsters/Valley_Frog.tscn")
const GEAR := preload("res://data/journey_gear.tres")
const PARTY := {"guard_1": 105.0, "guard_2": 105.0, "guard_3": 105.0}
const ENEMIES := {"frog_1": 65.0, "frog_2": 65.0, "frog_3": 65.0}
const CENTER := Vector2(650, 50)
var field := Node2D.new()
var session := Hunt.new()
var guards: Array[LegionSoldier]
var frogs: Array[LegionSoldier]
var errors: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func _kit(job: String, specialty: String = "", mastered: bool = false) -> Dictionary:
	return {
		"profession_skill": job, "specialty": specialty, "mastered": mastered,
		"damage": 13.0, "shield": 45.0, "armor_delta": 0.0, "max_health": 105.0,
		"helmet": GEAR.designs.winged_helm.texture, "sword": GEAR.designs.short_sword.texture,
		"shield_texture": GEAR.designs.dawn_shield.texture, "chest": GEAR.designs.guard_coat.texture
	}

func _open(kits: Dictionary, party: Dictionary = PARTY, enemies: Dictionary = ENEMIES) -> bool:
	session.close()
	var ok := await session.open(field, party, enemies, BODY, kits)
	_check(ok, "复用会话，按名册部署")
	if ok:
		guards = session.battle.roster.line.troop.soldiers
		frogs = session.battle.roster.opposition.troop.soldiers
		_check(session.result().practice.is_empty() and session.skill_uses().is_empty(), "新遭遇清空记录")
	return ok

func _strike(actor: LegionSoldier, target: LegionSoldier, damage: float, flush: bool = true) -> LegionStrike:
	var strike := LegionStrike.new(actor, target, damage, false, false)
	actor.strike_ready.emit(strike)
	if flush: session.battle.combat.apply_ready_strikes()
	return strike

func _offense() -> void:
	var rank := Hunt.GUARD.duplicate() as TroopStats
	rank.health = 150.0
	rank.shield = 65.0
	rank.damage = 21.0
	rank.speed = 62.0
	var kits := {"guard_1": _kit("opening"), "guard_2": _kit("execute"), "guard_3": {"troop": rank}}
	var party := PARTY.duplicate()
	party.guard_3 = 135.0
	party.guard_4 = 105.0
	if not await _open(kits, party): return
	var hero := guards[0]
	var peer := guards[1]
	var trained := guards[2]
	var ordinary := guards[3]
	var battle := session.battle
	battle.roster.line.anchor += Vector2.RIGHT * 80.0
	var speed := battle._plan(battle._index[trained]).length()
	var normal := battle._plan(battle._index[ordinary]).length()
	_check(trained.health == 135.0 and trained.max_health == rank.health and trained.shield == rank.shield
		and trained.base_damage == rank.damage and is_equal_approx(speed / normal, rank.speed / Hunt.GUARD.speed)
		and trained._gear.is_empty() and ordinary.max_health == Hunt.GUARD.health and ordinary.shield == 45.0,
		"特训兵同列保留伤势、兵种生命、攻击、盾和移速，不占个人槽")
	kits.guard_1.profession_skill = ""
	for actor in guards: actor.position = CENTER
	for enemy in frogs: enemy.position = CENTER + Vector2.RIGHT * 40.0
	_strike(hero, frogs[0], 10.0, false)
	_strike(hero, frogs[0], 10.0)
	_strike(hero, frogs[1], 10.0)
	_check(frogs[0].health == 41.0 and frogs[1].health == 51.0 and session.skill_uses() == {"guard_1": {"opening": 2}},
		"每个满血目标先手一次，同帧第二击读取第一击后的生命，开战快照不受外部修改")
	_strike(peer, frogs[2], 32.5, false)
	_strike(peer, frogs[2], 10.0)
	_check(frogs[2].health == 16.5 and session.skill_uses().guard_2.execute == 1, "追斩只在实际命中时半血及以下生效")
	_strike(trained, frogs[1], trained.base_damage)
	_strike(frogs[0], hero, 14.0)
	_strike(frogs[0], hero, 14.0)
	_strike(frogs[0], trained, 14.0)
	_strike(frogs[0], ordinary, 14.0)
	var report := session.result()
	var marks := {"guard_1": {"frog_1": 3, "frog_2": 1}, "guard_2": {"frog_3": 1}}
	_check(report.practice == marks and frogs[1].health == 30.0 and is_equal_approx(trained.shield, 55.2),
		"真实命中和正面格挡按敌人去重，普通兵和特训兵无个人经历")
	report.practice.guard_1.clear()
	session.skill_uses().guard_1.clear()
	_check(session.result().practice == marks and session.skill_uses().guard_1.opening == 2, "战报与技能统计均为深拷贝")

func _defense(mastered: bool) -> void:
	if not await _open({"guard_1": _kit("brace", "riposte", mastered), "guard_2": _kit("ambush")}): return
	var hero := guards[0]
	var scout := guards[1]
	var frog := frogs[0]
	hero.position = CENTER
	frog.position = CENTER + Vector2.RIGHT * 40.0
	_strike(frog, hero, 14.0)
	_strike(frog, hero, 2.0)
	_check(is_equal_approx(hero.health, 101.1) and is_equal_approx(hero.shield, 33.8),
		"坚守正面格挡少受两点生命伤害、最低一点，盾耗不变")
	_strike(hero, frog, 10.0, false)
	frog.position.x += 100.0
	session.battle.combat.apply_ready_strikes()
	_check(frog.health == 65.0 and session.result().practice == {"guard_1": {"frog_1": 2}}, "出手后离开射程不记经验或消耗还击")
	frog.position.x -= 100.0
	_strike(hero, frog, 10.0)
	_strike(hero, frog, 10.0)
	_check(frog.health == (37.0 if mastered else 40.0) and session.skill_uses().guard_1 == {"brace": 2, "riposte": 1},
		"还击只消耗一次，重复格挡不叠加，精通加八、普通加五")
	scout.position = CENTER
	_strike(scout, frog, 4.0)
	scout.position = frog.position + Vector2.DOWN * 40.0
	_strike(scout, frog, 4.0)
	_check(frog.health == (22.0 if mastered else 25.0) and session.skill_uses().guard_2.ambush == 1,
		"伏击排除正面，侧击倍率后额外六点")
	var hp := hero.health
	frogs[1].position = CENTER - Vector2.RIGHT * 40.0
	_strike(frogs[1], hero, 4.0)
	hero.shield = 0.0
	frogs[2].position = frog.position
	_strike(frogs[2], hero, 4.0)
	_check(is_equal_approx(hero.health, hp - 9.0) and not hero.combat_state.riposte_ready
		and session.result().practice.guard_1 == {"frog_1": 3}, "背击与无盾正面均不格挡、不蓄还击")

func _cover() -> void:
	if not await _open({"guard_1": _kit("", "cover"), "guard_2": _kit("brace", "cover", true)}): return
	var far := guards[0]
	var near := guards[1]
	var ally := guards[2]
	var frog := frogs[0]
	ally.position = CENTER
	frog.position = CENTER + Vector2.RIGHT * 40.0
	far.position = CENTER - Vector2.DOWN * (3.0 * Hunt.Battle.PX + 0.1)
	near.position = CENTER + Vector2.DOWN * Hunt.HUNT_FILE_GAP * Hunt.Battle.PX
	near.shield = 0.0
	_check(_strike(frog, ally, 10.0).target == ally and session.skill_uses().is_empty(),
		"三米以外或没有盾时不能援护")
	near.shield = 45.0
	far.position = CENTER - Vector2.DOWN * 3.0 * Hunt.Battle.PX
	frog.position = CENTER - Vector2.RIGHT * 40.0
	_check(_strike(frog, ally, 10.0).target == ally, "背后攻击不能援护")
	frog.position = CENTER + Vector2.RIGHT * 40.0
	var hp := ally.health
	var first := _strike(frog, ally, 10.0, false)
	var second := _strike(frog, ally, 10.0, false)
	var third := _strike(frog, ally, 10.0)
	_check(first.target == near and second.target == near and third.target == far and ally.health == hp
		and near.health == 102.0 and near.shield == 31.0 and far.health == 101.5 and far.shield == 38.0,
		"优先最近，精通两次、基础一次，三米边界生效不连锁，援护者受击并触发坚守")
	_check(session.result().practice == {"guard_1": {"frog_1": 2}, "guard_2": {"frog_1": 2}}
		and session.skill_uses() == {"guard_1": {"cover": 1}, "guard_2": {"cover": 2, "brace": 2}}
		and _strike(frog, ally, 10.0).target == ally, "格挡记给援护者，次数用尽正常受击")

func _trained_ranks() -> void:
	var heavy: TroopStats = preload("res://data/heavy_guard.tres")
	var assault: TroopStats = preload("res://data/assault_swordsman.tres")
	var kits := {"guard_1": _kit("opening"), "guard_3": {"troop": heavy}, "guard_4": {"troop": assault}}
	var hp := {"guard_1": 0.0, "guard_2": 0.0, "guard_3": 74.5, "guard_4": 104.0}
	if not await _open(kits, hp): return
	var line := guards[0]
	var sword := guards[1]
	_check(line.shield_sprite.texture == GEAR.designs.kite_shield.texture
		and sword.get_node("Visual/Body/Head/Helmet").texture == GEAR.designs.crested_helm.texture
		and sword.get_node("Visual/HandRight/Sword").modulate == GEAR.designs.copper_sword.tint,
		"按兵种穿戴制式分件，不占用英雄装备")
	_check(guards.size() == 2 and session.member_id(line) == "guard_3" and session.member_id(sword) == "guard_4"
		and line.health == 74.5 and line.shield == heavy.shield and sword.shield == assault.shield
		and line.move_scale < 1.0 and sword.move_scale > 1.0, "重伤者缺席时两种特训兵前移，仍绑定自己的盾、伤势和移速")
	line.position = CENTER
	sword.position = CENTER
	frogs[0].position = CENTER + Vector2.RIGHT * 40.0
	_strike(line, frogs[0], session.battle._attack_damage(line, frogs[0]))
	_strike(sword, frogs[0], session.battle._attack_damage(sword, frogs[0]))
	_check(frogs[0].health == Hunt.FROG.health - heavy.damage - assault.damage
		and session.result().practice.is_empty() and session.result().party == hp,
		"两种特训兵的实战伤害均取自身兵种，缺席者不记经历")

func _sessions() -> void:
	if not await _open({"guard_1": _kit("", "", true)}): return
	guards[0].position = CENTER
	frogs[0].position = CENTER + Vector2.RIGHT * 40.0
	_strike(frogs[0], guards[0], 10.0)
	_strike(guards[0], frogs[0], 10.0)
	_check(frogs[0].health == 55.0 and guards[0].health == 101.5 and session.skill_uses().is_empty()
		and session.result().practice == {"guard_1": {"frog_1": 3}}, "空职业、单独精通没有技能，仍按个人记录实际交手")
	if not await _open({}): return
	guards[0].position = CENTER
	frogs[0].position = CENTER + Vector2.RIGHT * 40.0
	_strike(guards[0], frogs[0], 10.0)
	_strike(frogs[0], guards[0], 10.0)
	_check(session.result().practice.is_empty() and not session.battle.combat.before_strike.is_valid(),
		"旧入口没有个人快照，编号相同也不记个人经历")
	if not await _open({"guard_1": _kit("opening")}, {"guard_1": 105.0}, {"frog_1": 65.0}): return
	for frame in 1800:
		session.tick(Hunt.Battle.STEP)
		if session.battle.winner >= 0: break
	_check(session.battle.winner >= 0 and session.skill_uses() == {"guard_1": {"opening": 1}}
		and session.result().practice == {"guard_1": {"frog_1": 3}}, "原生攻击时刻驱动的一对一实战可结算，先手一次")
	session.close()
	var ok := await session.open_army(field)
	_check(ok and session.battle.actors.size() == 100 and session.result().practice.is_empty()
		and session.skill_uses().is_empty() and not session.battle.combat.before_strike.is_valid(),
		"同一会话转入百人排练，技能、经历和回调不残留")

func _journey() -> void:
	var book := preload("res://scripts/atlas/journey.gd").new()
	var leader := book.roster.player
	var ron := book.roster.companion
	_check(leader.learn_skill("riposte") and ron.learn_skill("cover"), "同职业分别选择还击和援护")
	var ticket := book.hunt.begin()
	if not await _open(book.roster.loadouts(), book.hunt.party, book.hunt.enemies): return
	for frame in 1800:
		session.tick(Hunt.Battle.STEP)
		if session.battle.winner >= 0: break
	var uses := session.skill_uses()
	_check(uses.get(ron.id,{}).get("cover",0) == 1 and uses.get(leader.id,{}).get("riposte",0) > 0,
		"默认三人横列中，接住邻位正面来袭不算侧击，同时也能触发还击")
	var report := session.result()
	_check(book.hunt.resolve(ticket, report) and not book.hunt.resolve(ticket, report), "实战战报只结算一次")
	_check(leader.level >= 2 and ron.level >= 2, "实战命中与格挡使两名冒险者分别升级")
	_check(leader.learn_skill("assault") and ron.learn_skill("heavy"), "两人各自解锁教习")
	var troop := book.train(book.roster.guards, "heavy", 1)
	_check(troop != null and troop.stats == book.Roster.HEAVY and book.hunt.party == report.party, "实战后特训保留个人和普通兵伤势")

func _rematch() -> void:
	var book := preload("res://scripts/atlas/journey.gd").new()
	var ron := book.roster.companion
	_check(ron.learn_skill("cover"), "准备中途撤退")
	var ticket := book.hunt.begin()
	if not await _open(book.roster.loadouts(), book.hunt.party, book.hunt.enemies): return
	for frame in 1800:
		session.tick(Hunt.Battle.STEP)
		if ron.practice_gain(session.result().practice.get(ron.id,{})) >= 2: break
	var report := session.result()
	_check(book.hunt.resolve(ticket, report) and book.hunt.present() and ron.learn_skill("heavy"),
		"未清场撤退也能用真实格挡升级，余敌仍在")
	_check(book.train(book.roster.guards, "heavy", 1) != null, "两次交战之间花费金币特训")
	ticket = book.hunt.begin()
	if not await _open(book.roster.loadouts(), book.hunt.party, book.hunt.enemies): return
	_check(guards[2].assigned_troop == book.Roster.HEAVY and guards[2].health == report.party.guard_3
		and guards[2].shield == book.Roster.HEAVY.shield, "重返原战场的伤员使用特训盾值")
	for frame in 1800:
		session.tick(Hunt.Battle.STEP)
		if session.battle.winner >= 0: break
	var second := session.result()
	var gain := ron.practice_gain(second.practice.get(ron.id,{}))
	var previous := ron.experience
	_check(session.battle.winner == 0 and book.hunt.resolve(ticket, second) and ron.experience == previous + gain
		and book.hunt.proof_count() == 3, "特训后再战并清场，只有新交手给经验，掉落恰好三份")

func _run() -> void:
	root.add_child(field)
	await _offense()
	await _defense(false)
	await _defense(true)
	await _cover()
	await _trained_ranks()
	await _sessions()
	await _journey()
	await _rematch()
	session.close()
	_check(field.get_child_count() == 0, "遭遇释放全部单位")
	field.free()
	print("职业实战检查 ", checks, " 项，失败 ", errors)
	quit(0 if errors.is_empty() else 1)
