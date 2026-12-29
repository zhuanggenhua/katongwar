extends RefCounted
## 本次旅程的个人装备。只有两位实名成员有穿戴槽，普通兵仍按兵种配发。
const LIST := preload("res://data/journey_gear.tres")
const Adventurer := preload("res://scripts/atlas/adventurer.gd")
const SLOTS: Array[String] = ["sword", "shield", "helmet", "chest"]
const MAIN_STAT := {"sword":"damage", "shield":"shield", "helmet":"armor", "chest":"armor"}

var _members: Dictionary[String, Adventurer] = {}
var _items: Dictionary[String, Dictionary] = {}
var _worn: Dictionary[String, Dictionary] = {}
var _bag: Array[String] = []
var _other: Dictionary[String, String] = {}
var _issued_armor := 0.0

func _init(leader: Adventurer, companion: Adventurer, troop: TroopStats) -> void:
    _members[leader.id] = leader
    _members[companion.id] = companion
    _other = {leader.id:companion.id, companion.id:leader.id}
    _worn[leader.id] = _issue(leader.id, LIST.leader, troop)
    _worn[companion.id] = _issue(companion.id, LIST.companion, troop)
    for design: String in LIST.reserve:
        _items[design] = _create_item(design, design, troop)
        _bag.append(design)
    _issued_armor = _loadout(leader.id, _worn[leader.id]).armor

func _issue(person: String, designs: Array[String], troop: TroopStats) -> Dictionary:
    var worn := {}
    for design: String in designs:
        var id := person + "_" + design
        var piece := _create_item(id, design, troop)
        _items[id] = piece
        worn[piece.slot] = id
    return worn

## 初始剑与盾沿用盾卫数值，款式只写相对加减。临时快照不回写兵种和目录资源。
func _create_item(id: String, design: String, troop: TroopStats) -> Dictionary:
    var spec: Dictionary = LIST.designs[design]
    var piece := {
        "id":id, "name":spec.name, "slot":spec.slot, "texture":spec.texture,
        "tint":spec.get("tint", Color.WHITE),
        "damage":(troop.damage if spec.slot == "sword" else 0.0) + float(spec.get("damage_bonus", 0)),
        "shield":(troop.shield if spec.slot == "shield" else 0.0) + float(spec.get("shield_bonus", 0)),
        "armor":float(spec.get("armor", 0))
    }
    piece.value = piece[MAIN_STAT[spec.slot]]
    return piece

func item(id: String) -> Dictionary:
    return _items[id].duplicate() if _items.has(id) else {}

func bag() -> Array[String]:
    return _bag.duplicate()

func equipped(person: String, slot: String) -> String:
    return _worn[person].get(slot, "") if _worn.has(person) else ""

func worn_items(person: String) -> Dictionary:
    return _worn.get(person, {}).duplicate()

func equip(person: String, id: String) -> bool:
    var index := _bag.find(id)
    if index < 0 or not _worn.has(person): return false
    var slot: String = _items[id].slot
    var previous := equipped(person, slot)
    if previous.is_empty(): _bag.remove_at(index)
    else: _bag[index] = previous
    _worn[person][slot] = id
    return true

func unequip(person: String, slot: String) -> bool:
    var id := equipped(person, slot)
    if slot == "sword" or id.is_empty(): return false
    _worn[person].erase(slot)
    _bag.append(id)
    return true

## 现有近战动作需要一柄剑，交剑时双方交换。其余部位交接后，接收者的旧件回行囊。
func give(person: String, slot: String) -> bool:
    var id := equipped(person, slot)
    if id.is_empty(): return false
    var other := _other[person]
    var previous := equipped(other, slot)
    if slot == "sword":
        if previous.is_empty(): return false
        _worn[person][slot] = previous
    else:
        _worn[person].erase(slot)
        if not previous.is_empty(): _bag.append(previous)
    _worn[other][slot] = id
    return true

func preview(person: String, id: String) -> Dictionary:
    if not _worn.has(person) or id not in _bag: return {}
    var candidate := _worn[person].duplicate()
    candidate[_items[id].slot] = id
    return _loadout(person, candidate)

func loadouts() -> Dictionary:
    var result := {}
    for person: String in _worn:
        result[person] = _loadout(person, _worn[person])
    return result

func _loadout(person: String, worn: Dictionary) -> Dictionary:
    var look := {
        "damage":0.0, "shield":0.0, "armor":0.0,
        "sword":null, "shield_texture":null, "helmet":null, "chest":null,
        "sword_tint":Color.WHITE, "shield_tint":Color.WHITE
    }
    for slot: String in worn:
        var piece := _items[worn[slot]]
        look.damage += piece.damage
        look.shield += piece.shield
        look.armor += piece.armor
        look["shield_texture" if slot == "shield" else slot] = piece.texture
        if slot == "sword" or slot == "shield":
            look[slot + "_tint"] = piece.tint
    look.shield = maxf(0.0, look.shield)
    look.armor_delta = look.armor - _issued_armor
    _members[person].apply_to(look)
    return look
