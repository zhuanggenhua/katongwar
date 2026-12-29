extends RefCounted
## 阵台沿用晴钟名册的字、色和九切。此处只绘制，名单、选择和操作均由 ArmyRoll 提供。
const Roll := preload("res://scripts/atlas/army_roll.gd")
const UI := Roll.UI
const INK := Color("103f35")
const PAPER := Color("f0f4e4")
const SUB := Color("56734c")
const RULE := Color("a1b892")
const GOLD := UI.HONEY
const LIST := preload("res://scripts/atlas/parade_stage.gd").LIST
var c: Roll

func _init(canvas: Roll) -> void:
    c=canvas

func _text(line: String,x: float,y: float,size: int,ink:=INK) -> void:
    c._label(line,x,y,size,ink)

func _rule(y: float) -> void:
    c.draw_line(Vector2(32,y),Vector2(1554,y),RULE,2.,true)

func header(options: bool) -> void:
    # 顶底留白同时裁掉正在进出视口的半排阵台和队签。
    c.draw_rect(Rect2(0,0,1600,LIST.position.y),PAPER)
    c.draw_rect(Rect2(0,LIST.end.y,1600,1000-LIST.end.y),PAPER)
    if c.review:
        _text("部队",94,46,48)
        _text("%d 队"%c.roster.companies.size(),241,47,32,SUB)
        _text("%d 人"%c.roster.strength(),369,47,32,SUB)
    else:
        _text("队伍",94,46,48)
        _text("%d 人"%(c.roster.strength()+2),201,47,31,SUB)
        if c._zones.has("heroes"):
            for i in 2:
                var key:="member_%d"%i
                var box:=c._zones[key]
                if c._hover==key: UI.patch(c,"card",box,Color("d7e6cb"),24.)
                var person:=c.roster.player if i==0 else c.roster.companion
                _text(person.name,box.position.x+110,45,25)
                if person.health<person.stats.health:
                    c.draw_line(Vector2(box.position.x+76,67),Vector2(box.position.x+144,67),RULE,5.)
                    c.draw_line(Vector2(box.position.x+76,67),Vector2(box.position.x+76+68*person.health/person.stats.health,67),Color("b55b43"),5.)
            _action("heroes","角色")
    _rule(87)
    var close:="close_party" if c._zones.has("close_party") else "board_back"
    if close=="close_party":
        c._icon("back",1466,46,33,INK if c._hover=="board_back" else SUB)
    c._icon("close",1544,46,31,Color("ab5135") if c._hover==close else SUB)
    if c.state!=Roll.State.LIST: return
    if options:
        for key: String in c._labels:
            c._tab(key,c._labels[key],key=="filter_%d"%c.filter)
        _text("排序",1143 if c.review else 677,46,22,SUB)
        for i in Roll.SORT_NAMES.size():
            c._tab("sort_%d"%i,Roll.SORT_NAMES[i],c.sorting==i)
    elif c.filter!=0 or c.sorting!=0:
        var info:=PackedStringArray()
        if c.filter!=0: info.append(Roll.NAMES[c.filter])
        if c.sorting!=0: info.append("按%s排序"%Roll.SORT_NAMES[c.sorting])
        _text("　".join(info),600,47,24,SUB)

func scrollbar(track: Rect2, grip: Rect2, held: bool) -> void:
    var x:=track.get_center().x
    c.draw_line(Vector2(x,track.position.y),Vector2(x,track.end.y),Color("b9cda9"),6.,true)
    var tone:=INK if held else Color("65885a")
    var top:=Vector2(x,grip.position.y+6.)
    var end:=Vector2(x,grip.end.y-6.)
    c.draw_line(top,end,tone,12.,true)
    c.draw_circle(top,6.,tone)
    c.draw_circle(end,6.,tone)

func strip(unit: Roll.Company,box: Rect2) -> void:
    var current:=unit==(c.candidate if c.candidate else c.selected)
    var dim:=not current and not c._enabled(unit)
    var x:=box.get_center().x
    var y:=box.end.y-27.
    if unit.stats == Roll.Roster.HEAVY or unit.stats == Roll.Roster.ASSAULT:
        # 两个分支沿用盾卫分件，队签必须能直接辨别兵种。
        var caption: String = "%02d  %s  %d人" % [unit.number, unit.stats.title, unit.total()]
        _text(caption,x,y,23 if box.size.x < 300. else 31,SUB if dim else INK)
        return
    _text("%02d"%unit.number,x-48,y,28,Color("849287") if dim else SUB)
    _text("%d人"%unit.total(),x+32,y,35,SUB if dim else INK)

func _action(key: String,line: String,primary:=false) -> void:
    if not c._zones.has(key): return
    var box:=c._zones[key]
    UI.patch(c,"card",box,Color("c7ddae") if c._hover==key else INK if primary else Color("dce8ce"),24.)
    var ink:=PAPER if primary and c._hover!=key else INK
    _text(line,box.get_center().x,box.get_center().y,25,ink)

func training_box(index: int) -> Rect2:
    return Rect2(261 + index * 366, 879, 353, 104)

func _training_route(choice: String, box: Rect2) -> void:
    var teacher: Roll.Roster.Adventurer = c.roster.instructor(choice)
    var target: TroopStats = Roll.Roster.TRAINING[choice]
    var source: TroopStats = c.selected.stats
    var chosen: bool = teacher != null and choice == c.route
    var hot: bool = teacher != null and c._hover == "train_" + choice
    var fill: Color = Color("d7e6cb") if teacher else Color("e7eddc")
    UI.panel(c,box,GOLD if chosen else fill,INK if chosen or hot else RULE)
    var x: float = box.position.x
    var ink: Color = INK if teacher else SUB
    var requirement: String = "需" + str(Roll.Roster.Adventurer.DATA.skills[choice].name)
    if teacher:
        requirement = "教官 " + teacher.name
    else:
        for person: Roll.Roster.Adventurer in [c.roster.player,c.roster.companion]:
            if person.has_skill(choice) and person.health <= 0.:
                requirement = person.name + "重伤"
                break
    _text(target.title,x+91,910,26,ink)
    _text(requirement,x+249,910,22,INK)
    var changes: String = "攻击%+d　格挡%+d　移速%+d" % [
        target.damage - source.damage, target.shield - source.shield, target.speed - source.speed]
    _text(changes,box.get_center().x,953,21,ink)

func _training(unit: Roll.Company, title: String) -> void:
    _text(title,142,896,25)
    _text("兵源 %d 人" % unit.ready(),142,931,23,SUB)
    _text("%d 金/人　持有 %d 金" % [Roll.Journey.TRAINING_COST,c.journey.coins],142,966,20,SUB)
    var index: int = 0
    for choice: String in Roll.Roster.TRAINING:
        _training_route(choice,training_box(index))
        index += 1
    if not c._zones.has("commit_train"):
        if c.journey.coins < Roll.Journey.TRAINING_COST: _text("金币不足",1193,930,25,Color("a04b31"))
        _action("details","返回")
        return
    var limit: int = c.journey.training_limit(unit)
    _text("%d 人" % c.amount,1098,915 if limit > 1 else 930,25)
    if limit > 1:
        _action("minus","−")
        _action("plus","+")
        var x: float = 1016. + 164. * (c.amount - 1) / (limit - 1)
        c.draw_line(Vector2(1016,965),Vector2(1180,965),RULE,7.,true)
        c.draw_line(Vector2(1016,965),Vector2(x,965),INK,7.,true)
        c.draw_circle(Vector2(x,965),11.,INK)
        c.draw_circle(Vector2(x,965),7.,GOLD)
    _action("details","取消")
    _action("commit_train","训练 · %d 金" % (c.amount * Roll.Journey.TRAINING_COST),true)

func status(unit: Roll.Company) -> void:
    _rule(866.)
    var title:="%02d  %s"%[unit.number,unit.stats.title]
    if c.state == Roll.State.TRAIN:
        _training(unit,title)
        return
    if c.state==Roll.State.SPLIT:
        _text(title,190,899,28)
        _text("调出 %d 人　留 %d 人"%[c.amount,unit.total()-c.amount],190,943,23,SUB)
        _action("minus","−")
        _action("plus","+")
        var part:=float(c.amount-1)/maxi(1,unit.total()-2)
        c.draw_line(Vector2(493,921),Vector2(1049,921),RULE,10.)
        c.draw_line(Vector2(493,921),Vector2(493+556*part,921),INK,10.)
        c.draw_circle(Vector2(493+556*part,921),16.,INK)
        c.draw_circle(Vector2(493+556*part,921),10.,GOLD)
        _action("details","取消")
        _action("commit_split","确认分队",true)
        return
    if c.state==Roll.State.MERGE:
        _text(title,171,920,30)
        var summary:="选择要并入的同兵种队伍"
        if c.candidate:
            summary="%02d 队并入 %02d 队　共 %d 人"%[c.selected.number,unit.number,c.selected.total()+unit.total()]
        _text(summary,751,920,27)
        _action("details","取消")
        _action("commit_merge","确认合并",true)
        return
    _text(title,173,920,30)
    var mild:=unit.injured()-unit.incapacitated()
    var severe:=unit.incapacitated()
    if mild>0: _text("轻伤 %d 人"%mild,393,920,24,SUB)
    if severe>0: _text("重伤 %d 人"%severe,547 if mild>0 else 393,920,24,SUB)
    if c.selected and not c.review:
        var stats:=unit.stats
        var parts:=PackedStringArray(["攻击 %d"%stats.damage,"生命 %d"%stats.health])
        if stats.shield>0: parts.append("格挡 %d"%stats.shield)
        if stats.role==TroopStats.Role.ARCHER: parts.append("射程 %d"%stats.reach)
        if stats.role==TroopStats.Role.GUARD: parts.append("移速 %d"%stats.speed)
        var three_actions: bool = c._zones.has("train") and c._zones.has("split") and c._zones.has("merge")
        _text("　".join(parts),841 if three_actions else 919,920,23,SUB)
    _action("train","训练",true)
    _action("split","分队",not c._zones.has("train"))
    _action("merge","合并")
