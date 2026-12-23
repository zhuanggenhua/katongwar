extends "res://scripts/atlas/stonework.gd"
## 外墙两侧共用洞口坐标。前厅是拱窗，后楼各房间及走廊用平顶十字窗。
const G:=preload("res://scripts/atlas/guild_plan.gd")

const PROJECTION := .21
const LOW_SILL := .98
const UPPER_SILL := 4.96
const PANE_HEIGHT := 1.96

func build(outside: bool, front: bool, sides: bool) -> void:
    var face:=1. if outside else -1.
    var lift:=G.FLOOR if outside else 0.
    if front:
        for x: float in G.FRONT_WINDOWS:
            _opening(Vector3(x,lift,G.FRONT+PROJECTION*face),0. if outside else PI,outside)
            _opening(Vector3(x,lift,G.FRONT+PROJECTION*face),0. if outside else PI,outside,true,true)
        _opening(Vector3(G.AXIS,lift,G.FRONT+PROJECTION*face),0. if outside else PI,outside,true)
    if sides:
        _side_lights(outside,false)
    finish()

func upper(outside: bool) -> void:
    _north_lights(outside,true)
    _side_lights(outside,true)
    finish()
    get_child(-1).name="UpperGlazing"

func council_windows(outside: bool) -> void:
    _north_lights(outside,false)
    finish()
    get_child(-1).name="GroundGlazing"

func _north_lights(outside: bool, upstairs: bool) -> void:
    var face: float=-1. if outside else 1.
    var lift:=G.FLOOR if outside else 0.
    for bay: Vector2 in (G.REAR_HIGH if upstairs else G.REAR_LOW):
        var origin:=Vector3(bay.x,lift,G.BACK+face*PROJECTION)
        _casement(origin,PI if outside else 0.,bay.y,upstairs,outside)

func _side_lights(outside: bool, upstairs: bool) -> void:
    var lift:=G.FLOOR if outside else 0.
    for s: float in [-1.,1.]:
        var edge:=G.WEST if s<0 else G.EAST
        var face:=s if outside else -s
        var bays: Array=G.WEST_HIGH if upstairs else G.WEST_LOW
        if s>0:
            bays=G.EAST_HIGH if upstairs else G.EAST_LOW
        for bay: Vector2 in bays:
            var origin:=Vector3(edge+face*PROJECTION,lift,bay.x)
            if bay.x>G.EDGE and not upstairs:
                _opening(origin,face*PI*.5,outside,false,false,bay.y*.5)
            else:
                _casement(origin,face*PI*.5,bay.y,upstairs,outside)

func _casement(origin: Vector3, turn: float, width: float, upstairs: bool, outside: bool) -> void:
    var start:=verts.size()
    var sill:=UPPER_SILL if upstairs else LOW_SILL
    var center:=Vector3.UP*(sill+PANE_HEIGHT*.5)
    var oak:=Color("523339")
    var trim:=Color("af6b40") if outside else Color("8f5037")
    var sky:=Color("fcb660") if outside else Color("acdbee")
    # 窗套回收到墙身内。窗框与玻璃都包含在图示窗宽内。
    _box(center+Vector3.FORWARD*.112,Vector3(width,PANE_HEIGHT,.22),oak)
    for row in 3:
        var height:=PANE_HEIGHT/3.
        _box(center+Vector3(0,(row-1)*height,.009),Vector3(width-.12,height,.038),sky.darkened(.09*(2-row)))
    for s: float in [-1.,1.]:
        _box(center+Vector3(s*(width*.5-.055),0,.043),Vector3(.11,PANE_HEIGHT,.112),oak)
        _box(center+Vector3(s*(width*.5-.11),0,.057),Vector3(.027,PANE_HEIGHT-.17,.059),trim)
        _box(center+Vector3(0,s*(PANE_HEIGHT*.5-.045),.046),Vector3(width,.09,.117),oak)
    _box(center+Vector3(0,0,.047),Vector3(.061,PANE_HEIGHT-.11,.078),oak)
    _box(center+Vector3(0,.37,.047),Vector3(width-.12,.063,.078),oak)
    _box(center+Vector3(0,.37,.095),Vector3(.084,.096,.023),GOLD)
    _box(Vector3(0,sill-.042,0),Vector3(width+.16,.13,.192),STONE if outside else trim)
    _orient(start,origin,turn)

func _opening(origin: Vector3, turn: float, outside: bool, high:=false, small:=false, radius: float=G.WINDOW_RADIUS) -> void:
    var start:=verts.size()
    var r:=.54 if small else radius
    var sill:=G.HIGH_SILL if high else G.SILL
    var h:=.78 if small else (G.HIGH_SPRING if high else G.SPRING)-sill
    var wood:=Color("50303a")
    var trim:=Color("c89361") if outside else Color("965739")
    var glass:=Color("fbb969") if outside else Color("99c5de")
    var crown:=Vector3.UP*(sill+h)
    var mid:=crown-Vector3.UP*h*.5
    _box(mid+Vector3.FORWARD*.112,Vector3(r*2,h,.214),wood)
    # 内外共用窗芯的分格与菱形铜饰。下端压暗，窗拱处保留透光。
    for pane in 4:
        var level:=(pane+.5)/4.
        _box(mid+Vector3.UP*h*(level-.5),Vector3(r*2,h*.25+.002,.056),glass.darkened(.22*(1.-level)))
    if not high:
        var join:=mid+Vector3.BACK*.083
        for x: float in [-1.,1.]:
            for y: float in [-1.,1.]:
                beam(join+Vector3.RIGHT*x*.235,join+Vector3.UP*y*.31,.048,.049,trim)
        _box(join,Vector3(.131,.19,.065),GOLD)
        for x: float in [-1.,1.]:
            _box(mid+Vector3(x*(r-.203),0,.045),Vector3(.036,h,.045),trim)
    for i in 16:
        var a:=Vector3(cos(i*PI/16),sin(i*PI/16),0)
        var b:=Vector3(cos((i+1)*PI/16),sin((i+1)*PI/16),0)
        _tri(crown,crown+a*r,crown+b*r,glass)
        beam(crown+a*r,crown+b*r,.18,.17,wood)
        beam(crown+a*(r-.12),crown+b*(r-.12),.061,.093,trim)
        if i%4==0 and i>0:
            beam(crown+Vector3.BACK*.04,crown+a*(r-.12)+Vector3.BACK*.04,.055,.062,wood)
    for sign_x: float in [-1,1]:
        _box(mid+Vector3.RIGHT*sign_x*r,Vector3(.18,h,.18),wood)
        _box(mid+Vector3.RIGHT*sign_x*(r-.12),Vector3(.06,h,.11),trim)
        _box(mid+Vector3(sign_x*r,h*.5,.04),Vector3(.29,.17,.21),trim)
    _box(mid+Vector3.BACK*.046,Vector3(.084,h,.078),wood)
    for y: float in ([h*.5] if high else [0.,h*.5]):
        _box(mid+Vector3(0,y,.049),Vector3(r*2,.09,.08),wood)
    _box(Vector3(0,sill,.054),Vector3(2*r+.22,.17,.30),STONE)
    _orient(start,origin,turn)

func _orient(start: int, origin: Vector3, turn: float) -> void:
    for i in range(start,verts.size()):
        verts[i]=origin+verts[i].rotated(Vector3.UP,turn)
        norms[i]=norms[i].rotated(Vector3.UP,turn)
