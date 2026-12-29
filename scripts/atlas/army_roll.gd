extends Node2D
## 独立编队有固定编号。筛选、滚动、排序只改变视图，绝不按页面下标读写军队。
const Journey := preload("res://scripts/atlas/journey.gd")
const Roster := Journey.Roster
const Company := Roster.Company
const UI := preload("res://scripts/atlas/valley_ui.gd")
const COLS := 6
const PAGE := 18
const DARK := Color("092b33")
const GOLD := Color("ffcd39")
const IVORY := Color("fff8e4")
const SEA := Color("004b46")
const TYPE_FILTERS := [-1,TroopStats.Role.GUARD,TroopStats.Role.ARCHER,TroopStats.Role.SPEAR,TroopStats.Role.RAIDER,-2]
const NAMES := ["全部","盾剑","弓手","长枪","战斧","有伤员"]
const SORT_NAMES := ["编号","人数","伤员"]
enum State { LIST, SPLIT, MERGE, TRAIN }
var journey: Journey
var roster: Roster
var review: bool = false
var selected: Company
var results: Array[Company] = []
var state: State = State.LIST
var filter: int = 0
var sorting: int = 0
var amount: int = 1
var route: String = ""
var candidate: Company
var _font: Font
var _zones: Dictionary[String,Rect2] = {}
var _labels: Dictionary[String,String] = {}
var _hover: String = ""

func bind(source: Roster, face: Font, _ink: Material, practice: bool=false) -> void:
    journey=null
    route=""
    roster=source
    review=practice
    _font=face
    filter=0
    sorting=0
    state=State.LIST
    selected=null
    candidate=null

func hover(key: String) -> void:
    if _hover!=key:
        _hover=key
        queue_redraw()

func _matches(unit: Company) -> bool:
    if state==State.MERGE and filter==5: return true
    var kind: int = TYPE_FILTERS[filter]
    return kind==-1 or unit.stats.role==kind or (kind==-2 and unit.injured()>0)

func _before(a: Company,b: Company) -> bool:
    if sorting==1 and a.total()!=b.total(): return a.total()>b.total()
    if sorting==2 and a.injured()!=b.injured(): return a.injured()>b.injured()
    return a.number<b.number

func _can_merge() -> bool:
    for other in roster.companies:
        if other!=selected and other.stats==selected.stats: return true
    return false

func _arrange_units(zones: Dictionary[String,Rect2]) -> void:
    _hover=""
    _zones=zones
    _labels.clear()
    if roster.deployed or (state == State.TRAIN and not _can_open_training()):
        state = State.LIST
        candidate = null
        route = ""
    results=roster.companies.filter(_matches)
    results.sort_custom(_before)
    if state==State.LIST and not results.has(selected): selected=null

func _enabled(unit: Company) -> bool:
    return state==State.LIST or (state==State.MERGE and unit!=selected and unit.stats==selected.stats)

func _can_open_training() -> bool:
    return not review and journey != null and journey.roster == roster and roster.trainable(selected) > 0

func _act_training(key: String) -> void:
    if key == "details" or not _can_open_training():
        state = State.LIST
        route = ""
        return
    var limit: int = journey.training_limit(selected)
    if key.begins_with("train_"):
        var choice: String = key.trim_prefix("train_")
        if roster.instructor(choice): route = choice
        return
    if key in ["row_up", "row_down"]:
        for choice: String in Roster.TRAINING:
            if choice != route and roster.instructor(choice):
                route = choice
                return
    if limit < 1 or not roster.instructor(route): return
    if key in ["plus", "member_next"]: amount = mini(amount + 1, limit)
    elif key in ["minus", "member_prev"]: amount = maxi(amount - 1, 1)
    elif key.begins_with("amount_") and _zones.has(key): amount = int(key.trim_prefix("amount_"))
    elif key in ["commit_train", "confirm"] and _zones.has("commit_train"):
        var trained: Company = journey.train(selected, route, amount)
        if trained:
            if filter == 5 and trained.injured() == 0: filter = 0
            selected = trained
            state = State.LIST
            route = ""

func act(key: String) -> void:
    if state == State.TRAIN:
        _act_training(key)
        return
    if state==State.LIST and key=="confirm":
        if _hover.begins_with("unit_"): key = _hover
        elif _zones.has("train"): key = "train"
    if state==State.SPLIT:
        if key=="confirm": key="commit_split"
        elif key=="member_next": key="plus"
        elif key=="member_prev": key="minus"
    if state==State.MERGE and key=="confirm":
        if not candidate: return
        key="commit_merge"
    match key:
        "train":
            if state != State.LIST or not _can_open_training(): return
            state = State.TRAIN
            amount = 1
            route = ""
            for choice: String in Roster.TRAINING:
                if roster.instructor(choice):
                    route = choice
                    break
        "details":
            state=State.LIST
            candidate=null
        "split":
            if state==State.LIST and selected and not roster.deployed and selected.total()>1:
                state=State.SPLIT
                amount=maxi(1,floori(selected.total()*.5))
        "plus","minus":
            if state==State.SPLIT: amount=clampi(amount+(1 if key=="plus" else -1),1,selected.total()-1)
        "commit_split":
            if state!=State.SPLIT: return
            var new_unit:=roster.split(selected,amount)
            if new_unit:
                if filter==5 and new_unit.injured()==0: filter=0
                selected=new_unit
                state=State.LIST
        "merge":
            if state==State.LIST and selected and not roster.deployed and _can_merge():
                state=State.MERGE
                candidate=null
                var targets:=roster.companies.filter(_enabled)
                if targets.size()==1:
                    candidate=targets.front()
        "commit_merge":
            if state==State.MERGE and candidate and roster.merge(selected,candidate):
                selected=candidate
                candidate=null
                state=State.LIST
        _:
            if state==State.SPLIT:
                if key.begins_with("amount_") and _zones.has(key): amount=int(key.trim_prefix("amount_"))
                return
            if key.begins_with("sort_") and _zones.has(key):
                sorting=int(key.trim_prefix("sort_"))
                selected=null
                return
            if key.begins_with("filter_") and _zones.has(key):
                filter=int(key.trim_prefix("filter_"))
                selected=null
            elif key.begins_with("unit_") and _zones.has(key):
                for unit in results:
                    if unit.number!=int(key.trim_prefix("unit_")): continue
                    if state==State.MERGE: candidate=unit
                    else: selected=unit
                    break

func _label(text: String,x: float,y: float,px: int,color: Color=DARK) -> void:
    var width: float=_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
    var offset: float=(_font.get_ascent(px)-_font.get_descent(px))*.5
    draw_string(_font,Vector2(x-width*.5,y+offset).round(),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _icon(id: String, x: float, y: float, side: float, tint: Color=Color.WHITE) -> void:
    UI.icon(self,id,Rect2(x-side*.5,y-side*.5,side,side),tint)

func _tab(key: String, title: String, active: bool=false) -> void:
    if not _zones.has(key): return
    var box:=_zones[key]
    var fill:=GOLD if active else IVORY
    UI.patch(self,"card",box,fill.lightened(.2) if _hover==key else fill,24.)
    UI.patch(self,"rim",box,SEA if _hover==key else Color("055a4b") if active else Color("a8caba"),24.)
    _label(title,box.get_center().x,box.get_center().y,22,SEA)
