extends RefCounted
## 本次旅程的同行者。个人保留身份，普通兵按兵种、剩余生命分组计数。
## 巨蛙样板沿用原三个参战键，第三位起的编号只用于本场战报，不建士兵档案。
const GUARD := preload("res://data/shield_guard.tres")
const HEAVY := preload("res://data/heavy_guard.tres")
const ASSAULT := preload("res://data/assault_swordsman.tres")
const TRAINING: Dictionary[String, TroopStats] = {"heavy": HEAVY, "assault": ASSAULT}

const Adventurer := preload("res://scripts/atlas/adventurer.gd")

static func make_adventurer(spec: Dictionary, story: bool = false) -> Adventurer:
    if not Adventurer.DATA.accepts(spec, story): return null
    return Adventurer.new(spec, GUARD)

class Company:
    const FIRST_SLOT := 3
    var stats: TroopStats
    var number: int = 0
    var _counts: Dictionary[float, int] = {}

    func _init(troop: TroopStats, size: int) -> void:
        stats = troop
        if size > 0: _counts[stats.health] = size

    func total() -> int:
        var n := 0
        for hp: float in _counts: n += _counts[hp]
        return n

    func healthy() -> int:
        return _counts.get(stats.health, 0)

    func incapacitated() -> int:
        return _counts.get(0.0, 0)

    func ready() -> int:
        return total() - incapacitated()

    func injured() -> int:
        return total() - healthy()

    func heal() -> void:
        var size := total()
        _counts.clear()
        if size > 0: _counts[stats.health] = size

    func deploy(snapshot: Dictionary, slot: int = FIRST_SLOT) -> void:
        for hp: float in _counts:
            for i in _counts[hp]:
                snapshot["guard_%d" % slot] = hp
                slot += 1

    func regroup(snapshot: Dictionary, first: int = FIRST_SLOT) -> void:
        var size := total()
        _counts.clear()
        for i in size:
            var hp := float(snapshot["guard_%d" % (first + i)])
            _counts[hp] = _counts.get(hp, 0) + 1

const Gear := preload("res://scripts/atlas/journey_gear.gd")

## 只有外形借用行囊中的款式，人数、盾值与伤害仍由兵种决定。
static func uniform(stats: TroopStats) -> Dictionary:
    var designs := Gear.LIST.designs
    var assault := stats == ASSAULT
    return {
        "helmet": designs.crested_helm.texture if assault else designs.winged_helm.texture,
        "chest": designs.guard_coat.texture,
        "sword": designs.short_sword.texture,
        "sword_tint": designs.copper_sword.tint if assault else Color.WHITE,
        "shield_texture": designs.dawn_shield.texture if assault else designs.kite_shield.texture,
        "shield": stats.shield
    }

var player: Adventurer
var companion: Adventurer
var gear: Gear
var companies: Array[Company] = []
var deployed: bool:
    get: return player.deployed or companion.deployed
var _last_number: int = 0
# 旧三人讨伐入口只读取第一队盾卫。汇总和战果回写始终遍历全部编队。
var guards: Company:
    get:
        for unit in companies:
            if unit.stats == GUARD: return unit
        return Company.new(GUARD,0)

func _init(guard_count: int = 1) -> void:
    if not Adventurer.DATA.validate():
        push_error("起始成员、职业或属性配置不合法，无法建立旅程名册")
        return
    player = make_adventurer(Adventurer.DATA.leader)
    companion = make_adventurer(Adventurer.DATA.companion)
    gear = Gear.new(player, companion, GUARD)
    if guard_count > 0: enlist(GUARD,guard_count)

func enlist(stats: TroopStats, count: int) -> Company:
    if deployed or not stats or count <= 0: return null
    var unit := Company.new(stats,count)
    _last_number += 1
    unit.number = _last_number
    companies.append(unit)
    return unit

func strength() -> int:
    var total: int = 0
    for unit in companies: total += unit.total()
    return total

# 战斗中没有编队入口。编号独立于当前排序、筛选结果及战报阵位。
func split(unit: Company, amount: int) -> Company:
    if deployed or not companies.has(unit) or amount < 1 or amount >= unit.total(): return null
    var extra := enlist(unit.stats,amount)
    extra._counts.clear()
    var healths: Array = unit._counts.keys()
    healths.sort()
    healths.reverse()
    for hp: float in healths:
        var sent := mini(amount,unit._counts[hp])
        unit._counts[hp] -= sent
        if unit._counts[hp] == 0: unit._counts.erase(hp)
        extra._counts[hp] = sent
        amount -= sent
        if amount == 0: break
    return extra

func merge(source: Company, target: Company) -> bool:
    if deployed or source==target or not companies.has(source) or not companies.has(target) or source.stats!=target.stats: return false
    for hp: float in source._counts:
        target._counts[hp] = target._counts.get(hp,0)+source._counts[hp]
    source._counts.clear()
    companies.erase(source)
    return true

func trainable(unit: Company) -> int:
    if deployed or not companies.has(unit) or unit.stats != GUARD: return 0
    return unit.ready()

func instructor(route: String) -> Adventurer:
    if deployed or not TRAINING.has(route): return null
    if player.can_train(route): return player
    if companion.can_train(route): return companion
    return null

func loadouts() -> Dictionary:
    var result: Dictionary = gear.loadouts()
    var first: int = Company.FIRST_SLOT
    for unit in companies:
        # 与 snapshot 使用完全相同的阵位，包括没有出战的重伤者。
        var count: int = unit.total()
        if unit.stats == HEAVY or unit.stats == ASSAULT:
            for slot in range(first, first + count):
                result["guard_%d" % slot] = {"troop": unit.stats}
        first += count
    return result

func set_deployed(active: bool) -> void:
    player.deployed = active
    companion.deployed = active

func ready() -> int:
    var count: int = int(player.health > 0.) + int(companion.health > 0.)
    for unit in companies: count += unit.ready()
    return count

func wounded() -> bool:
    return player.health < player.stats.health or companion.health < companion.stats.health \
        or companies.any(func(unit: Company) -> bool: return unit.injured() > 0)

func heal() -> void:
    player.recover()
    companion.recover()
    for unit in companies: unit.heal()

func snapshot() -> Dictionary:
    var result := {player.id: player.health, companion.id: companion.health}
    for unit in companies: unit.deploy(result,result.size()+1)
    return result

## 由遭遇结算在双方战报一起通过校验后调用，兵员重新合计，不按阵位认人。
func apply_validated(snapshot_hp: Dictionary) -> void:
    player.return_from_hunt(float(snapshot_hp[player.id]))
    companion.return_from_hunt(float(snapshot_hp[companion.id]))
    var first := Company.FIRST_SLOT
    for unit in companies:
        unit.regroup(snapshot_hp,first)
        first += unit.total()
