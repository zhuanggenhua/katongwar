class_name BattleCombat
extends RefCounted
## 每场会战独立持有攻击队列和飞行计时。

signal arrow_released(origin: Vector2, target: Vector2, flight_time: float, from_tower: bool, ground_origin: Vector2)
signal hit_resolved(source: Vector2, impact: Vector2, ranged: bool, result: LegionSoldier.HitResult)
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

var _field: LegionBattlefield
var _pending_hits: Array[LegionStrike] = []
var _arrows: Array[FlyingArrow] = []

func _init(field: LegionBattlefield) -> void:
    _field = field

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

        var source: Vector2 = attacker.position
        var damage: float = strike.damage
        if strike.ranged:
            damage *= _field.ranged_damage_at(defender.position)
        elif strike.charge and not attacker.regiment.charge_spent and attacker.regiment.charge_cooldown <= 0.0:
            damage = _apply_charge(attacker.regiment, defender, source, damage)

        var result: LegionSoldier.HitResult = defender.receive_hit(damage, source, strike.ranged)
        hit_resolved.emit(source, defender.position, strike.ranged, result)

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
    _pending_hits.clear()
