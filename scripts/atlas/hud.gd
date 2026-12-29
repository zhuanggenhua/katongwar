extends Control
## 地图拾取、行军和交易由宿主处理，界面只注册可见操作和显示当前旅程。
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Places := preload("res://scripts/atlas/places.gd")
const Journey := preload("res://scripts/atlas/journey.gd")
const Requests := preload("res://scripts/atlas/guild_requests.gd")
const REQUEST_SCENE := preload("res://scenes/guild_requests.tscn")
const INK := ValleyUI.INK
const TEAL := ValleyUI.TEAL
const EDGE := Color("092f34")
const GOLD := ValleyUI.HONEY
const IVORY := ValleyUI.CREAM
const SUB := Color("d1ece2")
const WARM := Color("ffdb79")
const BUTTON_ICONS := {
    "party":"team", "map":"map", "scout":"eye", "home":"target", "gate":"exit",
    "exit":"exit", "speed":"speed", "floor":"house", "quick_meal":"bread", "quick_market":"bag",
    "wait":"clock", "direct":"goal_flag", "detour":"map", "hunt_heal":"bandage", "hunt_claim":"coin",
    "hunt_accept":"scroll"
}
const PIN_ICONS := {
    "guild":"shield", "city":"home", "market":"bag", "herbs":"herb", "forge":"sword",
    "mill":"bread", "village":"home", "serve":"chat", "notices":"scroll", "meal":"bread"
}
var font := SystemFont.new()
const March:=preload("res://scripts/atlas/valley_march.gd")
const SAFE:=ValleyUI.MINT
const RED:=Color("ff9576")
const Sight:=preload("res://scripts/atlas/valley_sight.gd")
const Scouting:=preload("res://scripts/atlas/valley_scouting.gd")
var scouting:Scouting
var sight:Sight
var footing:=0
var hover_wood:=false
var march: March
var alternate:=PackedVector2Array()
var intercept:=Vector2.INF
var book: Journey
var inside := false
var room := ""
var hall_view:=""
var overview := false
var upper_map:=false
var show_leader:=true
var district := ""
const Plan := preload("res://scripts/atlas/room_plan.gd")
var requests: Requests
var dialog := "":
    set(value):
        dialog = value
        if is_node_ready(): _refresh_dialog()
var show_names := true
var markers := {}
var staff_labels: Dictionary[String,Vector2]={}
var targets: Array[Rect2] = []
var actions: Array[String] = []
var panels: Array[Rect2] = []
var parties: Dictionary[Vector2,Array] = {}
var leader := Vector2.ZERO
var leader_bounds:=Rect2()
var quarry_point := Vector2.INF
var quarry_anchor := Vector2.INF
var quarry_state := March.Pursuit.State.PATROL
var following_frogs := false
var quarry_alert := false
var quarry_height := 70.0
var dots := PackedVector2Array()
var pointer := Vector2.ZERO
var toast := ""
var until := 0
var hud_hidden := false
var door_fade:=0.

func _ready() -> void:
    font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
    font.font_weight = 600
    requests = REQUEST_SCENE.instantiate() as Requests
    add_child(requests)
    _refresh_dialog()

func _refresh_dialog() -> void:
    clear_targets()
    if dialog == "party" or (room == "guild" and dialog == "notices"):
        requests.open(book,dialog,font)
    else:
        requests.close()
        requests.counter_copy(room=="guild" and dialog=="serve")
    queue_redraw()

func say(line: String) -> void:
    toast = line
    until = Time.get_ticks_msec()+2300

func hit(pos: Vector2) -> String:
    if requests.visible and requests.page == Requests.Page.BOARD:
        var id := requests.pick(pos)
        if not id.is_empty(): return id
    if dialog=="":
        for panel in panels:
            if panel.has_point(pos): return "blocked"
    for i in range(targets.size()-1,-1,-1):
        if actions[i] in ["board_hunt","board_delivery"]: continue
        if targets[i].has_point(pos): return actions[i]
    return ""

func register_target(id: String, box: Rect2) -> void:
    targets.append(box)
    actions.append(id)

func clear_targets() -> void:
    targets.clear()
    actions.clear()

func _text(line: String, x: float, y: float, h: int, color: Color, width := -1.0) -> void:
    draw_string(font,Vector2(x,y),line,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,h,color)

func _panel(r: Rect2, fill: Color, rim: Color) -> void:
    ValleyUI.panel(self,r,fill,rim)

func _icon(key: String, x: float, y: float, side: float, tint := Color.WHITE) -> void:
    ValleyUI.icon(self,key,Rect2(x-side*.5,y-side*.5,side,side),tint)

func _passive(r: Rect2, fill: Color, rim: Color) -> void:
    panels.append(r)
    _panel(r,fill,rim)

func _pennant(p: Vector2, data: Array) -> void:
    var patrol: Dictionary=data[0]
    var color: Color=patrol.color
    var label: String=patrol.title+" · %d 人"%patrol.count
    var enemy: bool=patrol.id==march.hostile.id
    var here: Vector2=data[1]
    # 交会时把整面旗和人数一起移开，保持连线指向原队伍。
    var near_leader:=leader_bounds
    if Rect2(p-Vector2(3,22),Vector2(59,28)).intersects(near_leader):
        var old:=p
        p.x=near_leader.position.x-62 if here.x<leader.x else near_leader.end.x+9
        p.y-=8.
        var anchor:=Vector2(old.x,maxf(old.y+6.,near_leader.end.y))
        draw_line(p,anchor,INK,3.,true)
        draw_line(p,anchor,GOLD,1.,true)
    if enemy and dialog=="" and sight.sees(march.hunt.pos):
        var action:=""
        match march.hunt.state:
            March.Pursuit.State.CHASE: action="追击"
            March.Pursuit.State.SEARCH: action="搜索"
            March.Pursuit.State.RETURN: action="返回"
        if action!="":
            var tag:=p-Vector2(3,53)
            if Rect2(tag,Vector2(58,27)).intersects(leader_bounds):
                tag.y=leader_bounds.position.y-33.
            var accent:=RED if march.hunt.state==March.Pursuit.State.CHASE else GOLD
            _panel(Rect2(tag,Vector2(58,27)),INK,accent)
            _text(action,tag.x,tag.y+19,16,accent,58)
    if show_names and dialog=="":
        var badge:=Rect2(p+Vector2(23,-21),Vector2(32,23))
        _panel(badge,Color("742e34") if enemy else INK,RED if enemy else color.lightened(.42))
        _text(str(patrol.count),badge.position.x,badge.position.y+17,15,IVORY,32)
    _icon("enemy" if enemy else "forest_flag" if patrol.kind=="archer" else "flag",p.x+9,p.y-7,33)
    if dialog=="" and Rect2(p-Vector2(32,21),Vector2(90,88)).has_point(pointer):
        _passive(Rect2(p-Vector2(85,60),Vector2(170,33)),INK,GOLD)
        _text(label,p.x-85,p.y-37,16,IVORY,170)

func _draw_scouting() -> void:
    for anchor in scouting.exit_labels:
        var point:=anchor
        if Rect2(point-Vector2(74,19),Vector2(148,38)).intersects(leader_bounds.grow(6.)):
            point.y=leader_bounds.position.y-28.
        _panel(Rect2(point-Vector2(74,19),Vector2(148,38)),INK,Color("daac69"))
        _text("谷外暂未开放",point.x-74,point.y+6,17,GOLD,148)
    var nearest:=-1
    var distance:=18.
    for i in scouting.marks.size():
        var mark:=scouting.marks[i]
        var p:=Vector2(mark.x,mark.y)
        var axis:=Vector2(mark.z,mark.w)
        var opacity:=1.-.8*scouting.ages[i]/Scouting.TRACK_LIFE
        draw_set_transform(p,axis.angle())
        _icon("right",0,0,20,Color(EDGE,opacity))
        _icon("right",0,0,15,Color(WARM,opacity))
        if p.distance_to(pointer)<distance:
            nearest=i
            distance=p.distance_to(pointer)
    if not scouting.marks.is_empty(): draw_set_transform(Vector2.ZERO)
    if nearest>=0:
        var origin:=(pointer+Vector2(15,-40)).clamp(Vector2(8,8),size-Vector2(188,40))
        _panel(Rect2(origin,Vector2(180,32)),INK,GOLD)
        _text("足迹  ·  %.1f 秒前经过"%scouting.ages[nearest],origin.x,origin.y+22,16,IVORY,180)

func _button(id: String, title: String, box: Rect2, primary := false) -> void:
    register_target(id,box)
    var hot:=box.has_point(pointer)
    ValleyUI.button(self,box,GOLD if primary else IVORY,hot)
    if hot: box.position.y-=2.
    var key: String = BUTTON_ICONS.get(id,"")
    if id=="pause": key="play" if march.paused else "pause"
    var h := 18 if box.size.y<45 else 20
    var icon_size := 20 if box.size.y<45 else 25
    var space:=0.
    if not key.is_empty():
        space=icon_size+5.
        var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,h).x
        var tint:=INK if key in ["team","eye","exit","speed","play","pause","house","clock"] else Color.WHITE
        _icon(key,box.get_center().x-(width+5.)*.5,box.get_center().y-1.,icon_size,tint)
    _text(title,box.position.x+space,box.get_center().y+h*.33,h,INK,box.size.x-space)

# 侧墙任务板和前台分开点击。
func space_registry_pins() -> void:
    if room!="guild" or not overview or not markers.has("serve"): return
    var mid: Vector2=markers.serve
    if not markers.has("notices"): return
    var p: Vector2=markers.notices
    var gap:=.5*(_pin_width(Plan.Guild.STOPS.serve[0],false)+_pin_width(Plan.Guild.STOPS.notices[0],false))+14.
    p.x=minf(p.x,mid.x-gap)
    markers.notices=p

func _pin_width(title: String,focus: bool) -> float:
    return 36.0+title.length()*(21 if focus else 17)

func _resource_box() -> Rect2:
    var width:=426. if book and book.hunt.proof_count()>0 else 296.
    return Rect2(size.x-width-24,22,width,58)

func _hunt_box() -> Rect2:
    return Rect2(size.x-350,89,326,58)

func _quarry_body(foot: Vector2) -> Rect2:
    return Rect2(foot - Vector2(quarry_height * .95, quarry_height), Vector2(quarry_height * 1.9, quarry_height))

func quarry_display_point(foot: Vector2) -> Vector2:
    # 只移动地图上的代表图标，保留真实交会点。名字和蛙身使用同一偏移。
    if not _quarry_body(foot).intersects(leader_bounds.grow(4.)): return foot
    var half := maxf(72., quarry_height * .95)
    var left := leader_bounds.position.x - 12. - half
    var right := leader_bounds.end.x + 12. + half
    var prefer_left := foot.x < leader.x
    if left < half: prefer_left = false
    if right + half > size.x: prefer_left = true
    return Vector2(left if prefer_left else right, foot.y)

func _quarry_label(foot: Vector2) -> Rect2:
    var box := Rect2(foot - Vector2(72,quarry_height + 38),Vector2(144,33))
    # 队长站在蛙群正上方时，把名牌贴在蛙脚下，避免看起来像队长的名字。
    if box.intersects(leader_bounds) or box.position.y < 5.:
        box.position.y = foot.y + 6.
    return box

func _draw_quarry() -> void:
    if not quarry_point.is_finite() or not book.hunt.present(): return
    var box := _quarry_label(quarry_point)
    var body := _quarry_body(quarry_point)
    if quarry_anchor.is_finite() and quarry_anchor != quarry_point:
        var tip := quarry_point + Vector2.DOWN * 4.
        draw_line(quarry_anchor,tip,INK,3.,true)
        draw_line(quarry_anchor,tip,RED,1.5,true)
        _icon("target",quarry_anchor.x,quarry_anchor.y,17)
    if book.hunt.can_fight(): register_target("hunt_route",body)
    if not show_names: return
    if book.hunt.can_fight(): register_target("hunt_route",box)
    var hover := body.has_point(pointer) or box.has_point(pointer)
    var rim:=RED if book.hunt.can_fight() else SUB
    _panel(box,Color("622f37") if hover and book.hunt.can_fight() else INK,rim)
    var label := "%s × %d" % [book.hunt.TITLE,book.hunt.COUNT-book.hunt.kills()]
    match quarry_state:
        March.Pursuit.State.CHASE: label += " · 追击"
        March.Pursuit.State.SEARCH: label += " · 搜索"
        March.Pursuit.State.RETURN: label += " · 归队"
    _text(label,box.position.x,box.position.y+23,18,IVORY,box.size.x)

func _pin(id: String, p: Vector2) -> void:
    var focus := id=="city" or id=="guild"
    var title: String
    if room!="": title=Plan.pins(room)[id][0]
    elif Places.NEIGHBORHOODS.has(id): title=Places.NEIGHBORHOODS[id][0]
    else: title=(Places.TOWN if inside else Places.REGION)[id][0]
    var w := _pin_width(title,focus)
    var box := Rect2(p-Vector2(w*.5,35),Vector2(w,35))
    if room=="guild" and (box.position.x<4 or box.end.x>size.x-4): return
    if box.position.y<5 or box.end.y>size.y-79: return
    if not inside and _resource_box().intersects(box.grow(5.)):
        box.position.y=_resource_box().end.y+8.
        p.y=box.end.y
    if _has_hunt_status() and _hunt_box().intersects(box.grow(5.)):
        box.position.y=_hunt_box().end.y+8.
        p.y=box.end.y
    if dialog=="": register_target(id,box.grow(4))
    var selected := box.has_point(pointer)
    var bright:=focus or selected
    _panel(box,GOLD if bright else INK,EDGE)
    var inset:=0.
    if PIN_ICONS.has(id):
        inset=22.
        _icon(PIN_ICONS[id],box.position.x+17,p.y-17,23)
    _text(title,box.position.x+inset,p.y-11,20 if focus else 17,INK if bright else IVORY,w-inset)

func _draw() -> void:
    clear_targets()
    panels.clear()
    if door_fade>0.:
        draw_rect(Rect2(Vector2.ZERO,size),Color(.046,.035,.065,door_fade))
    if not book or (hud_hidden and dialog=="" and (inside or not march.choosing)): return
    if requests.visible:
        requests.register_inputs(self,pointer)
        return
    if room=="guild" and dialog in ["serve","master"]:
        _reception(book.offer(dialog))
        return
    if hall_view!="":
        _hint_bar(hall_view+"    V 换视角    Esc 返回","H 隐藏界面")
        return
    if not inside:
        _draw_scouting()
        for p in alternate:
            _icon("orb",p.x,p.y,8,INK)
            _icon("orb",p.x,p.y,5.4,SAFE)
    for p in dots:
        _icon("orb",p.x,p.y,7,INK)
        _icon("orb",p.x,p.y,4,IVORY)
    if not dots.is_empty():
        _icon("goal_flag",dots[-1].x+9,dots[-1].y-14,34)
    for p: Vector2 in parties:
        _pennant(p,parties[p])
    if not inside and intercept.is_finite():
        _icon("target",intercept.x,intercept.y,35)
    if room!="guild" or (overview and show_leader):
        _icon("diamond",leader.x,leader.y,25,Color("ffce45"))
    if not inside and dialog=="": _draw_quarry()
    if show_names and dialog=="":
        for title: String in staff_labels:
            var pt:=staff_labels[title]
            _passive(Rect2(pt-Vector2(64,16),Vector2(128,32)),INK,EDGE)
            _text(title,pt.x-64,pt.y+6,16,SUB,128)
        for id: String in markers:
            _pin(id,markers[id])
    _journey_summary()
    if dialog!="":
        clear_targets()
        _dialog()
        return
    _draw_hunt_status()
    if not inside: _draw_march()
    _navigation()
    if Time.get_ticks_msec()<until:
        var width := font.get_string_size(toast,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+60.
        var y:=size.y-142. if inside or not march.choosing else size.y-304.
        _passive(Rect2((size.x-width)*.5,y,width,50),INK,GOLD)
        _text(toast,(size.x-width)*.5,y+32,19,IVORY,width)

func _journey_summary() -> void:
    _passive(Rect2(24,22,316,96),INK,EDGE)
    var location: String=Places.TOWN[room][0] if room!="" else "晴钟城  ·  "+("全城" if overview else district) if inside else "晴钟河谷"
    _icon("house" if room!="" else "castle" if inside else "location",58,53,31,GOLD)
    _text(location,84,62,25,IVORY)
    var prompt:=book.goal()
    if book.hunt.has_notice or book.hunt.ready_to_claim() or book.hunt.healthy_count()==0: prompt=book.hunt_goal()
    elif book.stage in [Journey.Stage.AVAILABLE,Journey.Stage.PAID] and book.hunt.stage!=Journey.HuntContract.Stage.AVAILABLE:
        prompt=book.hunt_goal()
    elif inside and book.stage==Journey.Stage.AVAILABLE:
        prompt="在任务板或会长处接取委托" if room=="guild" else "前往公会接取委托"
    elif room=="guild" and book.stage==Journey.Stage.COLLECTED:
        prompt="到一楼前台交付面粉"
    _icon("scroll",58,91,26)
    _text(prompt,84,97,17,WARM)
    var bag:=_resource_box()
    _passive(bag,IVORY,EDGE)
    var x:=bag.position.x
    _resource(x+14,"coin",book.coins,"金币")
    _resource(x+117,"bread",book.rations,"口粮")
    _resource(x+209,"herb",book.potions,"草药")
    if book.hunt.proof_count()>0:
        _text("%s × %d"%[book.hunt.PROOF_NAME,book.hunt.proof_count()],x+297,58,19,INK)

func _resource(x: float, art: String, value: int, label: String) -> void:
    if Rect2(x,23,84,56).has_point(pointer):
        _text(label,x,58,18,INK)
    else:
        _icon(art,x+19,51,40)
    _text(str(value),x+46,59,23,INK)

func _hint_bar(line: String, extra: String) -> void:
    var width:=font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+68.
    var box:=Rect2(24,size.y-68,width,45)
    _passive(box,INK,EDGE)
    _icon("info",box.position.x+26,box.get_center().y,22,SAFE)
    _text(line,box.position.x+48,box.position.y+29,17,IVORY)
    if box.has_point(pointer):
        var span:=font.get_string_size(extra,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+40.
        _panel(Rect2(24,box.position.y-47,span,40),TEAL,EDGE)
        _text(extra,24,box.position.y-21,17,IVORY,span)

func _navigation() -> void:
    var hint := "左键行军    右键拖图    空格停步"
    var extra := "左键最快    Shift + 左键最短    P 暂停    H 隐藏"
    if room!="":
        hint="左键行走    E 柜台    Esc 离开"
        extra="Tab 地名    H 隐藏界面"
    elif inside:
        hint="左键行走    1 公会    2 用餐"
        extra="3 锻坊    4 药房    5 商会    H 隐藏"
    if room=="guild":
        hint="E 接待    4 会长    V 环视"
        extra="左键行走    2 用餐    3 买酒    Esc 离开    H 隐藏"
    var y := size.y-76.
    if room=="guild" and overview:
        hint=("二楼" if upper_map else "一楼")+"平面    点击目的地前往"
        extra="F 切换楼层    M 返回"
        _button("floor","一楼 F" if upper_map else "二楼 F",Rect2(size.x-550,y,130,53))
    _hint_bar(hint,extra)
    # 公会追踪栏有直接入口时，保留一个队伍按钮即可。
    if not overview and (inside or not march.choosing) and not actions.has("party"):
        var offset:=550. if inside and room in ["","guild"] else 410.
        _button("party","队伍 P" if room=="guild" else "队伍 C",Rect2(size.x-offset,y,130,53),true)
    if inside:
        if room in ["","guild"]:
            var map_label:="返回 M" if overview else "平面 M" if room=="guild" else "全城 M"
            _button("map",map_label,Rect2(size.x-410,y,130,53))
        _button("home","定位",Rect2(size.x-270,y,116,53))
        _button("exit" if room!="" else "gate","出门" if room!="" else "出城",Rect2(size.x-144,y,120,53))
    else:
        _button("scout","收起 V" if scouting.inspecting else "侦察 V",Rect2(size.x-270,y,130,53),scouting.inspecting)
        _button("home","定位",Rect2(size.x-130,y,106,53))

# 交互面板先注册底板再注册按钮，按绘制逆序拾取。纯展示面板会优先拦截点击。
func _action_panel(box: Rect2, rim: Color) -> void:
    register_target("blocked",box)
    _panel(box,INK,rim)

func _has_hunt_status() -> bool:
    var hunt:=book.hunt
    return hunt.active() or hunt.ready_to_claim() or hunt.healthy_count()==0 or following_frogs

func _draw_hunt_status() -> void:
    if not _has_hunt_status(): return
    var hunt := book.hunt
    var box := _hunt_box()
    var returning := hunt.ready_to_claim() or hunt.healthy_count() == 0
    var status := "可战 %d 人" % hunt.healthy_count()
    var emblem := "shield"
    if following_frogs and not hunt.active():
        status="追踪巨蛙 × %d" % (hunt.COUNT-hunt.kills())
        emblem="search"
    var action: String
    var label: String
    if returning:
        status = "凭证已齐" if hunt.ready_to_claim() else "全员负伤"
        emblem = "scroll" if hunt.ready_to_claim() else "bandage"
    # 均走已有的步行落点，进出城仍需确认，受理台仍由玩家手动领取或治疗。
    if not inside:
        if returning:
            action = "city"
            label = "返回晴钟城"
        elif following_frogs:
            action = "stop"
            label = "停止追踪"
        else:
            action = "hunt_route"
            label = "追踪巨蛙" if quarry_point.is_finite() else "前往讨伐地"
    elif room == "guild":
        if overview and not returning: return
        action = "serve" if returning else "party"
        label = "前往前台" if returning else "队伍 P"
    elif not room.is_empty():
        action = "exit"
        label = "走出公会" if room == "guild" else "返回街道"
    else:
        action = "guild" if returning else "gate"
        label = "前往公会" if returning else "前往南门"
    _action_panel(box,EDGE)
    _icon(emblem,box.position.x+30,box.get_center().y,32)
    _text(status,box.position.x+55,box.get_center().y+7,19,IVORY)
    _button(action,label,Rect2(box.end.x-151,box.position.y+6,144,45),true)

func _draw_march() -> void:
    var x:=size.x*.5
    var exposed := sight.watched or quarry_alert
    var seen:="被发现" if exposed else "已隐蔽" if sight.concealed else "未暴露"
    var color:=RED if exposed else SAFE if sight.concealed else SUB
    _passive(Rect2(24,126,316,46),INK,EDGE)
    _icon("boot",49,149,29)
    _text("%s %d%%"%[Sight.Terrain.NAMES[footing],roundi(Sight.Terrain.FACTORS[footing]*100.)],70,155,17,IVORY)
    _icon("eye",183,149,23,SUB)
    _text(str(sight.radius).trim_suffix(".0"),201,155,17,IVORY)
    _text(seen,245,155,17,color,84)
    var under_cover:=sight.in_woods
    var tracking:=sight.sees(march.hunt.pos) and march.hunt.state!=March.Pursuit.State.PATROL
    if under_cover or hover_wood or scouting.inspecting or tracking:
        var hint:="林缘可走，停留 %s 秒隐蔽"%Sight.COVER_TIME
        if scouting.inspecting and not under_cover:
            hint="金色箭头为足迹，悬停查看时间"
        if sight.concealed and exposed:
            hint="敌军已贴近，林地无法掩护"
        elif scouting.sector_visible:
            var cover:="扇区仅限林内"
            if sight.concealed: cover="已隐蔽"
            elif sight.still>0.: cover="隐蔽还需 %.1f 秒"%[Sight.COVER_TIME-sight.still]
            hint=cover+"，出林后敌军可看见四周"
        elif sight.concealed:
            hint="已隐蔽，移动或敌军贴近会暴露"
        elif under_cover and sight.still>0.:
            hint="隐蔽还需 %.1f 秒"%[Sight.COVER_TIME-sight.still]
        if tracking and not under_cover:
            match march.hunt.state:
                March.Pursuit.State.CHASE: hint="劫匪追击中，沿道路拉开距离"
                March.Pursuit.State.SEARCH: hint="劫匪正在搜索你最后出现的位置"
                March.Pursuit.State.RETURN: hint="劫匪正返回巡逻路线"
        _passive(Rect2(24,180,316,40),TEAL,EDGE)
        _text(hint,24,206,16,SAFE,316)
    var seconds:=floori(march.clock+.000001)
    var timer:="%02d:%02d"%[seconds/60,seconds%60]
    var status:="选路中" if march.choosing else "已暂停" if march.paused else "等候中" if march.holding>0. else "行军中" if march.remaining>0. else "驻足"
    _action_panel(Rect2(x-203,22,406,58),EDGE)
    _icon("clock",x-173,51,25,WARM)
    _text(timer,x-150,59,22,IVORY)
    _text(status,x-67,58,18,WARM)
    _button("pause","继续" if march.paused else "暂停",Rect2(x+2,29,101,44),march.paused)
    _button("speed","%d×"%int(march.rate),Rect2(x+111,29,85,44),march.rate>1.)
    if march.choosing:
        var y:=size.y-255
        _action_panel(Rect2(x-338,y,676,158),EDGE)
        var mode:="最短路线" if march.shortest else "最快路线"
        _icon("enemy",x-300,y+36,44)
        _text(mode+"前往"+march.label+"　·　可能遇到"+march.hostile.title,x-280,y+39,22,WARM,560)
        var note:="等候仍会遇敌。点击地面改道，空格取消。"
        if is_finite(march.wait_seconds):
            note="预计 %.1f 秒后相遇。等 %.1f 秒可错开巡逻，仍可能被追上。"%[march.contact_in(),march.wait_seconds]
        _text(note,x-309,y+72,18,SUB,618)
        var options:=[[&"direct","直行",march.direct_seconds()],[&"wait","等候再走",march.remaining+march.wait_seconds],
            [&"detour","绕行",march.bypass_seconds]]
        for i in options.size():
            var box:=Rect2(x-318+216*i,y+90,204,50)
            var duration: float=options[i][2]
            if duration<=0. or not is_finite(duration):
                _text(options[i][1]+"不可用",box.position.x,box.position.y+28,16,SUB,184)
                continue
            _button(options[i][0],"%s  %.1f 秒"%[options[i][1],duration],box,i==2)
    elif march.remaining>0.:
        var line:="%s · %s　还需 %.1f 秒"%[march.route_name(),march.label,march.direct_seconds()]
        if march.holding>0.: line="等待 %.1f 秒　·　"%march.holding+line
        _passive(Rect2(x-203,88,406,41),TEAL,EDGE)
        _text(line,x-203,115,17,IVORY,406)

func _dialog() -> void:
    var data: Dictionary = Places.TOWN if Places.TOWN.has(dialog) else Places.REGION
    var info := book.offer(dialog)
    var left := size.x*.5-293
    var lines: PackedStringArray = info[0].split("\n")
    var height:=210.+32.*(lines.size()-1)+(62. if dialog=="city" else 0.)
    var top := size.y-height-30
    _panel(Rect2(left,top,586,height),INK,EDGE)
    var title: String
    if room=="guild" and Plan.Guild.STOPS.has(dialog):
        title=Plan.Guild.STOPS[dialog][0]
    else:
        title="公会酒场" if dialog=="meal" else data[dialog][0]
    _icon(PIN_ICONS.get(dialog,"chat"),left+49,top+43,44)
    _text(title,left+83,top+52,26,WARM)
    for i in lines.size():
        _text(lines[i],left+31,top+104+i*32,20,IVORY)
    if dialog=="city":
        _button("quick_meal","公会用餐",Rect2(left+27,size.y-166,260,49))
        _button("quick_market","直接补给",Rect2(left+299,size.y-166,260,49))
    if info[1]!="":
        _button("confirm",info[1],Rect2(left+27,size.y-106,342,52),true)
    _button("cancel","返回",Rect2(left+381,size.y-106,178,52))

## 对话只占下方，给柜台、接待员和办公室留出画面。
func _reception(delivery: Array) -> void:
    var hunt := book.hunt
    var master := dialog=="master"
    var action := hunt.action_at(dialog)
    var line := "看中哪份委托，拿来给我登记就好。"
    var reply := ""
    match action:
        "hunt_accept":
            line = ("牧场又来人了。" if master else "是牧场这张呀。") + "出南门往东南走，带回 %d 条%s，公会付 %d 金。" % [hunt.COUNT,hunt.PROOF_NAME,hunt.REWARD]
            if hunt.proof_count()>0:
                line="已经带了 %d 条%s？再收集 %d 条，就能换 %d 金。" % [hunt.proof_count(),hunt.PROOF_NAME,hunt.COUNT-hunt.proof_count(),hunt.REWARD]
            reply = "这份讨伐我接了"
        "hunt_claim":
            line = "%s齐了！把 %d 条交给我，牧场的 %d 金赏钱就是你的了。" % [hunt.PROOF_NAME,hunt.COUNT,hunt.REWARD]
            reply = "交付%s × %d，领 %d 金" % [hunt.PROOF_NAME,hunt.COUNT,hunt.REWARD]
        "hunt_heal":
            line = "有人受伤了，先让我帮你们包扎一下吧。"
            reply = "请帮我们疗伤"
        _:
            if hunt.ready_to_claim(): line = "牧场的事办妥了？去一楼找接待员领赏吧。"
            elif hunt.stage==Journey.HuntContract.Stage.PAID: line = "牧场的人托我向你们道谢。"
            elif hunt.active() or hunt.proof_count()>0:
                line = "还差 %d 条%s。凑齐了交给一楼前台，就能领赏。" % [hunt.COUNT-hunt.proof_count(),hunt.PROOF_NAME]
    if action=="hunt_heal" and hunt.proof_count()>0 and hunt.stage!=Journey.HuntContract.Stage.PAID:
        line+=" 还差 %d 条%s。" % [hunt.COUNT-hunt.proof_count(),hunt.PROOF_NAME]
    if book.stage==Journey.Stage.COLLECTED:
        line += " 面粉交给一楼就好。" if master else " 磨坊的面粉也带来了？"
    elif master and book.stage==Journey.Stage.AVAILABLE:
        line += " 磨坊也缺人手。"
    elif action=="" and book.stage==Journey.Stage.ACCEPTED:
        line += " 还记得磨坊的面粉吧？"
    var y:=size.y-216.
    var x:=maxf(48.,(size.x-1090.)*.5)
    var span:=size.x-2.*x
    _panel(Rect2(x-36,y,span+72,188),Color("073e43f7"),EDGE)
    var speaker:="公会会长" if master else "公会接待员"
    _panel(Rect2(x-9,y-24,201,53),GOLD,EDGE)
    _icon("chat",x+25,y+2,35)
    _text(speaker,x+54,y+11,23,INK)
    var text_span:=font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x
    var text_size:=mini(24,floori(24.*span/text_span))
    _text(line,x,y+82,text_size,IVORY)
    var at:=size.x-x
    var replies: Array=[["cancel","Esc  告辞"]]
    if delivery[1]!="": replies.append(["confirm","回车  接下麦风急送" if master else "回车  交付面粉 · %d 金" % Journey.DELIVERY_REWARD])
    if action!="hunt_heal" and hunt.can_heal_at(dialog): replies.append(["hunt_heal","请帮我们疗伤"])
    if reply!="": replies.append([action,"E  "+reply])
    for item: Array in replies:
        var width:=font.get_string_size(item[1],HORIZONTAL_ALIGNMENT_LEFT,-1,20).x+80.
        at-=width
        _button(item[0],item[1],Rect2(at,y+111,width,53),item[0]==action)
        at-=16.
