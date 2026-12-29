extends SceneTree
## 验证本次旅程的装备归属和战斗属性，实际持握、伤害由 hunt_battle_tests 覆盖。
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const Gear := preload("res://scripts/atlas/journey_gear.gd")
var checks := 0
var failed := 0

func verify(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        push_error(label)

func _initialize() -> void:
    _test_transfer()
    _test_reserve()
    _test_full_bag()
    print("旅程装备检查 %d 项，失败 %d 项" % [checks, failed])
    quit(1 if failed > 0 else 0)

func _all_ids(team: Roster) -> Array[String]:
    var result := team.gear.bag()
    for person: String in [team.player.id, team.companion.id]:
        for slot: String in Gear.SLOTS:
            var id := team.gear.equipped(person, slot)
            if not id.is_empty(): result.append(id)
    result.sort()
    return result

func _test_transfer() -> void:
    var team := Roster.new(98)
    var gear := team.gear
    var lead := team.player.id
    var ally := team.companion.id
    var original := team.loadouts()
    var all := _all_ids(team)
    var seen := {}
    for id: String in all:
        var item := gear.item(id)
        verify(not seen.has(id) and item.id == id and item.slot in Gear.SLOTS and
            item.texture is AtlasTexture and item.texture.atlas != null and not item.name.is_empty()
            and item.value > 0, "图鉴物件可识别且不重号 " + id)
        seen[id] = true
    verify(all.size() == 11 and original.size() == 2 and team.ready() == 100, "百人队伍只为两人建装备")
    for outfit: Dictionary in original.values():
        verify(outfit.damage == team.guards.stats.damage and outfit.shield == team.guards.stats.shield
            and outfit.armor == 3 and outfit.armor_delta == 0, "初始配发沿用盾卫数值")
    var first := gear.equipped(lead, "shield")
    var second := gear.equipped(ally, "shield")
    verify(first != second and gear.item(first).tint != gear.item(second).tint, "两面圆盾可以分辨")
    verify(gear.give(lead, "shield") and gear.equipped(lead, "shield").is_empty()
        and gear.equipped(ally, "shield") == first and gear.bag().back() == second, "交盾后接收者的原盾入包")
    var looks := team.loadouts()
    verify(looks[lead].shield == 0 and looks[lead].shield_texture == null and
        looks[ally].shield == original[lead].shield and looks[ally].shield_tint == original[lead].shield_tint,
        "转交同时更新外观和格挡")
    var bag := gear.bag()
    verify(not gear.give(lead, "shield") and not gear.unequip(lead, "shield")
        and not gear.equip(lead, first) and not gear.give(ally, "feet")
        and not gear.equip(lead, "missing") and not gear.equip("guard_3", second)
        and not gear.unequip("guard_3", "chest") and not gear.give("guard_3", "helmet")
        and gear.bag() == bag and team.loadouts() == looks and _all_ids(team) == all, "拒绝非法操作且保持原状")
    verify(gear.give(ally, "shield") and gear.bag() == bag and gear.equip(ally, second)
        and team.loadouts() == original and _all_ids(team) == all, "交给空槽再从行囊复原，无复制或丢失")
    verify(Roster.new().loadouts() == original and team.guards.stats.shield == 45, "新旅程和普通兵不受影响")

func _test_reserve() -> void:
    var team := Roster.new()
    var gear := team.gear
    var lead := team.player.id
    var ally := team.companion.id
    var all := _all_ids(team)
    var start := team.loadouts()
    var sword := gear.equipped(lead, "sword")
    var other := gear.equipped(ally, "sword")
    var bag := gear.bag()
    var alternate := bag[0]
    var look := gear.preview(lead, alternate)
    verify(look.damage == 16 and look.shield == 35 and team.loadouts() == start and gear.bag() == bag,
        "试穿赤铜剑有取舍，未确认时不修改队伍")
    verify(gear.preview(lead, other).is_empty() and gear.preview("guard_3", alternate).is_empty()
        and gear.item("").is_empty() and not gear.unequip(lead, "sword"), "不试穿他人装备，主手不能空置")
    gear.item(alternate).damage = 999
    gear.bag().clear()
    team.loadouts()[lead].armor = -10
    verify(gear.equip(lead, alternate) and gear.bag()[0] == sword and team.loadouts()[lead] == look,
        "穿上与试穿相符，外部修改返回值不影响装备")
    verify(gear.give(lead, "sword") and gear.equipped(lead, "sword") == other and
        gear.equipped(ally, "sword") == alternate and team.loadouts()[ally].damage == 16,
        "交出主手时双方互换")
    verify(gear.equip(ally, bag[1]) and gear.equip(ally, bag[2]) and team.loadouts()[ally].shield == 50
        and team.loadouts()[ally].damage == 13 and team.loadouts()[ally].armor_delta == 1,
        "武器、盾和头盔修正叠加")
    verify(gear.unequip(ally, "shield") and team.loadouts()[ally].shield == 0
        and team.loadouts()[ally].damage == 15 and _all_ids(team) == all, "脱盾后格挡不为负数，移除盾的减攻")
    var equipped := team.loadouts()
    team.apply_validated({lead:0., ally:1., "guard_3":25.})
    team.heal()
    verify(team.loadouts() == equipped and team.ready() == 3, "战果、治疗不重发装备")

func _test_full_bag() -> void:
    var team := Roster.new()
    var gear := team.gear
    var all := _all_ids(team)
    for person: String in [team.player.id, team.companion.id]:
        for slot: String in ["shield", "helmet", "chest"]:
            verify(gear.unequip(person, slot), "可卸除 " + slot)
        var look: Dictionary = team.loadouts()[person]
        verify(look.shield_texture == null and look.helmet == null and look.chest == null
            and look.armor == 0 and look.armor_delta == -3, "无防具时外观与护甲一致")
    verify(gear.bag().size() == 9 and _all_ids(team) == all, "全部防具装入行囊后物件总数不变")
    var last := gear.bag()[-1]
    verify(gear.equip(team.player.id, last) and gear.equipped(team.player.id, "chest") == last
        and gear.bag().size() == 8 and _all_ids(team) == all, "末格可取出穿戴")
