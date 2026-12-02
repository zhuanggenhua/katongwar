class_name BattleAllegiances
extends RefCounted
enum Relation { NEUTRAL, ALLIED, HOSTILE }
var relations: Dictionary[Vector2i, Relation] = {}

func set_relation(a: int, b: int, value: Relation) -> void:
    relations[Vector2i(mini(a, b), maxi(a, b))] = value

func relation(a: int, b: int) -> Relation:
    if a == b:return Relation.ALLIED
    return relations.get(Vector2i(mini(a, b), maxi(a, b)), Relation.NEUTRAL)

func hostile(a: LegionRegiment, b: LegionRegiment) -> bool:
    return relation(a.faction_id, b.faction_id) == Relation.HOSTILE
