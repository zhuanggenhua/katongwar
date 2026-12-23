extends Control
## Screen-space presentation. The host handles map picking and service actions.
const Places := preload("res://scripts/atlas/places.gd")
const Journey := preload("res://scripts/atlas/journey.gd")
const INK := Color("1d2635ef")
const GOLD := Color("ffcf76")
const IVORY := Color("fff2d2")
const SUB := Color("c4d7db")
var font := SystemFont.new()
const March:=preload("res://scripts/atlas/valley_march.gd")
const SAFE:=Color("71e5d1")
const RED:=Color("ff9473")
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
var dialog := ""
var show_names := true
var markers := {}
var staff_labels: Dictionary[String,Vector2]={}
var targets: Array[Rect2] = []
var actions: Array[String] = []
var panels: Array[Rect2] = []
var parties: Dictionary[Vector2,Array] = {}
var leader := Vector2.ZERO
var leader_bounds:=Rect2()
var dots := PackedVector2Array()
var pointer := Vector2.ZERO
var toast := ""
var until := 0
var hud_hidden := false
var door_fade:=0.

func _ready() -> void:
    font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
    font.font_weight = 600

func say(line: String) -> void:
    toast = line
    until = Time.get_ticks_msec()+2300

func hit(pos: Vector2) -> String:
    if dialog=="":
        for panel in panels:
            if panel.has_point(pos): return "blocked"
    for i in range(targets.size()-1,-1,-1):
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

func _panel(r: Rect2, fill: Color, rim: Color, radius := 7) -> void:
    var style := StyleBoxFlat.new()
    style.bg_color=fill
    style.corner_detail=6
    style.set_corner_radius_all(radius)
    style.set_border_width_all(1)
    style.border_color=rim
    style.shadow_color=Color("14202f50")
    style.shadow_offset=Vector2(0,3)
    style.shadow_size=3
    draw_style_box(style,r)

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
            _panel(Rect2(tag,Vector2(58,27)),INK,accent,6)
            _text(action,tag.x,tag.y+19,16,accent,58)
    if show_names and dialog=="":
        var badge:=Rect2(p+Vector2(23,-21),Vector2(32,23))
        _panel(badge,Color("5b2325f5") if enemy else INK,RED if enemy else color.lightened(.42),5)
        _text(str(patrol.count),badge.position.x,badge.position.y+17,15,IVORY,32)
    draw_line(p+Vector2(0,-19),p+Vector2(0,5),INK,4,true)
    draw_line(p+Vector2(0,-17),p+Vector2(0,5),GOLD,1.5,true)
    var banner := PackedVector2Array([p+Vector2(1,-17),p+Vector2(24,-14),p+Vector2(19,-8),p+Vector2(23,-2),p+Vector2(1,-5)])
    draw_colored_polygon(banner,color)
    banner.append(banner[0])
    draw_polyline(banner,INK,1.7,true)
    _diamond(p+Vector2(9,-10),3.7,IVORY)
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
        var across:=axis.orthogonal()*5.
        var tip:=p+axis*7.
        var back:=p-axis*5.
        var opacity:=1.-.8*scouting.ages[i]/Scouting.TRACK_LIFE
        var ink:=Color("37271e",opacity)
        var fill:=Color("ffdc83",opacity)
        var arrow:=PackedVector2Array([back+across,tip,back-across,p-axis*1.5,back+across])
        draw_polyline(arrow,ink,3.,true)
        draw_colored_polygon(arrow.slice(0,4),fill)
        if p.distance_to(pointer)<distance:
            nearest=i
            distance=p.distance_to(pointer)
    if nearest>=0:
        var origin:=pointer+Vector2(15,-40)
        _panel(Rect2(origin,Vector2(180,32)),INK,GOLD)
        _text("足迹  ·  %.1f 秒前经过"%scouting.ages[nearest],origin.x,origin.y+22,16,IVORY,180)

func _diamond(p: Vector2, r: float, color: Color) -> void:
    draw_colored_polygon(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r]),color)

func _button(id: String, title: String, box: Rect2, primary := false) -> void:
    register_target(id,box)
    var fill := Color("e7b569") if primary else Color("334757")
    if box.has_point(pointer): fill=fill.lightened(.16)
    _panel(box,fill,GOLD if primary else Color("69828c"))
    _text(title,box.position.x,box.get_center().y+7,19,INK if primary else IVORY,box.size.x)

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
    return 32.0+title.length()*(21 if focus else 17)

func _resource_box() -> Rect2:
    return Rect2(size.x-322,22,299,51)

func _pin(id: String, p: Vector2) -> void:
    var focus := id=="city" or id=="guild"
    var title: String
    if room!="": title=Plan.pins(room)[id][0]
    elif Places.NEIGHBORHOODS.has(id): title=Places.NEIGHBORHOODS[id][0]
    else: title=(Places.TOWN if inside else Places.REGION)[id][0]
    var w := _pin_width(title,focus)
    var box := Rect2(p-Vector2(w*.5,35),Vector2(w,35))
    if room=="guild" and (box.position.x<4 or box.end.x>size.x-4): return
    if box.position.y<5 or box.end.y>size.y-63: return
    if not inside and _resource_box().intersects(box.grow(5.)):
        box.position.y=_resource_box().end.y+8.
        p.y=box.end.y
    if dialog=="": register_target(id,box.grow(4))
    var selected := box.has_point(pointer)
    var stroke := GOLD if focus or selected else Color("ded3ab")
    _diamond(p,6,stroke)
    _panel(box,Color("235866f5") if selected else INK,stroke,9)
    _text(title,box.position.x,p.y-10,20 if focus else 17,stroke if focus else IVORY,w)

func _draw() -> void:
    clear_targets()
    panels.clear()
    if door_fade>0.:
        draw_rect(Rect2(Vector2.ZERO,size),Color(.046,.035,.065,door_fade))
    if not book or (hud_hidden and dialog=="" and (inside or not march.choosing)): return
    if hall_view!="":
        _passive(Rect2(23,size.y-61,438,40),INK,Color("73817f"))
        _text(hall_view+"     V 切换视角    Esc 返回行走    H 隐藏",23,size.y-35,16,SUB,438)
        return
    if not inside:
        _draw_scouting()
        for p in alternate:
            draw_circle(p,4,INK)
            draw_circle(p,2.7,SAFE)
    for p in dots:
        draw_circle(p,3,Color("392837aa"))
        draw_circle(p,2,IVORY)
    if not dots.is_empty(): draw_arc(dots[-1],10,0,TAU,24,GOLD,3,true)
    for p: Vector2 in parties:
        _pennant(p,parties[p])
    if not inside and intercept.is_finite():
        draw_circle(intercept,16,Color("612721e6"))
        draw_arc(intercept,15,0,TAU,36,RED,2.4,true)
        _text("!",intercept.x-14,intercept.y+8,22,IVORY,28)
    if room!="guild" or (overview and show_leader):
        _diamond(leader,12,INK)
        _diamond(leader,9,GOLD)
        _diamond(leader,4,Color("714426"))
    if show_names and dialog=="":
        for title: String in staff_labels:
            var pt:=staff_labels[title]
            _passive(Rect2(pt-Vector2(64,16),Vector2(128,32)),INK,Color("748890"))
            _text(title,pt.x-64,pt.y+6,16,SUB,128)
        for id: String in markers:
            _pin(id,markers[id])
    _passive(Rect2(23,22,310,87),INK,Color("b59a61"))
    _diamond(Vector2(47,49),10,GOLD)
    _diamond(Vector2(47,49),5,INK)
    var location: String=Places.TOWN[room][0] if room!="" else "晴钟城  ·  "+("全城" if overview else district) if inside else "晴钟河谷"
    _text(location,68,58,25,IVORY)
    var prompt:=book.goal()
    if inside and book.stage==Journey.Stage.AVAILABLE:
        prompt="在任务板或会长处接取委托" if room=="guild" else "前往公会接取委托"
    elif room=="guild" and book.stage==Journey.Stage.COLLECTED:
        prompt="到一楼前台交付面粉"
    _text(prompt,42,90,17,GOLD)
    _passive(_resource_box(),INK,Color("b59a61"))
    _text("金  %d     口粮  %d     草药  %d"%[book.coins,book.rations,book.potions],size.x-322,55,19,IVORY,299)
    if dialog!="":
        clear_targets()
        _dialog()
        return
    if not inside: _draw_march()
    var hint := "左键最快   Shift+左键最短   右键拖动   空格停步   P 暂停"
    if room!="": hint="左键行走    E 前往柜台    Esc 离开    H 隐藏界面"
    elif inside: hint="左键行走  1 公会  2 用餐  3–5 店铺    M 全城    H 隐藏界面"
    if room=="guild":
        hint="左键行走  E 接待  2 餐  3 酒  4 会长  M 平面  V 环视  Esc 离开"
    if room=="guild" and overview:
        hint=("二楼" if upper_map else "一楼")+"平面　点击目的地前往　 F 切换楼层　 M 返回"
        _button("floor","看一楼  F" if upper_map else "看二楼  F",Rect2(size.x-377,size.y-65,112,44))
    _passive(Rect2(23,size.y-61,498,40),INK,Color("73817f"))
    _text(hint,23,size.y-35,16,SUB,498)
    if room=="guild" and not overview: _button("map","平面  M",Rect2(size.x-377,size.y-65,112,44))
    if room!="": _button("exit","出门",Rect2(size.x-137,size.y-65,112,44))
    elif inside:
        _button("map","回街景" if overview else "全城  M",Rect2(size.x-377,size.y-65,112,44))
        _button("gate","出城",Rect2(size.x-137,size.y-65,112,44))
    else:
        _button("scout","收起  V" if scouting.inspecting else "侦察  V",Rect2(size.x-257,size.y-65,112,44),scouting.inspecting)
    _button("home","定位",Rect2(size.x-(257 if inside else 137),size.y-65,112,44))
    if Time.get_ticks_msec()<until:
        _passive(Rect2(size.x*.5-185,size.y-119,370,44),INK,GOLD)
        _text(toast,size.x*.5-185,size.y-90,18,IVORY,370)

# 交互面板先注册底板再注册按钮，按绘制逆序拾取。纯展示面板会优先拦截点击。
func _action_panel(box: Rect2, rim: Color) -> void:
    register_target("blocked",box)
    _panel(box,INK,rim)

func _draw_march() -> void:
    var x:=size.x*.5
    var seen:="被发现" if sight.watched else "已隐蔽" if sight.concealed else "未暴露"
    var color:=RED if sight.watched else SAFE if sight.concealed else SUB
    _passive(Rect2(23,118,310,42),INK,Color("778b8c"))
    _text("%s  %d%%"%[Sight.Terrain.NAMES[footing],roundi(Sight.Terrain.FACTORS[footing]*100.)],40,145,17,IVORY)
    _text("视距 %s"%str(sight.radius).trim_suffix(".0"),144,145,16,SUB)
    _text(seen,232,145,16,color,86)
    var under_cover:=sight.in_woods
    var tracking:=sight.sees(march.hunt.pos) and march.hunt.state!=March.Pursuit.State.PATROL
    if under_cover or hover_wood or scouting.inspecting or tracking:
        var hint:="林缘可走，停留 %s 秒隐蔽"%Sight.COVER_TIME
        if scouting.inspecting and not under_cover:
            hint="金色箭头为足迹，悬停查看时间"
        if sight.concealed and sight.watched:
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
        _passive(Rect2(23,168,310,37),INK,Color("668573"))
        _text(hint,23,193,16,SAFE,310)
    var seconds:=floori(march.clock+.000001)
    var timer:="%02d:%02d"%[seconds/60,seconds%60]
    var status:="选路中" if march.choosing else "已暂停" if march.paused else "等候中" if march.holding>0. else "行军中" if march.remaining>0. else "驻足"
    _action_panel(Rect2(x-174,22,348,51),Color("b59a61"))
    _text(timer,x-158,54,20,IVORY)
    _text(status,x-80,54,17,GOLD)
    _button("pause","继续" if march.paused else "暂停",Rect2(x+4,29,90,36))
    _button("speed","%d×"%int(march.rate),Rect2(x+101,29,65,36))
    if march.choosing:
        var y:=size.y-216
        _action_panel(Rect2(x-302,y,604,136),Color("c08a60"))
        var mode:="最短路线" if march.shortest else "最快路线"
        _text(mode+"前往"+march.label+"　·　可能遇到"+march.hostile.title,x-280,y+32,20,GOLD,560)
        var note:="这里等候仍会遇敌。可直行让路、点地改道或按空格取消。"
        if is_finite(march.wait_seconds):
            note="预计 %.1f 秒后相遇。等 %.1f 秒可错开巡逻，仍可能被追上。"%[march.contact_in(),march.wait_seconds]
        _text(note,x-280,y+61,16,SUB,560)
        var options:=[[&"direct","直行",march.direct_seconds()],[&"wait","等候再走",march.remaining+march.wait_seconds],
            [&"detour","绕行",march.bypass_seconds]]
        for i in options.size():
            var box:=Rect2(x-284+192*i,y+77,184,43)
            var duration: float=options[i][2]
            if duration<=0. or not is_finite(duration):
                _text(options[i][1]+"不可用",box.position.x,box.position.y+28,16,SUB,184)
                continue
            _button(options[i][0],"%s  %.1f 秒"%[options[i][1],duration],box,i==2)
            if i!=1: draw_circle(box.position+Vector2(13,21),4,SAFE if i==2 else IVORY)
    elif march.remaining>0.:
        var line:="%s · %s　还需 %.1f 秒"%[march.route_name(),march.label,march.direct_seconds()]
        if march.holding>0.: line="等待 %.1f 秒　·　"%march.holding+line
        _passive(Rect2(x-189,79,378,37),INK,Color("9b855c"))
        _text(line,x-189,104,16,IVORY,378)

func _dialog() -> void:
    var data: Dictionary = Places.TOWN if Places.TOWN.has(dialog) else Places.REGION
    var info := book.offer(dialog)
    var left := size.x*.5-240
    var top := size.y-266
    _panel(Rect2(left,top,480,239),INK,GOLD,13)
    _diamond(Vector2(left+32,top+35),9,GOLD)
    var title: String
    if room=="guild" and Plan.Guild.STOPS.has(dialog):
        title=Plan.Guild.STOPS[dialog][0]
    else:
        title="公会酒场" if dialog=="meal" else data[dialog][0]
    _text(title,left+54,top+44,25,GOLD)
    for line: String in info[0].split("\n"):
        top+=30
        _text(line,left+26,top+56,18,IVORY)
    if dialog=="city":
        _button("quick_meal","公会用餐",Rect2(left+24,size.y-153,207,41))
        _button("quick_market","直接补给",Rect2(left+247,size.y-153,207,41))
    if info[1]!="":
        _button("confirm",info[1],Rect2(left+24,size.y-94,267,46),true)
    _button("cancel","返回",Rect2(left+306,size.y-94,148,46))
