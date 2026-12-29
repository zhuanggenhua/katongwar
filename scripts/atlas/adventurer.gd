extends RefCounted
## 一名具名同行者。出身是经历，现职和伤势属于本次旅程；战斗只带走数值快照。
const DATA := preload("res://data/adventurers.tres")
const HEALTH_PER_POINT := 5.0
const MOVE_PER_POINT := 0.04
const RECOVERY_PER_POINT := 0.08
const INTERVAL_PER_POINT := 0.02

var _identity: Dictionary
var _learned: Array[String] = []
var _values: Dictionary[String, int] = {}
var _sources: Dictionary[String, String] = {}
var _main := ""
# 每个野外目标分别记首次有效命中、首次正面格挡。遭遇编号随撤退变化，目标键保持不变。
const HIT := 1
const BLOCK := 2
const LEVELS := [0, 2, 4]
var _practice: Dictionary[String, int] = {}
var _learned_skills: Array[String] = []
var experience := 0
var level: int:
    get: return level_after(0)
var skill_points: int:
    get: return level - _learned_skills.size()
var specialty: String:
    get: return _learned_skills[0] if not _learned_skills.is_empty() else ""
var profession_skill: String:
    get: return DATA.jobs[_main].get("skill","")
var mastered: bool:
    get: return specialty + "_plus" in _learned_skills
var _base_health: float
var deployed := false
var health: float
var stats: TroopStats
var memory := ""

var id: String:
    get: return _identity.id
var name: String:
    get: return _identity.name
var world: String:
    get: return _identity.world
var arrival: String:
    get: return _identity.arrival
var race: String:
    get: return _identity.race
var origin: String:
    get: return _identity.origin
var talent: String:
    get: return _identity.talent
var race_name: String:
    get: return DATA.races[race].name
var origin_name: String:
    get: return DATA.origins[origin].name
var origin_job: String:
    get: return DATA.origins[origin].job
var talent_name: String:
    get: return DATA.talents[talent].name
var talent_effect: String:
    get:
        var source: Dictionary = DATA.talents[talent]
        if source.has("impact_scale"):
            return "受击后退 −%d%%" % roundi(100.0 * (1.0 - float(source.impact_scale)))
        var bonus: Dictionary = source.bonus
        if bonus.has("敏捷"): return "战场移速 +%d%%" % roundi(100.0 * MOVE_PER_POINT * int(bonus["敏捷"]))
        if bonus.has("体质"): return "生命 +%d" % roundi(HEALTH_PER_POINT * int(bonus["体质"]))
        return _describe(bonus)
var main_job: String:
    get: return _main
var job_name: String:
    get: return title_of(_main)

func _init(spec: Dictionary, troop: TroopStats) -> void:
    _identity = spec.duplicate(true)
    _base_health = troop.health
    stats = troop.duplicate() as TroopStats
    _main = origin_job
    _learned.append(_main)
    for job: String in spec.get("learned", []): learn_job(job)
    _rebuild()
    health = stats.health

func known_jobs() -> Array[String]:
    return _learned.duplicate()

func attributes() -> Dictionary[String, int]:
    return _values.duplicate()

func title_of(job: String) -> String:
    return DATA.jobs[job].name if DATA.jobs.has(job) else ""

func learn_job(job: String) -> bool:
    if deployed or job in _learned or not DATA.allows_job(origin, job): return false
    _learned.append(job)
    return true

func change_job(primary: String) -> bool:
    if deployed or primary not in _learned: return false
    if primary == _main: return true
    var ratio := health / stats.health
    _main = primary
    _rebuild()
    health = ratio * stats.health
    return true

func effect_of(job: String) -> String:
    return _describe(DATA.jobs[job].bonus) if DATA.jobs.has(job) else ""

func has_skill(key: String) -> bool:
    return key in _learned_skills

func can_train(route: String) -> bool:
    return not deployed and health > 0.0 and route in ["heavy","assault"] and has_skill(route)

func progress_text() -> String:
    if level == LEVELS.size(): return "满级"
    return "%d / %d" % [experience - LEVELS[level-1], LEVELS[level] - LEVELS[level-1]]

func level_after(gain: int) -> int:
    for i in range(LEVELS.size()-1,-1,-1):
        if experience + gain >= LEVELS[i]: return i+1
    return 1

func skill_restriction(key: String) -> String:
    if not DATA.skills.has(key) or not DATA.skills[key].has("level"): return "职业技能"
    var node: Dictionary = DATA.skills[key]
    if has_skill(key): return "已学会"
    if deployed: return "战斗中"
    if specialty != "" and (node.get("other","") == specialty or node.get("requires",specialty) != specialty):
        return "已选" + DATA.skills[specialty].name
    if node.has("requires") and not has_skill(node.requires): return "先学" + DATA.skills[node.requires].name
    if level < node.level: return "%d 级解锁" % node.level
    if skill_points <= 0: return "还需 1 点"
    return ""

func learn_skill(key: String) -> bool:
    if not skill_restriction(key).is_empty(): return false
    _learned_skills.append(key)
    return true

func practice_gain(events: Dictionary) -> int:
    var gain := 0
    for enemy: String in events:
        var fresh := int(events[enemy]) & ~int(_practice.get(enemy,0))
        gain += int(bool(fresh & HIT)) + int(bool(fresh & BLOCK))
    return mini(gain, int(LEVELS.back())-experience)

func record_practice(events: Dictionary) -> int:
    if deployed: return 0
    var gained := practice_gain(events)
    for enemy: String in events:
        _practice[enemy] = int(_practice.get(enemy,0)) | int(events[enemy])
    experience += gained
    return gained

func _describe(points: Dictionary) -> String:
    var terms := PackedStringArray()
    for attr: String in points:
        if points[attr] != 0: terms.append("%s %+d" % [attr, points[attr]])
    return "　".join(terms)

func heritage() -> String:
    return race_name + "　" + _describe(DATA.races[race].bonus)

func background() -> String:
    return "%s　%s　初职 %s" % [origin_name, _describe(DATA.origins[origin].bonus), title_of(origin_job)]

func breakdown(attr: String) -> String:
    return _sources.get(attr,"")

func battle_effect(attr: String) -> String:
    var amount := _delta(attr)
    match attr:
        "力量": return "攻击 %+d" % amount
        "体质": return "生命上限 %+d" % roundi(HEALTH_PER_POINT * amount)
        "敏捷": return "战场移速 %+d%%" % roundi(100. * MOVE_PER_POINT * amount)
        "灵巧": return "攻击间隔 %+d%%" % roundi(-100. * INTERVAL_PER_POINT * amount)
        "精神": return "受击后稳阵速度 %+d%%" % roundi(100. * RECOVERY_PER_POINT * amount)
    return ""

func _add_points(source: String, points: Dictionary) -> void:
    for attr: String in points:
        var value := int(points[attr])
        if value == 0: continue
        _values[attr] += value
        _sources[attr] += "　%s %+d" % [source,value]

func _rebuild() -> void:
    _values = DATA.baseline.duplicate()
    for attr: String in _values: _sources[attr] = "基础 %d" % _values[attr]
    _add_points(race_name, DATA.races[race].bonus)
    _add_points(origin_name, DATA.origins[origin].bonus)
    _add_points(talent_name, DATA.talents[talent].get("bonus", {}))
    _add_points(job_name, DATA.jobs[_main].bonus)
    stats.health = maxf(1., _base_health + HEALTH_PER_POINT * _delta("体质"))

func _delta(attr: String) -> int:
    return _values[attr] - DATA.baseline[attr]

## 装备已含制式基础伤害。预览、交接、入场只在新生成的装具快照上各合成一次。
func apply_to(look: Dictionary) -> void:
    look.damage = maxf(1., float(look.damage) + _delta("力量"))
    look.max_health = stats.health
    look.profession_skill = profession_skill
    look.specialty = specialty
    look.mastered = mastered
    look.move_scale = 1.0 + MOVE_PER_POINT * _delta("敏捷")
    look.recovery_scale = 1.0 + RECOVERY_PER_POINT * _delta("精神")
    look.cooldown_scale = 1.0 - INTERVAL_PER_POINT * _delta("灵巧")
    look.impact_scale = DATA.talents[talent].get("impact_scale", 1.0)

func return_from_hunt(hp: float) -> void:
    if health > 0.:
        memory = "讨伐巨蛙时负了重伤" if hp <= 0. else (
            "讨伐巨蛙时受了伤" if hp < health else "与巨蛙交手，未添新伤")
    health = hp

func recover() -> void:
    if health < stats.health: memory = "在公会接受治疗，伤势痊愈"
    health = stats.health
