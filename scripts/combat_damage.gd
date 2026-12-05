class_name CombatDamage
extends RefCounted
## 敌我与2D/3D共同消费的盾牌、侧背伤害计算；不持有场景或单位状态。

class Resolution:
    var health: float
    var shield: float
    var blocked: bool = false
    var broken: bool = false
    var flank: bool = false
    var killed: bool = false
    var impact_morale_loss: float = 0.0

static func resolve(health: float, shield: float, amount: float, front: bool, ranged: bool) -> Resolution:
    var result: Resolution = Resolution.new()
    result.health = health
    result.shield = shield
    result.flank = not front
    result.blocked = front and shield > 0.0
    var dealt: float = amount
    if result.blocked:
        result.shield -= amount * 0.7
        dealt *= 0.27 if ranged else 0.35
        if result.shield <= 0.0:
            result.shield = 0.0
            result.broken = true
            result.impact_morale_loss = 2.2
    elif not front:
        dealt *= 1.25
        result.impact_morale_loss = 0.7
    result.health -= dealt
    result.killed = result.health <= 0.0
    return result
