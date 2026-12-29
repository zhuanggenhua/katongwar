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

static func resolve(health: float, shield: float, amount: float, front: bool, ranged: bool,
        armor_delta := 0.0, health_bonus := 0.0) -> Resolution:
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
    # 盾耗和侧击倍率结算后，再应用装备护甲与固定生命伤害修正。
    if (armor_delta != 0.0 or health_bonus != 0.0) and dealt > 0.0:
        dealt = maxf(1.0, dealt - armor_delta + health_bonus)
    result.health -= dealt
    # 比例换职和多次格挡会留下约 1e-14 的尾差。战场判定与名册共用精确的零。
    if absf(result.health) < 1e-9: result.health = 0.0
    result.killed = result.health <= 0.0
    return result
