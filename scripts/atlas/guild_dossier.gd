extends Node2D
## 屏幕空间名册。英雄入口与编队同屏，队伍的事实只读自本次旅程。
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Tiles := preload("res://scripts/atlas/muster_tiles.gd")
const Roll := preload("res://scripts/atlas/army_roll.gd")
const Parade := preload("res://scripts/atlas/parade.gd")
const Journey := preload("res://scripts/atlas/journey.gd")
const Gear := preload("res://scripts/atlas/journey_gear.gd")
const LABELS := {"sword":"主手","shield":"副手","helmet":"头部","chest":"衣甲"}
const TRAITS := {"damage":"攻击","shield":"格挡","armor":"护甲"}
const ICONS := {"damage":"sword","shield":"shield","armor":"armor"}
const INK := ValleyUI.INK
const TEAL := ValleyUI.TEAL
const GOLD := ValleyUI.HONEY
const CREAM := ValleyUI.CREAM
const MINT := ValleyUI.MINT
const SUB := Color("b4ded3")
const RED := Color("ff9376")
const BOARD := Vector2(1600,1000)
const NAMEPLATE := Rect2(94,124,558,107)
const ATTRIBUTE_GRID := Rect2(793,270,695,504)
const SHEET := Rect2(728,123,810,816)
const TABS := {"kit":"装备","skills":"技能","stats":"属性"}
const Lessons := preload("res://scripts/atlas/guild_lessons.gd")
enum View { HEROES, OUTFIT, ARMY }
@export var landscape: Texture2D
@export var dock: Texture2D
var _ink := ShaderMaterial.new()
var mode := View.ARMY
var _return_view := View.ARMY
var member := 0
var slot := "shield"
var selection := ""
var zones: Dictionary[String, Rect2] = {}
var hovered := ""
var book: Journey
var font: Font
var _hint := ""
var section := "kit"
var lessons := Lessons.new()
var _person: Journey.Roster.Adventurer
var _gear: Gear
var _outfit: Dictionary
var _shown: Dictionary
var _backdrop := Rect2(Vector2.ZERO,BOARD)
@onready var figure: LegionSoldier = $Figure
@onready var heroes: Array[LegionSoldier] = [$Guard1,$Guard2]
@onready var squad: Parade = $Squad

func _ready() -> void:
    _ink.shader = preload("res://scripts/atlas/dossier_ink.gdshader")
    visibility_changed.connect(_update_playback)
    _update_playback()
    _pose(figure)
    for child in heroes:
        _pose(child)
        child.z_index=1

func _update_playback() -> void:
    process_mode = PROCESS_MODE_INHERIT if is_visible_in_tree() else PROCESS_MODE_DISABLED

func _pose(actor: LegionSoldier) -> void:
    for part: Node in actor.find_children("*","Sprite2D",true,false):
        (part as Sprite2D).material = _ink
    actor.animation.play(&"Idle")
    actor.animation.seek(.17 * actor.get_index(),true)
    actor.cape.modulate = Color("a9dfff")

func open(journey: Journey, face: Font) -> void:
    book = journey
    font = face
    squad.bind(book.roster,font,_ink)
    squad.journey=book
    _gear = book.roster.gear
    _switch(View.ARMY,0)
    show()

func _switch(view: View, index: int) -> void:
    if view==View.OUTFIT and mode!=View.OUTFIT: _return_view=mode
    if view!=View.OUTFIT or mode!=View.OUTFIT: section="kit"
    mode = view
    member = index
    _person = book.roster.player if index == 0 else book.roster.companion
    slot = "shield"
    selection = ""
    _hint = ""
    lessons.focus_member(_person)
    squad.options_open = false
    squad.state = Roll.State.LIST
    squad.candidate = null
    hovered = ""
    _refresh()

func review_army(small: bool=false) -> void:
    squad.bind(preload("res://scripts/atlas/army_review.gd").build(small),font,_ink,true)
    _switch(View.ARMY,member)

func _refresh() -> void:
    zones={}
    figure.visible = mode==View.OUTFIT
    squad.visible = mode==View.ARMY
    squad.process_mode = PROCESS_MODE_INHERIT if squad.visible else PROCESS_MODE_DISABLED
    for hero in heroes: hero.visible = mode==View.HEROES
    queue_redraw()
    if mode==View.ARMY:
        squad.arrange(zones)
        if squad.review or squad.state!=Roll.State.LIST: return
        var kits:=book.roster.loadouts()
        zones["heroes"]=Rect2(1291,16,126,60)
        for i in heroes.size():
            var x:=939+i*173
            var hero:=heroes[i]
            hero.visible=true
            hero.wear(kits[_hero(i).id])
            hero.position=Vector2(x+42,76)
            hero.scale=Vector2.ONE*.84
            zones["member_%d"%i]=Rect2(x,8,165,74)
        return
    zones["army"]=Rect2(1114,17,222,78)
    zones["heroes"]=Rect2(866,17,222,78)
    zones["close_party"]=Rect2(1508,10,72,72)
    if mode==View.OUTFIT: zones["board_back"]=Rect2(1426,10,72,72)
    var looks := book.roster.loadouts()
    _outfit = looks[_person.id]
    _shown = _outfit if selection.is_empty() else _gear.preview(_person.id,selection)
    if mode==View.HEROES:
        for i in heroes.size():
            var x := 510 + i*580
            var hero := heroes[i]
            hero.wear(looks[_hero(i).id])
            hero.position = Vector2(x,504)
            hero.scale = Vector2.ONE * (4.42 if i==member else 3.93)
            zones["member_%d"%i] = Rect2(x-212,144,424,563)
        zones["equipment"] = Rect2(1230,835,252,92)
        for i in Gear.SLOTS.size():
            zones["quick_"+Gear.SLOTS[i]] = Rect2(345+i*204,821,119,119)
        return
    figure.wear(_shown)
    figure.position = Vector2(370,508)
    figure.scale = Vector2.ONE*4.33
    zones["member_prev"] = Rect2(55,338,72,72)
    zones["member_next"] = Rect2(613,338,72,72)
    var at := 772.
    for tab: String in TABS:
        zones["tab_"+tab] = Rect2(at,146,228,66)
        at += 247.
    if section=="skills":
        lessons.arrange(_person,zones)
        return
    if section=="stats": return
    for i in Gear.SLOTS.size():
        zones["slot_"+Gear.SLOTS[i]] = Rect2(797+184*i,250,126,126)
    var count := _gear.bag().size()
    for i in count:
        var step := minf(136.,686./count)
        var side := minf(102.,step-7.)
        zones["bag_%d"%i] = Rect2(807+step*i,550-side*.5,side,side)
    var a := Rect2(795,808,241,76)
    var b := Rect2(1056,808,416,76)
    if selection != "":
        zones["gear_cancel"] = a
        zones["gear_equip"] = b
    elif _gear.equipped(_person.id,slot) != "":
        if slot != "sword": zones["gear_remove"] = a
        zones["gear_give"] = b if slot!="sword" else a.merge(b)

func register_inputs(hud: Control, pointer: Vector2) -> void:
    var ratio := minf(hud.size.x/BOARD.x,hud.size.y/BOARD.y)
    if ratio<=0.: return
    var origin := (hud.size-BOARD*ratio)*.5
    if scale.x!=ratio or position!=origin:
        position=origin
        scale=Vector2.ONE*ratio
        var cover := maxf(hud.size.x/BOARD.x,hud.size.y/BOARD.y)/ratio
        _backdrop=Rect2((BOARD-BOARD*cover)*.5,BOARD*cover)
        queue_redraw()
    var over := ""
    for key: String in zones:
        var r := Rect2(origin+zones[key].position*ratio,zones[key].size*ratio)
        hud.register_target(key,r)
        if r.has_point(pointer): over=key
    # 提示复用下方的说明位置，不占用按钮或阻挡其他操作。
    if mode==View.OUTFIT:
        var local := (pointer-origin)/ratio
        if NAMEPLATE.has_point(local): over="heritage"
        elif Rect2(94,851,558,62).has_point(local): over="experience"
        elif section=="stats" and ATTRIBUTE_GRID.has_point(local):
            over=Journey.Roster.Adventurer.DATA.ATTRIBUTES[int((local.y-ATTRIBUTE_GRID.position.y)/56.)]
    if over!=hovered:
        hovered=over
        if mode==View.ARMY: squad.hover(over)
        queue_redraw()

func list_input(event: InputEvent) -> bool:
    if mode!=View.ARMY: return false
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F: act("options")
            KEY_HOME: act("top")
            KEY_END: act("bottom")
            _: return false
        return true
    if event is InputEventMouse:
        return squad.scroll_input(event,to_local(event.position))
    if event is InputEventPanGesture:
        return squad.scroll_input(event,to_local(event.position))
    return false

func act(key: String) -> String:
    if key=="close_party": return "close"
    if squad.review and key in ["heroes","member_0","member_1","switch_tab"]: return ""
    if key in ["board_back","cancel"]:
        if mode==View.ARMY and squad.options_open: key="options"
        elif selection!="": key="gear_cancel"
        elif mode==View.OUTFIT: key="army" if _return_view==View.ARMY else "heroes"
        elif mode==View.HEROES: key="army"
        elif squad.state!=Roll.State.LIST: key="details"
        elif squad.selected and not squad.review:
            squad.selected=null
            hovered=""
            _refresh()
            return ""
        else: return "close"
    if key=="switch_tab":
        if squad.state!=Roll.State.LIST: return ""
        key="heroes" if mode==View.ARMY else "army"
    if key=="heroes" or key=="army":
        _switch(View.HEROES if key=="heroes" else View.ARMY,member)
        return ""
    if mode==View.ARMY:
        if key in ["member_0","member_1"] and zones.has(key):
            _switch(View.OUTFIT,int(key.right(1)))
            return ""
        squad.act(key)
        hovered=""
        _refresh()
        return ""
    if key in ["member_prev","member_next"]:
        _switch(mode,posmod(member+(1 if key=="member_next" else -1),heroes.size()))
    elif mode==View.HEROES:
        if key=="confirm": key=hovered if hovered.begins_with("member_") else "equipment"
        if key=="equipment": _switch(View.OUTFIT,member)
        elif key.begins_with("quick_") and zones.has(key):
            _switch(View.OUTFIT,member)
            _equip("slot_"+key.trim_prefix("quick_"))
        elif key in ["member_0","member_1"]: _switch(View.OUTFIT,int(key.right(1)))
    elif key.begins_with("tab_") and zones.has(key):
        section=key.trim_prefix("tab_")
        _hint=""
        selection=""
        hovered=""
        _refresh()
    elif section=="skills":
        if key in ["confirm","learn_skill"] and hovered.begins_with("job_"): return ""
        if lessons.act(key,_person,zones):
            hovered=""
            _refresh()
    elif key=="confirm" and selection!="": _equip("gear_equip")
    elif zones.has(key): _equip(key)
    return ""

func _equip(key: String) -> void:
    _hint = ""
    var id := _person.id
    if key.begins_with("slot_"):
        slot = key.trim_prefix("slot_")
        selection = ""
    elif key.begins_with("bag_"):
        selection = _gear.bag()[int(key.trim_prefix("bag_"))]
        slot = _gear.item(selection).slot
    else:
        var current := _gear.item(_gear.equipped(id,slot))
        match key:
            "gear_equip":
                if not _gear.equip(id,selection): _hint = "装备已不在行囊中"
            "gear_remove":
                if _gear.unequip(id,slot): _hint = "%s已放回行囊" % current.name
            "gear_give":
                if _gear.give(id,slot):
                    _hint = "已与%s交换主手" % _recipient() if slot == "sword" else "%s已交给%s" % [current.name,_recipient()]
        selection = ""
    _refresh()

func _hero(i: int) -> Journey.Roster.Adventurer:
    return book.roster.player if i==0 else book.roster.companion

func _recipient() -> String:
    return book.roster.companion.name if member == 0 else "领队"

func _text(line: String, x: float, y: float, px := 27, tint := CREAM) -> void:
    var w := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
    draw_string(font,Vector2(x-w*.5,y+(font.get_ascent(px)-font.get_descent(px))*.5).round(),line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _art(key: String, x: float, y: float, side: float, tint := Color.WHITE) -> void:
    ValleyUI.icon(self,key,Rect2(x-side*.5,y-side*.5,side,side),tint)

func _button(id: String, title: String, active: bool, key: String="") -> void:
    var r := zones[id]
    var dye: Color = GOLD if active else TEAL
    if hovered==id: dye=dye.lightened(.16)
    ValleyUI.patch(self,"card",r,dye,24.)
    ValleyUI.patch(self,"rim",r,CREAM if hovered==id else Color("cc8e25") if active else Color("60aa9b"),24.)
    var c := INK if active else CREAM
    if key!="": _art(key,r.end.x-49,r.get_center().y,36,c)
    _text(title,r.get_center().x-(18 if key!="" else 0),r.get_center().y,30,c)

func _round(id: String, key: String) -> void:
    var r:=zones[id]
    ValleyUI.icon(self,"orb",r,INK)
    ValleyUI.icon(self,"orb",r.grow(-5),GOLD if hovered==id else CREAM)
    ValleyUI.icon(self,key,r.grow(-20),INK)

func _draw() -> void:
    if book==null: return
    if mode==View.ARMY:
        draw_rect(_backdrop,Color("f0f4e4"))
        return
    draw_texture_rect(landscape,_backdrop,false)
    _text(TABS[section] if mode==View.OUTFIT else "角色",249,49,53)
    if mode==View.OUTFIT:
        _art("back",1462,46,36,GOLD if hovered=="board_back" else INK)
    for key: String in ["heroes","army"]:
        var box:=zones[key]
        var active:=key=="heroes" and mode==View.HEROES
        if active or hovered==key: ValleyUI.patch(self,"card",box,INK if active else Color("ffe39e"),24.)
        _text("队伍" if key=="army" else "成员",box.get_center().x,53,31,CREAM if active else INK)
    _art("close",1544,46,31,RED if hovered=="close_party" else INK)
    match mode:
        View.HEROES: _overview()
        View.OUTFIT: _wardrobe()

func _shadow(actor: LegionSoldier) -> void:
    var width := 52.*actor.scale.x
    draw_texture_rect(ValleyUI.ART.get_icon("orb",&"Valley"),Rect2(actor.position-Vector2(width*.5,width*.075),Vector2(width,width*.16)),false,Color("193b2870"))

func _meter(box: Rect2, fraction: float) -> void:
    ValleyUI.patch(self,"panel",box,Color("032d32"),8.)
    var filled:=box.grow(-4)
    filled.size.x *= clampf(fraction,0,1)
    ValleyUI.patch(self,"panel",filled,MINT if fraction>.45 else RED,5.)

func _hp(person: Journey.Roster.Adventurer) -> String:
    return "%s / %d" % [ValleyUI.health_text(person.health),person.stats.health]

func _overview() -> void:
    for i in heroes.size():
        var hero := _hero(i)
        var x := heroes[i].position.x
        var active := i==member
        _shadow(heroes[i])
        if active: _art("diamond",x,171,55,GOLD)
        var b:=Rect2(x-206,553,412,149)
        var hot:=hovered=="member_%d"%i
        if hot: ValleyUI.patch(self,"card",b,Color("fff6c3aa"),24.)
        _art("crown" if i==0 else "medal",x-140,582,46)
        _text(hero.name,x-75,582,34,INK)
        _art("heart",x+7,582,32)
        _text(_hp(hero),x+88,582,25,INK)
        _meter(Rect2(x-151,610,302,20),hero.health/hero.stats.health)
        var style: String = hero.DATA.skills[hero.specialty].name if hero.specialty!="" else hero.talent_name
        _text("%d 级  %s  ·  %s"%[hero.level,hero.job_name,style],x,665,26,INK)
    var base := Rect2(_backdrop.position.x,427,_backdrop.size.x,573)
    draw_texture_rect(dock,base,false)
    if _backdrop.end.y>BOARD.y:
        draw_texture_rect_region(dock,Rect2(0,1000,BOARD.x,_backdrop.end.y-1000),Rect2(0,dock.get_height()-4,dock.get_width(),4))
    _text(_person.name,202,854,38,GOLD)
    _text("领队" if member==0 else "同伴",202,909,24,SUB)
    for i in Gear.SLOTS.size():
        var item := _gear.item(_gear.equipped(_person.id,Gear.SLOTS[i]))
        var key := "quick_"+Gear.SLOTS[i]
        _cell(zones[key],item,false,hovered==key)
    _button("equipment","装备",true,"right")

func _cell(box: Rect2, item: Dictionary, selected: bool, hot: bool) -> void:
    ValleyUI.icon(self,"tile",box, GOLD if selected else CREAM if not item.is_empty() else Color("307976"))
    ValleyUI.icon(self,"focus",box,Color.WHITE if hot else GOLD if selected else Color("9bcabe"))
    if item.is_empty(): return
    var icon: Texture2D = item.texture
    var extent := icon.get_size()
    var factor := 1.62 if item.slot=="sword" else 1.24 if item.slot=="shield" else 1.08
    extent *= box.size.x*.74*factor/maxf(extent.x,extent.y)
    draw_set_transform(box.get_center(),-.70 if item.slot=="sword" else 0.)
    draw_texture_rect(icon,Rect2(extent*-.5,extent),false,item.tint)
    draw_set_transform(Vector2.ZERO)

func _fit(line: String, x: float, y: float, px: int, width: float, color: Color) -> void:
    var length := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
    _text(line,x,y,mini(px,floori(px*width/maxf(1.,length))),color)

func _profile() -> void:
    var hero := _person
    _art("crown" if member==0 else "medal",269,158,46)
    _text("%s　%d 级" % [hero.name,hero.level],396,158,38,INK)
    _text("%s   ·   %s   ·   %s" % [hero.race_name,hero.origin_name,hero.job_name],370,213,26,TEAL)
    ValleyUI.panel(self,Rect2(52,568,635,368),INK,CREAM)
    _art("heart",106,622,38)
    _text(_hp(hero),225,620,28)
    _meter(Rect2(338,608,214,25),hero.health/hero.stats.health)
    _text("重伤" if hero.health<=0 else "轻伤" if hero.health<hero.stats.health else "健康",
        609,620,23,RED if hero.health<hero.stats.health else MINT)
    var x := 101.
    for stat: String in TRAITS:
        _art(ICONS[stat],x,681,43)
        _text(TRAITS[stat],x+57,681,23,SUB)
        var change := int(_shown[stat])-int(_outfit[stat])
        _text(str(int(_shown[stat])),x+125,681,30,MINT if change>0 else RED if change<0 else CREAM)
        x+=195.
    draw_line(Vector2(88,724),Vector2(650,724),Color("467d77"),2.)
    if hovered=="heritage":
        _fit(hero.heritage(),370,765,25,554,GOLD)
        _fit(hero.background(),370,817,23,554,CREAM)
        _text("%s　%s"%[hero.world,hero.arrival],370,877,22,SUB)
        return
    var innate: Dictionary = hero.DATA.skills.get(hero.profession_skill,{})
    var choice: Dictionary = hero.DATA.skills.get(hero.specialty,{})
    _text("天赋",143,765,23,SUB)
    _text(hero.talent_name,257,765,26,GOLD)
    _text(hero.talent_effect,475,765,24)
    _text("职业技",143,818,23,SUB)
    _art(innate.get("icon","medal"),220,818,32)
    _text(innate.get("name","—"),279,818,25)
    _text("专长",416,818,23,SUB)
    if not choice.is_empty():
        _art(choice.icon,495,818,33)
        _text(choice.name,563,818,26,GOLD)
    else:
        _text("待选择",551,818,24,GOLD)
    if hovered=="experience" and hero.level < hero.LEVELS.size():
        _fit("对每个敌人，首次命中和首次格挡各得 1 经验",370,881,23,550,CREAM)
    elif hero.level < hero.LEVELS.size():
        _text("经验",143,881,23,SUB)
        var low: int = hero.LEVELS[hero.level-1]
        var high: int = hero.LEVELS[hero.level]
        _meter(Rect2(208,870,300,22),float(hero.experience-low)/(high-low))
        _text(hero.progress_text(),580,881,24)
    else:
        _text("经验　"+hero.progress_text(),370,881,22,SUB)

func _attributes() -> void:
    var values := _person.attributes()
    var row := 0
    for label: String in Journey.Roster.Adventurer.DATA.ATTRIBUTES:
        var y := ATTRIBUTE_GRID.position.y + 28. + row*56.
        if label==hovered:
            ValleyUI.patch(self,"panel",Rect2(776,y-25,713,50),Color("ffecaa"))
        _text(label,835,y,25,INK)
        _text(str(values[label]),934,y,28,TEAL)
        _fit(_person.breakdown(label),1239,y,22,476,Color("47665b"))
        row+=1
    ValleyUI.patch(self,"card",Rect2(783,798,697,94),INK,23.)
    var hint := _person.battle_effect(hovered) if values.has(hovered) else ""
    if hint!="":
        _text(hovered+"　"+hint,1131,845,26,GOLD)
    elif _person.memory!="":
        _text(_person.memory,1131,845,23,CREAM)
    else:
        _fit(_person.background(),1131,845,23,655,CREAM)

func _wardrobe() -> void:
    _shadow(figure)
    _round("member_prev","left")
    _round("member_next","right")
    _profile()
    Tiles.draw_card(self,SHEET,Color("fff9e7"),Color("88bbae"),false,false)
    for tab: String in TABS:
        var r := zones["tab_"+tab]
        var active := section==tab
        if active or hovered=="tab_"+tab:
            ValleyUI.patch(self,"card",r,INK if active else Color("ffe39e"),21.)
        var caption: String = TABS[tab]
        if tab=="skills" and not active and _person.skill_points>0: caption+="  +%d"%_person.skill_points
        _text(caption,r.get_center().x,r.get_center().y,29,CREAM if active else INK)
    draw_line(Vector2(778,229),Vector2(1487,229),Color("bdd5c2"),2.)
    if section=="skills":
        lessons.paint(self,_person)
        return
    if section=="stats":
        _attributes()
        return
    var trying := selection!=""
    for key in Gear.SLOTS:
        var box := zones["slot_"+key]
        var piece := _gear.item(_gear.equipped(_person.id,key))
        if trying and key==slot: piece=_gear.item(selection)
        _cell(box,piece,key==slot,hovered=="slot_"+key)
        _text(LABELS[key],box.get_center().x,409,23,Color("995412") if key==slot else INK)
    _art("bag",817,469,43)
    _text("共用行囊",926,468,30,INK)
    var bag := _gear.bag()
    for i in bag.size():
        var key := "bag_%d"%i
        _cell(zones[key],_gear.item(bag[i]),bag[i]==selection,hovered==key)
    if bag.is_empty(): _text("行囊为空",1160,553,25,INK)
    ValleyUI.patch(self,"card",Rect2(795,643,677,123),INK,24.)
    var item := _gear.item(selection if trying else _gear.equipped(_person.id,slot))
    _text(item.get("name",LABELS[slot]+"空缺"),1133,679,30,GOLD)
    var terms := PackedStringArray()
    for stat: String in TRAITS:
        var value := int(_shown[stat]-_outfit[stat]) if trying else int(item.get(stat,0))
        if value!=0: terms.append("%s %+d"%[TRAITS[stat],value])
    var summary := "　　 ".join(terms)
    if trying and summary.is_empty(): summary="属性相同"
    if _hint!="": summary=_hint
    _text(summary,1133,726,23,CREAM)
    if trying:
        _button("gear_cancel","取消",false)
        _button("gear_equip","确认装备",true)
    elif zones.has("gear_give"):
        if slot!="sword": _button("gear_remove","卸下",false)
        _button("gear_give","与%s换剑"%_recipient() if slot=="sword" else "交给%s"%_recipient(),true)
    else:
        _text("从行囊选择装备",1133,839,26,INK)
