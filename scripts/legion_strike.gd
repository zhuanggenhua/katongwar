class_name LegionStrike
extends RefCounted
## 攻击开始时锁定目标与伤害，动画只报告该攻击的生效时机。

var attacker: LegionSoldier
var target: LegionSoldier
var damage: float
var ranged: bool
var charge: bool

func _init(source: LegionSoldier, defender: LegionSoldier, amount: float, is_ranged: bool, is_charge: bool) -> void:
    attacker = source
    target = defender
    damage = amount
    ranged = is_ranged
    charge = is_charge
