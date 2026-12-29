extends "res://scripts/atlas/army_roll.gd"
## 正式队伍和 F7 排练共用立体阵台，两种名册相互隔离。筛选、排序、分合与身份仍由名册处理。
const Stage := preload("res://scripts/atlas/parade_stage.gd")
const CANVAS := Rect2(0,0,1600,1000)
@onready var valley:=preload("res://scripts/atlas/parade_valley.gd").new(self)
@export var stage_scene: PackedScene
var stage: Stage
const LIST := Stage.LIST
const ROWS := 3
const STEP := LIST.size.y / ROWS
const TRACK := Rect2(1554,116,44,752)
var first_row := 0
var options_open := false
var _peek := false
var _cells: Array[Rect2] = []
var _targets: Array[String] = []
var _reveal := false
var _drag := false
var _grab := 0.
var _pan := 0.

func _ready() -> void:
    visibility_changed.connect(_playback)

func _playback() -> void:
    if not stage: return
    var active := is_visible_in_tree()
    stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
    stage.process_mode=PROCESS_MODE_INHERIT if active else PROCESS_MODE_DISABLED

func in_transit() -> bool:
    return stage!=null and stage.moving()

func bind(source: Roster, face: Font, ink: Material, practice: bool=false) -> void:
    super.bind(source,face,ink,practice)
    first_row=0
    options_open=false
    _peek=false
    _drag=false
    _reveal=false
    _pan=0.
    if stage: stage.scroll_to(0.,false)

func hover(key: String) -> void:
    if key==_hover: return
    super.hover(key)
    if stage:
        var focus:=candidate if candidate else selected
        stage.highlight(focus.number if focus else -1,int(key.trim_prefix("unit_")) if key.begins_with("unit_") else -1)

func _few() -> bool:
    return roster.companies.size()<=4

func last_row() -> int:
    return maxi(0,ceili(float(results.size())/COLS)-ROWS)

func _go(row: int, animate:=true) -> void:
    first_row=clampi(row,0,last_row())
    stage.scroll_to(first_row*STEP,animate)

func thumb() -> Rect2:
    var h:=maxf(54.,TRACK.size.y*ROWS/(ROWS+last_row()))
    var ratio:=stage.offset/maxf(STEP,last_row()*STEP)
    return Rect2(TRACK.position.x,TRACK.position.y+ratio*(TRACK.size.y-h),TRACK.size.x,h)

func _drag_to(y: float) -> void:
    var fraction:=clampf((y-TRACK.position.y-_grab)/(TRACK.size.y-thumb().size.y),0.,1.)
    first_row=roundi(fraction*last_row())
    stage.scroll_to(fraction*last_row()*STEP,false)

func scroll_input(event: InputEvent, point: Vector2) -> bool:
    if not stage or state in [State.SPLIT, State.TRAIN]: return false
    if event is InputEventMouseMotion and _drag:
        if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
            _drag_to(point.y)
        else:
            _drag=false
            _go(first_row)
        return true
    if event is InputEventMouseMotion and state==State.LIST and not options_open:
        # 从标题移到条件时，保留整条路径，避免跨过两个按钮之间的空白便关闭。
        var area: Rect2=Rect2(0,0,1500,100) if _peek else _zones.get("options",Rect2())
        if _peek!=area.has_point(point):
            _peek=not _peek
            if _peek:
                _arrange_options()
            else:
                for key in _labels: _zones.erase(key)
                _labels.clear()
                for i in SORT_NAMES.size(): _zones.erase("sort_%d"%i)
            queue_redraw()
    if event is InputEventPanGesture:
        _pan+=event.delta.y
        if absf(_pan)>=1.:
            _go(first_row+int(_pan))
            _pan-=int(_pan)
        return true
    if not event is InputEventMouseButton: return false
    if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
        if event.pressed and not _drag:
            _go(first_row+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1))
        return true
    if event.button_index!=MOUSE_BUTTON_LEFT: return false
    if _drag and not event.pressed:
        _drag_to(point.y)
        _drag=false
        _go(first_row)
        return true
    if not event.pressed or not TRACK.has_point(point) or last_row()==0: return false
    _drag=true
    var handle:=thumb()
    _grab=point.y-handle.position.y if handle.has_point(point) else handle.size.y*.5
    _drag_to(point.y)
    return true

func _move(delta: int) -> void:
    if results.is_empty(): return
    var current:=candidate if state==State.MERGE else selected
    var columns:=2 if _few() else COLS
    if absi(delta)==COLS: delta=signi(delta)*columns
    var i:=results.find(current)
    if i<first_row*columns or i>=(first_row+ROWS)*columns:
        i=first_row*columns
    else:
        i=clampi(i+delta,0,results.size()-1)
    while i>=0 and i<results.size():
        if _enabled(results[i]):
            if state==State.MERGE: candidate=results[i]
            else: selected=results[i]
            return
        i+=signi(delta)

func act(key: String) -> void:
    if state == State.TRAIN:
        super.act(key)
        _reveal = state == State.LIST
        return
    if state!=State.SPLIT and key in ["member_prev","member_next","row_up","row_down"]:
        _move({"member_next":1,"member_prev":-1,"row_down":COLS,"row_up":-COLS}[key])
        _reveal=true
        return
    if key=="options" and state==State.LIST and _zones.has("options"):
        options_open=not options_open
        return
    if state!=State.SPLIT:
        match key:
            "prev_page": _go(first_row-ROWS)
            "next_page": _go(first_row+ROWS)
            "top": _go(0)
            "bottom": _go(last_row())
        if key in ["prev_page","next_page","top","bottom"]: return
    options_open=false
    if key.begins_with("filter_") or key.begins_with("sort_"):
        _go(0,false)
    if state==State.LIST and selected and key=="unit_%d"%selected.number:
        selected=null
        return
    _reveal=key in ["commit_split","commit_merge","merge","split","details","train"]
    super.act(key)

func _amount_zones(limit: int, track: Rect2) -> void:
    var steps: int = mini(100, limit)
    for k in steps:
        var n: int = 1 + roundi(float(k) * (limit - 1) / maxi(1, steps - 1))
        var width: float = track.size.x / steps
        _zones["amount_%d" % n] = Rect2(track.position.x + k * width, track.position.y, width, track.size.y)

func _arrange_training() -> void:
    var index: int = 0
    for choice: String in Roster.TRAINING:
        if roster.instructor(choice): _zones["train_" + choice] = valley.training_box(index)
        index += 1
    var limit: int = journey.training_limit(selected)
    if limit == 0 or not roster.instructor(route):
        _zones["details"] = Rect2(1410,899,138,62)
        return
    amount = clampi(amount, 1, limit)
    if amount > 1: _zones["minus"] = Rect2(1003,890,50,50)
    if amount < limit: _zones["plus"] = Rect2(1143,890,50,50)
    if limit > 1: _amount_zones(limit, Rect2(1016,944,164,42))
    # 单队时右侧是进入训练的按钮，将支付与入口错开，避免连续点击直接扣钱。
    _zones["commit_train"] = Rect2(1207,899,191,62)
    _zones["details"] = Rect2(1410,899,138,62)

func arrange(zones: Dictionary[String,Rect2]) -> void:
    _peek=false
    _arrange_units(zones)
    if not stage:
        stage=stage_scene.instantiate() as Stage
        add_child(stage)
        stage.scrolled.connect(_update_window)
    _playback()
    if (selected and not review) or state!=State.LIST:
        _zones["close_party"]=Rect2(1508,10,72,72)
        _zones["board_back"]=Rect2(1430,10,72,72)
    else:
        _zones["board_back"]=Rect2(1508,10,72,72)
    if state==State.LIST and roster.companies.size()>1:
        _zones["options"]=Rect2(28,10,400 if review else 207,72)
        if options_open: _arrange_options()
    _cells.clear()
    var few:=_few()
    for i in results.size():
        var cols:=2 if few else COLS
        var slot:=LIST.size/Vector2(cols,2 if few else ROWS)
        if roster.companies.size()<=2:
            var center:=800.+(i-(results.size()-1)*.5)*700.
            _cells.append(Rect2(center-320.,200.,640.,545.))
        else:
            _cells.append(Rect2(LIST.position+slot*Vector2(i%cols,floori(float(i)/cols)),slot))
    if selected and not roster.deployed:
        if state == State.TRAIN:
            _arrange_training()
        elif state==State.LIST:
            var trainable: bool = _can_open_training()
            var mergeable: bool = _can_merge()
            if trainable: _zones["train"] = Rect2(1404,889,143,62)
            if mergeable: _zones["merge"] = Rect2(1241 if trainable else 1404,889,143,62)
            if selected.total()>1: _zones["split"] = Rect2(1078 if trainable and mergeable else 1241,889,143,62)
        else:
            _zones["details"]=Rect2(1200,889,138,62)
            if state==State.SPLIT:
                if amount>1: _zones["minus"]=Rect2(413,894,56,56)
                if amount<selected.total()-1: _zones["plus"]=Rect2(1074,894,56,56)
                _amount_zones(selected.total()-1, Rect2(493,887,556,74))
                _zones["commit_split"]=Rect2(1360,889,197,62)
            elif candidate: _zones["commit_merge"]=Rect2(1360,889,197,62)
    var focus:=candidate if candidate else selected
    var preview: TroopStats = Roster.TRAINING.get(route) if state==State.TRAIN and roster.instructor(route) else null
    stage.present(results,_cells,focus.number if focus else -1,preview,amount)
    for unit in results:
        stage.dim(unit.number,unit!=focus and not _enabled(unit))
    if _reveal and focus:
        var row:=floori(float(results.find(focus))/COLS)
        _go(clampi(first_row,row-ROWS+1,row),false)
    elif first_row>last_row(): _go(last_row(),false)
    _reveal=false
    _update_window()

func _arrange_options() -> void:
    var x:=465. if review else 249.
    for i in TYPE_FILTERS.size():
        var kind: int=TYPE_FILTERS[i]
        if i!=filter and i!=0 and not roster.companies.any(func(u: Company) -> bool:
            return u.injured()>0 if kind==-2 else u.stats.role==kind): continue
        var key:="filter_%d"%i
        _labels[key]=NAMES[i]
        var w:=(109. if i==5 else 85.) if review else (87. if i==5 else 61.)
        _zones[key]=Rect2(x,20,w,51)
        x+=w+3.
    for i in SORT_NAMES.size():
        _zones["sort_%d"%i]=Rect2(1192+98*i,20,94,51) if review else Rect2(715+68*i,20,64,51)

func _box(i: int) -> Rect2:
    var rect:=_cells[i]
    rect.position.y-=stage.offset
    return rect

# 滚动时只更新当前可见的命中区。角色、阵台和排练名册都留在原地。
func _update_window() -> void:
    for key in _targets: _zones.erase(key)
    _targets.clear()
    var start:=floori(stage.offset/STEP)*COLS
    for i in range(start,mini(start+(ROWS+1)*COLS,results.size())):
        if not _enabled(results[i]): continue
        var rect:=_box(i).intersection(LIST)
        if not rect.has_area(): continue
        var key:="unit_%d"%results[i].number
        _targets.append(key)
        _zones[key]=rect
    queue_redraw()

func _draw() -> void:
    if not stage: return
    draw_texture_rect(stage.get_texture(),CANVAS,false)
    var start:=floori(stage.offset/STEP)*COLS
    for i in range(start,mini(start+(ROWS+1)*COLS,results.size())):
        valley.strip(results[i],_box(i))
    valley.header(options_open or _peek)
    if last_row()>0:
        valley.scrollbar(TRACK,thumb(),_drag)
    if results.is_empty(): _label("暂无部队",800,470,36,SEA)
    var viewed:=candidate if candidate else selected
    if not viewed and _hover.begins_with("unit_") and _zones.has(_hover):
        var number:=int(_hover.trim_prefix("unit_"))
        for unit in results:
            if unit.number==number:
                viewed=unit
                break
    if viewed: valley.status(viewed)
