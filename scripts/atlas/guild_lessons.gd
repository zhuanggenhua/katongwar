extends RefCounted
## 职业切换与专长树仅保存查看位置。已学技能、点数与互斥规则由人物持有。
const Person := preload("res://scripts/atlas/adventurer.gd")
const UI := preload("res://scripts/atlas/valley_ui.gd")
const DATA := Person.DATA
const INK := UI.INK
const PALE := Color("edf3df")
const GOLD := UI.HONEY
const PAPER := UI.CREAM
const DIM := Color("58736b")
const LEAVES := [["cover","cover_plus","heavy"],["riposte","riposte_plus","assault"]]
var selected := ""
var offset := 0

func focus_member(person: Person) -> void:
    selected=person.specialty
    offset=maxi(0,person.known_jobs().find(person.main_job)-2)

func arrange(hero: Person, zones: Dictionary[String,Rect2]) -> void:
    var jobs := hero.known_jobs()
    var start := 774. if jobs.size()<=3 else 826.
    var span := 729. if jobs.size()<=3 else 626.
    var width := span/mini(3,jobs.size())
    for i in mini(3,jobs.size()):
        zones["job_"+jobs[i+offset]]=Rect2(start+width*i,292,width-12,88)
    if offset>0: zones["jobs_prev"]=Rect2(763,309,52,52)
    if offset+3<jobs.size(): zones["jobs_next"]=Rect2(1450,309,52,52)
    for i in LEAVES.size():
        var x := 778.+365.*i
        var lane: Array = LEAVES[i]
        zones["skill_"+lane[0]]=Rect2(x+19.,451,303,96)
        zones["skill_"+lane[1]]=Rect2(x,587,166,104)
        zones["skill_"+lane[2]]=Rect2(x+177,587,166,104)
    if not selected.is_empty() and hero.skill_restriction(selected).is_empty():
        zones["learn_skill"]=Rect2(1246,829,224,61)

func act(key: String, hero: Person, zones: Dictionary[String,Rect2]) -> bool:
    if key=="confirm" and zones.has("learn_skill"): key="learn_skill"
    if not zones.has(key): return false
    if key in ["jobs_prev","jobs_next"]:
        offset+=1 if key=="jobs_next" else -1
    elif key.begins_with("job_"):
        if not hero.change_job(key.trim_prefix("job_")): return false
        selected=""
    elif key.begins_with("skill_"):
        selected=key.trim_prefix("skill_")
    elif key=="learn_skill":
        if not hero.learn_skill(selected): return false
    else: return false
    return true

func _skill(page,hero: Person,key: String,root: bool) -> void:
    var node: Dictionary = DATA.skills[key]
    var id := "skill_"+key
    var box: Rect2 = page.zones[id]
    var p := box.get_center()
    var known := hero.has_skill(key)
    var available := hero.skill_restriction(key)==""
    var chosen := selected==key
    var tint := INK if known else Color("ffe8a7") if chosen else PALE if available else Color("e4e7da")
    var border := GOLD if chosen or page.hovered==id else UI.TEAL if known or available else Color("c8d2bd")
    var ink := PAPER if known else INK if available or chosen else DIM
    UI.panel(page,box,tint,border)
    var mark := Color.WHITE if known or chosen or available else Color(.8,.84,.83,.6)
    if root:
        page._art(node.icon,p.x-97,p.y,52,mark)
        page._text(node.name,p.x+28,p.y-18,29,ink)
        page._text(node.summary,p.x+28,p.y+19,21,ink)
    else:
        page._art(node.icon,p.x,p.y-17,40,mark)
        page._text(node.name,p.x,p.y+25,24,ink)
    if known: page._art("diamond",box.end.x-19,box.position.y+18,23)

func _jobs(page,hero: Person) -> void:
    page._text("职业",818,262,27,INK)
    for arrow: String in ["jobs_prev","jobs_next"]:
        if page.zones.has(arrow): page._round(arrow,"left" if arrow=="jobs_prev" else "right")
    for job: String in hero.known_jobs():
        var key := "job_"+job
        if not page.zones.has(key): continue
        var box: Rect2 = page.zones[key]
        var p := box.get_center()
        var active := hero.main_job==job
        var tech: Dictionary = DATA.skills.get(DATA.jobs[job].get("skill",""),{})
        UI.panel(page,box,INK if active else PALE,GOLD if page.hovered==key else UI.TEAL if active else Color("aecfc1"))
        page._art(tech.get("icon","medal"),p.x-56.,p.y,47)
        page._text(hero.title_of(job),p.x+28,p.y-15,26,PAPER if active else INK)
        page._text(tech.get("name",""),p.x+28,p.y+17,22,GOLD if active else DIM)

func _details(page,hero: Person) -> void:
    var job: String = page.hovered.trim_prefix("job_") if page.hovered.begins_with("job_") else hero.main_job
    var job_view: bool = selected=="" or page.hovered.begins_with("job_")
    var id: String = DATA.jobs[job].get("skill","") if job_view else selected
    var skill: Dictionary = DATA.skills.get(id,{})
    UI.patch(page,"card",Rect2(772,714,720,196),INK,25.)
    var title: String = skill.get("name",hero.title_of(job))
    if job_view: title+="　·　"+hero.title_of(job)
    var half: float = page.font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,29).x * .5
    page._art(skill.get("icon","medal"),1124-half,753,42)
    page._text(title,1160,753,29,GOLD)
    page._fit(skill.get("text",""),1132,798,24,675,PAPER)
    if job_view:
        page._text(hero.effect_of(job),1130,863,23,UI.MINT)
        return
    var reason := hero.skill_restriction(id)
    if reason!="":
        page._text(reason,1130,864,23,UI.MINT if hero.has_skill(id) else GOLD)
    else:
        var note: String = "学会后无法选择" + DATA.skills[skill.other].name if skill.level==1 else "消耗 1 技能点"
        page._text(note,1008,859,23,PAPER)
        page._button("learn_skill","学习  1 点" if skill.level==1 else "学习",true)

func paint(page,hero: Person) -> void:
    _jobs(page,hero)
    page._text("个人专长",846,421,27,INK)
    page._text("技能点  %d"%hero.skill_points,1408,421,25,UI.TEAL)
    for i in LEAVES.size():
        var lane: Array = LEAVES[i]
        var stem: Rect2 = page.zones["skill_"+lane[0]]
        var center := stem.get_center().x
        var color := UI.TEAL if hero.has_skill(lane[0]) else Color("aebfb0")
        page.draw_line(Vector2(center,545),Vector2(center,565),color,4.)
        page.draw_polyline(PackedVector2Array([Vector2(center-88,589),Vector2(center-88,565),
            Vector2(center+88,565),Vector2(center+88,589)]),color,4.)
        for id: String in lane: _skill(page,hero,id,id==lane[0])
    _details(page,hero)
