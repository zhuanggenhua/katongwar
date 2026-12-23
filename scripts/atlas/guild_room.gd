extends "res://scripts/atlas/guild_carpentry.gd"
## Ground-floor shell and public service area.
func furnish() -> void:
    rng.seed=8422
    _shell()
    var fittings:=preload("res://scripts/atlas/guild_fittings.gd").new()
    fittings.name="HallFittings"
    add_child(fittings)
    fittings.build()
    var arcade:=preload("res://scripts/atlas/guild_gallery.gd").new()
    arcade.name="Arcade"
    add_child(arcade)
    arcade.furnish()
    var trim:=preload("res://scripts/atlas/guild_bays.gd").new()
    add_child(trim)
    trim.build()
    var work:=preload("res://scripts/atlas/guild_work.gd").new()
    work.name="Registry"
    add_child(work)
    work.furnish()
    var bar:=preload("res://scripts/atlas/guild_bar.gd").new()
    bar.name="Tavern"
    add_child(bar)
    bar.furnish()
    var council:=preload("res://scripts/atlas/guild_council.gd").new()
    council.name="Council"
    add_child(council)
    council.position.y=G.RAIL_LEVEL
    council.furnish()
    var facade:=preload("res://scripts/atlas/guild_windows.gd").new()
    facade.name="CouncilWindows"
    add_child(facade)
    facade.council_windows(false)
    var upper:=preload("res://scripts/atlas/guild_windows.gd").new()
    upper.name="UpperShell"
    add_child(upper)
    upper.upper(false)
    _upper_shell()
    _reception()
    finish()
    get_child(-1).name="Reception"
    preload("res://scripts/atlas/guild_notices.gd").build(self)
    var taproom:=preload("res://scripts/atlas/guild_taproom.gd").new()
    taproom.name="Taproom"
    add_child(taproom)
    taproom.furnish()
    finish()
    get_child(-1).name="NoticeBoard"

func _shell() -> void:
    var west:=G.WEST
    var east:=G.EAST
    var front:=G.FRONT
    var rear:=G.BACK
    var center:=_at(G.SHELL)
    _box(center+Vector3.DOWN*.29,Vector3(G.WIDTH+.14,.52,G.DEPTH+.14),Color("867583"))
    _pavement(west,east,front,G.BACK)
    for side: float in [-1,1]:
        var bound:=west if side<0 else east
        var edge:=G.PORTAL.x+side*G.DOOR_WIDTH*.5
        var length:=absf(edge-bound)
        var mid:=(edge+bound)*.5
        _box(Vector3(mid,.25,front),Vector3(length,.5,.21),OAK)
        _box(Vector3(mid,.52,front),Vector3(length,.11,.28),EDGING)
        _box(Vector3(edge+side*.12,.56,front),Vector3(.23,1.12,.27),EDGING)
        _box(Vector3(edge+side*.12,1.13,front),Vector3(.27,.11,.31),GOLD)
    _box(Vector3(G.PORTAL.x,0,front+.34),Vector3(G.DOOR_WIDTH,.05,.76),OAK)
    for x: float in G.FRONT_WINDOWS:
        var span:=2*G.WINDOW_RADIUS+.18
        _box(Vector3(x,.42,front+.04),Vector3(span,.19,.27),STONE)
    var left:=west
    var a:=G.DELIVERY_X-G.DELIVERY_WIDTH*.5
    var b:=G.DELIVERY_X+G.DELIVERY_WIDTH*.5
    for bay: Vector2 in [Vector2(left,a),Vector2(b,east),Vector2(a,b)]:
        var sill:=G.DELIVERY_HEIGHT if bay.x==a else 0.
        var height:=4.2-sill
        _box(Vector3((bay.x+bay.y)*.5,sill+height*.5,rear),Vector3(bay.y-bay.x,height,.24),Color("504657"))
        for row in 9:
            var x:=bay.x
            var low:=maxf(sill,.448*row)
            var high:=.448*(row+1)-.021
            if high<=low: continue
            while x<bay.y-.001:
                var span:=minf(.65 if x==bay.x and row%2 else 1.3,bay.y-x)
                _box(Vector3(x+span*.5,(low+high)*.5,rear+.134),Vector3(maxf(.003,span-.023),high-low,.046),Color("747484").darkened(rng.randf_range(0,.16)))
                x+=span
    for x: float in [left,G.WEST+8.,G.WEST+16.,east]:
        _box(Vector3(x,1.87,rear+.10),Vector3(.21,3.74,.186),DARK)
    finish()
    get_child(-1).name="RearWall"
    preload("res://scripts/atlas/guild_delivery.gd").build(_box,false)
    finish()
    get_child(-1).name="DeliveryDoor"
    for side: float in [-1,1]:
        var x:=west if side<0 else east
        var wall_mid:=(G.BACK+front)*.5
        var d:=front-G.BACK
        _box(Vector3(x,2.04,wall_mid),Vector3(.21,G.COLLAR,d),Color("4c4755"))
        for j in 8:
            var z:=G.BACK
            while z<front-.02:
                var len:=minf(.64 if z==G.BACK and j%2 else 1.34,front-z)
                _box(Vector3(x-.11*side,.246+j*.48,z+len*.5),Vector3(.032,.458,len-.022),Color("727385").darkened(rng.randf_range(.03,.115)))
                z+=len
        for h: float in [.36,3.92]: _box(Vector3(x,h,wall_mid),Vector3(.31,.21,d),DARK)
        for z: float in G.SIDE_POSTS:
            _box(Vector3(x-side*.10,2.04,z),Vector3(.19,4.08,.20),OAK)
    var windows:=preload("res://scripts/atlas/guild_windows.gd").new()
    windows.name="SideWindows"
    add_child(windows)
    windows.build(false,false,true)
    finish()
    get_child(-1).name="GroundShell"

func _upper_shell() -> void:
    var z:=(G.BACK+G.EDGE)*.5
    var h:=G.EAVES-G.RAIL_LEVEL
    var y:=G.RAIL_LEVEL+h*.5
    _box(Vector3(G.AXIS,y,G.BACK),Vector3(G.WIDTH,h,.24),Color("b1a0a0"))
    for x: float in [G.WEST,G.WEST+8.,G.WEST+16.,G.EAST]:
        _box(Vector3(x,y,G.BACK+.14),Vector3(.19,h,.11),EDGING)
    for x: float in [G.WEST,G.EAST]:
        _box(Vector3(x,y,z),Vector3(.24,h,G.ARCADE.size.y),Color("8c797b"))
    for height: float in [G.RAIL_LEVEL+.22,G.RAIL_LEVEL+.70,G.RAIL_LEVEL+3.16]:
        _box(Vector3(G.AXIS,height,G.BACK+.15),Vector3(G.WIDTH,.14,.09),OAK)
    finish()
    get_child(-1).name="UpperMasonry"

func _pavement(west: float,east: float,front: float,rear: float) -> void:
    for row in 26:
        var depth:=(front-rear)/26
        var z:=front-depth*(row+.5)
        var x:=west
        while x<east-.02:
            var span:=minf(.57 if x==west and row%2 else rng.randf_range(1.02,1.46),east-x)
            var tone:=Color("b5a893").lerp(Color("738d92"),rng.randf_range(.05,.63))
            _box(Vector3(x+span*.5,-.04,z),Vector3(maxf(.01,span-.02),.08,depth-.022),tone)
            x+=span
    for z: float in [G.BACK+15.90,G.BACK+11.55,G.EDGE,G.BACK+4.0,G.BACK+.8]:
        _box(Vector3((west+east)*.5,.005,z),Vector3(east-west,.016,.125),Color("675353"))
    for x: float in [G.AXIS-8,G.AXIS-4,G.AXIS+4,G.AXIS+8,G.AXIS-1.45,G.AXIS+1.45]:
        _box(Vector3(x,.008,(rear+front)*.5),Vector3(.121,.015,front-rear),Color("605053"))
        for z: float in [G.BACK+15.90,G.BACK+11.55,G.EDGE,G.BACK+4.0,G.BACK+.8]:
            _box(Vector3(x,.018,z),Vector3(.383,.018,.383),Color("625449"))
            drum(Vector3(x,.029,z),.148,.143,.011,Color("c39a57"),4)

func _reception() -> void:
    var c:=_at(G.DESK)
    var w:=G.DESK.size.x
    _box(c+Vector3.UP*.51,Vector3(w,.96,.98),EDGING)
    _box(c+Vector3.UP*.97,Vector3(w,.12,G.DESK.size.y),HONEY)
    _box(c+Vector3(0,1.029,0),Vector3(w,.024,G.DESK.size.y-.05),OAK)
    for at: Vector2 in [G.CLERK,G.SCRIBE,G.BARMAN]:
        var seat:=Vector3(at.x,0,at.y)
        var height:=G.SERVICE_RISE if at==G.BARMAN else G.DAIS_HEIGHT
        drum(seat,.29,.20,height,EDGING,8)
        drum(seat+Vector3.UP*(height-.06),.34,.34,.12,OAK,12)
        drum(seat+Vector3.UP*(height+.06),.32,.30,.025,TEAL,12)
    var rear:=_at(G.BACKING)
    for x in 8:
        var p:=rear+Vector3((x-3.5)*.71,0,0)
        _box(p+Vector3.UP*.44,Vector3(.7,.88,.7),OAK)
        for h: float in [.28,.67]:
            _box(p+Vector3(0,h,.36),Vector3(.64,.31,.06),TIMBER)
            _box(p+Vector3(0,h,.407),Vector3(.16,.05,.041),GOLD)
    # 连拱的彩色扇窗和下方四个受理口共轴。靠库房的墙面留给委托板。
    var base:=c+Vector3(0,0,.40)
    _box(base+Vector3.UP*3.39,Vector3(w,.74,.26),Color("6f6570"))
    for h: float in [3.09,3.69]:
        _box(base+Vector3.UP*h,Vector3(w+.04,.11,.39),EDGING)
        _box(base+Vector3(0,h-.045,.206),Vector3(w,.036,.032),HONEY)
    for j in 5:
        var post:=base+Vector3((j-2)*G.BAY,0,0)
        _box(post+Vector3.UP*1.65,Vector3(.146,1.25,.22),STONE)
        for h: float in [1.13,2.23]:
            _box(post+Vector3.UP*h,Vector3(.23,.14,.29),Color("d6b490"))
        if j==4: break
        var p:=post+Vector3.RIGHT*G.BAY*.5
        var arch:=p+Vector3.UP*2.30
        _box(arch,Vector3(G.BAY,.075,.22),STONE)
        for i in 16:
            var a:=Vector3(cos(i*PI/16.),sin(i*PI/16.),0)
            var b:=Vector3(cos((i+1)*PI/16.),sin((i+1)*PI/16.),0)
            _tri(arch,arch+a*.68,arch+b*.68,Color("29838a") if i%4<2 else Color("226674"))
            if i%2==0: beam(arch+Vector3.BACK*.045,arch+a*.68+Vector3.BACK*.045,.022,.029,HONEY)
            beam(arch+a*.701,arch+b*.701,.20,.132,STONE)
            var high:=arch+Vector3(0,.81,-.10)
            _quad(arch+a*.72+Vector3.FORWARD*.10,arch+b*.72+Vector3.FORWARD*.10,high+Vector3.RIGHT*b.x*.72,high+Vector3.RIGHT*a.x*.72,Color("705661"))
        var panel:=p+Vector3(0,.48,.11)
        _box(panel,Vector3(G.BAY-.06,.82,.05),TEAL.darkened(.24))
        _box(panel+Vector3.BACK*.031,Vector3(G.BAY-.17,.67,.05),TEAL)
        for s: float in [-1,1]:
            for t: float in [-1,1]:
                beam(panel+Vector3(s*.24,0,.068),panel+Vector3(0,t*.24,.068),.031,.029,HONEY)
        _box(panel+Vector3.BACK*.075,Vector3(.093,.093,.027),GOLD)
        var plate:=p+Vector3(0,3.385,.15)
        _box(plate,Vector3(.71,.36,.08),EDGING)
        if j==3:
            _box(plate+Vector3(-.16,0,.052),Vector3(.038,.171,.019),GOLD)
            for side: float in [-1,1]:
                beam(plate+Vector3(.056,-.082,.052),plate+Vector3(.056+.105*side,.082,.052),.035,.026,GOLD)
        else:
            for k in j+1:
                _box(plate+Vector3((k-j*.5)*.096,0,.052),Vector3(.038,.171,.019),GOLD)
    for i in 3:
        _box(c+Vector3(1.96,1.095+.11*i,.03),Vector3(.52,.108,.42),[TEAL,OAK,CRIMSON][i])
    for i in 2:
        var page:=c+Vector3(-1.02+.43*i,1.056,.09)
        _box(page,Vector3(.42,.029,.55),CREAM)
        for j in 5: _box(page+Vector3(0,.017,j*.066-.13),Vector3(.27,.007,.018),OAK)
    var ink:=c+Vector3(-1.55,1.044,-.02)
    drum(ink,.115,.081,.16,EDGING,8)
    beam(ink+Vector3.UP*.11,ink+Vector3(.26,.62,0),.035,.04,DARK)
    _tri(ink+Vector3(.107,.31,0),ink+Vector3(.093,.56,0),ink+Vector3(.294,.69,0),TEAL)
