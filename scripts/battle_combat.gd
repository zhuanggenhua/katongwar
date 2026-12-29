class_name BattleCombat
extends RefCounted
## 每场会战独立持有攻击队列和飞行计时。

signal arrow_released(origin: Vector2, target: Vector2, flight_time: float, from_tower: bool, ground_origin: Vector2)
signal hit_resolved(source: Vector2, impact: Vector2, ranged: bool, result: LegionSoldier.HitResult)
signal strike_resolved(strike: LegionStrike, result: LegionSoldier.HitResult)
signal charge_resolved(defender_title: String, flank: bool)

const ARROW_FLIGHT_TIME: float = 0.3
const TOWER_ARROW_FLIGHT_TIME: float = 0.48
const MELEE_REACH_ALLOWANCE: float = 28.0
const CHARGE_COOLDOWN: float = 12.0

class FlyingArrow:
    var strike: LegionStrike
    var remaining: float

    func _init(released_strike: LegionStrike, flight_time: float) -> void:
        strike = released_strike
        remaining = flight_time

class FlyingRamArrow:
    var target: SiegeRam
    var amount: float
    var source_team: int
    var remaining: float

    func _init(ram: SiegeRam, damage: float, team: int, flight_time: float) -> void:
        target = ram
        amount = damage
        source_team = team
        remaining = flight_time

var _field: LegionBattlefield
## 仅在遭遇有个人能力时绑定。通过死亡、射程复核的命中才可改向或消耗能力。
var before_strike: Callable
var _pending_hits: Array[LegionStrike] = []
var _arrows: Array[FlyingArrow] = []
var _ram_arrows: Array[FlyingRamArrow] = []

func _init(field: LegionBattlefield) -> void:
    _field = field

func damage_structure(target: SiegeStructure, amount: float, source_team: int) -> float:
    if not is_instance_valid(target) or target.team == source_team or target.destroyed:
        return 0.0
    return target.receive_damage(amount)

func damage_ram(target: SiegeRam, amount: float, source_team: int, ranged: bool) -> float:
    if not is_instance_valid(target) or target.team == source_team or target.destroyed:
        return 0.0
    return target.receive_hit(amount, ranged)

## 与士兵对士兵的 LegionStrike 分离；返回是否成功发动。
func attack_ram(attacker: LegionSoldier, target: SiegeRam, ranged: bool, origin_cover: Rect2 = Rect2()) -> bool:
    if not is_instance_valid(attacker) or not attacker.alive or not is_instance_valid(target) or target.destroyed:
        return false
    var regiment: LegionRegiment = attacker.regiment
    if regiment == null or regiment.team == target.team or regiment.routing or regiment.withdrawn or attacker.cooldown > 0.0 or attacker.attack_time > 0.0:
        return false
    var ground_origin: Vector2 = _field.to_local(attacker.global_position)
    var ram_position: Vector2 = _field.to_local(target.global_position)
    var from_tower: bool = attacker.tower_height > 0.0
    var reach: float = regiment.stats.reach + (70.0 if ranged and from_tower else (MELEE_REACH_ALLOWANCE if not ranged else 0.0))
    if ground_origin.distance_to(ram_position) > reach:
        return false
    if ranged and not _field.clear_shot(ground_origin, ram_position, origin_cover):
        return false
    if not attacker.begin_structure_attack(ranged):
        return false
    var damage: float = regiment.stats.damage
    if ranged:
        if not from_tower and ground_origin.distance_to(ram_position) < 65.0:
            damage *= 0.45
        damage *= _field.ranged_damage_at(ram_position)
        var flight_time: float = TOWER_ARROW_FLIGHT_TIME if from_tower else ARROW_FLIGHT_TIME
        _ram_arrows.append(FlyingRamArrow.new(target, damage, regiment.team, flight_time))
        arrow_released.emit(attacker.torso_position(), ram_position, flight_time, from_tower, ground_origin)
    else:
        damage_ram(target, damage, regiment.team, false)
    return true

func queue_strike(strike: LegionStrike) -> void:
    if not strike.ranged:
        _pending_hits.append(strike)
        return

    var attacker: LegionSoldier = strike.attacker
    var from_tower: bool = attacker.tower_height > 0.0
    var flight_time: float = TOWER_ARROW_FLIGHT_TIME if from_tower else ARROW_FLIGHT_TIME
    _arrows.append(FlyingArrow.new(strike, flight_time))
    arrow_released.emit(attacker.torso_position(), strike.target.torso_position(), flight_time, from_tower, attacker.position)

func advance_projectiles(delta: float) -> void:
    for index: int in range(_ram_arrows.size() - 1, -1, -1):
        var ram_arrow: FlyingRamArrow = _ram_arrows[index]
        ram_arrow.remaining -= delta
        if ram_arrow.remaining <= 0.0:
            damage_ram(ram_arrow.target, ram_arrow.amount, ram_arrow.source_team, true)
            _ram_arrows.remove_at(index)
    # 同一帧到达时，沿用后发箭矢先入结算队列的顺序。
    for index: int in range(_arrows.size() - 1, -1, -1):
        var arrow: FlyingArrow = _arrows[index]
        arrow.remaining -= delta
        if arrow.remaining <= 0.0:
            _pending_hits.append(arrow.strike)
            _arrows.remove_at(index)

func apply_ready_strikes() -> void:
    var strikes: Array[LegionStrike] = _pending_hits
    _pending_hits = []
    for strike: LegionStrike in strikes:
        var attacker: LegionSoldier = strike.attacker
        var defender: LegionSoldier = strike.target
        if not defender.alive or defender.regiment.withdrawn:
            continue
        if not strike.ranged and attacker.position.distance_to(defender.position) > attacker.regiment.stats.reach + MELEE_REACH_ALLOWANCE:
            continue

        var health_bonus := 0.0
        # 援护者接住原本朝向友军的这一击。保留来袭方向，避免把横向站位算成侧击。
        var source := attacker.position
        if before_strike.is_valid():
            health_bonus = before_strike.call(strike)
            if strike.target != defender: source += strike.target.position - defender.position
            defender = strike.target
        var damage: float = strike.damage
        if strike.ranged:
            damage *= _field.ranged_damage_at(defender.position)
        elif strike.charge and not attacker.regiment.charge_spent and attacker.regiment.charge_cooldown <= 0.0:
            damage = _apply_charge(attacker.regiment, defender, source, damage)

        var result: LegionSoldier.HitResult = defender.receive_hit(damage, source, strike.ranged, health_bonus)
        strike_resolved.emit(strike, result)
        hit_resolved.emit(attacker.position, defender.position, strike.ranged, result)

func _apply_charge(attacking_regiment: LegionRegiment, defender: LegionSoldier, source: Vector2, damage: float) -> float:
    var defending_regiment: LegionRegiment = defender.regiment
    var flank: bool = defending_regiment.facing.dot(defender.position.direction_to(source)) < 0.15
    var braced: bool = defending_regiment.stats.role == TroopStats.Role.SPEAR and not flank and defending_regiment.order_text == "坚守"
    defending_regiment.lose_morale(2.0 if braced else (23.0 if flank else 8.0))
    attacking_regiment.charge_spent = true
    attacking_regiment.charge_cooldown = CHARGE_COOLDOWN
    charge_resolved.emit(defending_regiment.stats.title, flank)
    return damage * (1.15 if braced else 2.1)

func clear() -> void:
    _arrows.clear()
    _ram_arrows.clear()
    _pending_hits.clear()
