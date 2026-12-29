extends RefCounted
## 旅程持有双方的生命记录。公会登记和结算不决定野外能否交战。
const TITLE := "巨蛙"
const AREA := "南门东南草地"
const COUNT := 3
const REWARD := 60
const PROOF := &"frog_tongue"
const PROOF_NAME := "巨蛙舌"
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const MONSTER := preload("res://data/hunt_monster.tres")
enum Stage { AVAILABLE, ACCEPTED, PAID }
var stage := Stage.AVAILABLE
var has_notice := false
var roster: Roster
var party: Dictionary:
    get: return roster.snapshot()
var enemies: Dictionary = {}
var _inventory: Dictionary[StringName,int]
var _serial := 0
var _pending := 0

func _init(inventory: Dictionary[StringName,int] = {}, members: Roster = null) -> void:
    _inventory = inventory
    roster = members if members != null else Roster.new()
    for i in COUNT:
        enemies["frog_%d" % (i + 1)] = MONSTER.health

func kills() -> int:
    var total := 0
    for id: String in enemies:
        if enemies[id] <= 0.0: total += 1
    return total

func present() -> bool:
    return kills() < COUNT

func can_take_notice() -> bool:
    return stage == Stage.AVAILABLE and not has_notice and present() and _pending == 0

func take_notice() -> bool:
    if not can_take_notice(): return false
    has_notice = true
    return true

func active() -> bool:
    return stage == Stage.ACCEPTED and present()

func proof_count() -> int:
    return _inventory.get(PROOF,0)

func ready_to_claim() -> bool:
    return stage != Stage.PAID and _pending == 0 and proof_count() >= COUNT

func redeem() -> bool:
    if not ready_to_claim(): return false
    var left := proof_count() - COUNT
    if left > 0: _inventory[PROOF] = left
    else: _inventory.erase(PROOF)
    has_notice = false
    stage = Stage.PAID
    return true

## 同一份击杀判定供战后预览和旅程入包。只认本场由存活变为死亡的个体。
func drops_in(after: Dictionary) -> int:
    var count := 0
    for id: String in enemies:
        if enemies[id] > 0.0 and after.get(id, enemies[id]) == 0.0: count += 1
    return count

func healthy_count() -> int:
    return roster.ready()

func wounded() -> bool:
    return roster.wounded()

func can_fight() -> bool:
    return present() and _pending == 0 and healthy_count() > 0

func begin() -> int:
    if not can_fight(): return 0
    _serial += 1
    _pending = _serial
    roster.set_deployed(true)
    return _pending

func cancel(id: int) -> void:
    if id > 0 and id == _pending:
        _pending = 0
        roster.set_deployed(false)

## 先完整验证双方，避免残缺快照把逃跑者判死或使伤员复活。
func _valid_health(before: Dictionary, after: Dictionary) -> bool:
    if before.size() != after.size(): return false
    for id: String in before:
        if not after.has(id) or typeof(after[id]) not in [TYPE_FLOAT, TYPE_INT]: return false
        var hp: float = after[id]
        if not is_finite(hp) or hp < 0.0 or hp > before[id]: return false
    return true

func _valid_practice(result: Dictionary) -> bool:
    var events: Variant = result.get("practice",{})
    if not events is Dictionary: return false
    var before := party
    for person: Variant in events:
        if person not in [roster.player.id, roster.companion.id] or before[person] <= 0.: return false
        if not events[person] is Dictionary: return false
        for enemy: Variant in events[person]:
            if not enemy is String or not enemies.has(enemy) or enemies[enemy] <= 0.: return false
            var flags: Variant = events[person][enemy]
            if not flags is int or flags < 1 or flags > 3: return false
            if (flags & Roster.Adventurer.HIT) and result.enemies[enemy] >= enemies[enemy]: return false
            if (flags & Roster.Adventurer.BLOCK) and result.party[person] >= before[person]: return false
    return true

func resolve(id: int, result: Dictionary) -> bool:
    if id <= 0 or id != _pending: return false
    if not result.get("party") is Dictionary or not result.get("enemies") is Dictionary: return false
    if not _valid_health(party, result.party) or not _valid_health(enemies, result.enemies): return false
    if not _valid_practice(result): return false
    var drops := drops_in(result.enemies)
    if drops > 0: _inventory[PROOF] = proof_count() + drops
    roster.apply_validated(result.party)
    for enemy: String in enemies:
        enemies[enemy] = float(result.enemies[enemy])
    if not present(): has_notice = false
    _pending = 0
    roster.set_deployed(false)
    for member: Roster.Adventurer in [roster.player, roster.companion]:
        member.record_practice(result.get("practice",{}).get(member.id,{}))
    return true

func can_heal_at(desk: String) -> bool:
    return desk == "serve" and _pending == 0 and wounded()

func action_at(desk: String) -> String:
    if _pending != 0: return ""
    if desk == "serve" and ready_to_claim(): return "hunt_claim"
    if stage == Stage.AVAILABLE and present() and (desk == "master" or (desk == "serve" and has_notice)):
        return "hunt_accept"
    if can_heal_at(desk): return "hunt_heal"
    return ""

func heal() -> void:
    roster.heal()
