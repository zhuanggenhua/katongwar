extends "res://scripts/atlas/guild_fittings.gd"
## 跟随和环视共用完整屋架、灯具与室内陈设。仅平面图整体切顶。
const VIEWS := [
    ["门厅",Vector3(G.AXIS+.62,3.21,G.FRONT-.43),Vector3(-4.54,2.98,-10.68),78.],
    ["一楼餐区",Vector3(.94,3.17,-3.21),Vector3(3.95,1.93,-9.62),70.],
    ["委托处",Vector3(-4.22,2.27,-10.49),Vector3(-5.46,2.10,-15.14),68.],
    ["侧厅",Vector3(-1.34,2.54,-8.77),Vector3(-11.88,1.97,-10.31),65.],
    ["议事桌",Vector3(-10.04,7.15,-15.45),Vector3(-6.45,5.68,-17.73),78.],
    ["炉边酒馆",Vector3(1.25,2.85,-9.63),Vector3(3.79,1.97,-13.23),72.],
    ["从楼梯看大厅",Vector3(-14.47,5.81,-11.80),Vector3(-3.16,2.62,-6.3),73.],
    ["会长书房",Vector3(-13.21,6.63,-15.37),Vector3(-13.93,5.63,-18.44),75.],
    ["二楼通道",Vector3(-14.70,6.27,-13.96),Vector3(-6.81,6.13,-14.32),74.]]
const WALL:=Color("685b69")
const SOFFIT:=Color("653830")
const CAP:=G.EAVES

func frame_camera(camera: Camera3D, index: int) -> void:
    var view: Array=VIEWS[index-1]
    camera.position=view[1]
    camera.fov=view[3]
    camera.look_at(view[2])

func furnish() -> void:
    visible=true
    var center:=G.SHELL.get_center()
    for x: float in [G.WEST,G.EAST]:
        var inward:=1. if x<G.AXIS else -1.
        _box(Vector3(x,(CAP+G.COLLAR)*.5,(G.FRONT+G.EDGE)*.5),Vector3(.24,CAP-G.COLLAR,G.FRONT-G.EDGE),WALL)
        _tri(Vector3(x,CAP,G.BACK),Vector3(x,CAP,G.FRONT),Vector3(x,G.RIDGE,G.MID),SOFFIT)
        for z: float in G.SIDE_POSTS:
            if z<G.EDGE: continue
            var a:=Vector3(x+inward*.13,4.36,z)
            beam(a,Vector3(a.x,CAP,a.z),.24,.23,BEAM)
        _box(Vector3(x,CAP-.18,G.MID),Vector3(.44,.26,G.DEPTH),BEAM)
    finish()
    get_child(-1).name="Gables"
    _box(Vector3(center.x,(CAP+.48)*.5,G.FRONT),Vector3(G.WIDTH,CAP-.48,.17),WALL)
    var windows:=preload("res://scripts/atlas/guild_windows.gd").new()
    windows.name="FrontWindows"
    add_child(windows)
    windows.build(false,true,false)
    for y: float in [4.18,CAP-.15]:
        _box(Vector3(center.x,y,G.FRONT-.085),Vector3(G.WIDTH,.21,.29),BEAM)
    for x: float in G.BAYS:
        _box(Vector3(x,CAP*.5,G.FRONT-.12),Vector3(.21,CAP,.27),BEAM)
    var crown:=Vector3(G.AXIS,G.DOOR_SPRING,G.FRONT-.21)
    var radius:=G.DOOR_WIDTH*.5
    _box(Vector3(G.AXIS,crown.y*.5,crown.z),Vector3(G.DOOR_WIDTH+.18,crown.y,.18),OAK)
    for i in 16:
        var a:=Vector3(cos(i*PI/16),G.DOOR_ARC*sin(i*PI/16),0)*radius
        var b:=Vector3(cos((i+1)*PI/16),G.DOOR_ARC*sin((i+1)*PI/16),0)*radius
        _tri(crown,crown+a,crown+b,EDGE)
        beam(crown+a,crown+b,.19,.18,BEAM)
    for side: float in [-1,1]:
        var x:=G.AXIS+side*G.DOOR_WIDTH*.25
        _box(Vector3(x,crown.y*.5,G.FRONT-.29),Vector3(G.DOOR_WIDTH*.49,crown.y,.06),EDGE)
        for y: float in [.64,1.54]:
            _box(Vector3(x,y,G.FRONT-.33),Vector3(.9,.12,.06),BEAM)
        drum(Vector3(G.AXIS+side*.16,1.11,G.FRONT-.4),.088,.085,.19,GOLD,6)
    finish()
    get_child(-1).name="StreetWall"
    for side: float in [-1,1]:
        var eave:=G.MID+side*G.DEPTH*.5
        _quad(Vector3(G.WEST,CAP,eave),Vector3(G.EAST,CAP,eave),Vector3(G.EAST,G.RIDGE,G.MID),Vector3(G.WEST,G.RIDGE,G.MID),SOFFIT)
        for i in 5:
            var f:=i/5.
            _box(Vector3(center.x,lerpf(CAP,G.RIDGE,f)-.065,lerpf(eave,G.MID,f)),Vector3(G.WIDTH,.19,.19),BEAM)
    for x: float in G.TRUSSES:
        var peak:=Vector3(x,G.RIDGE-.17,G.MID)
        for z: float in [G.FRONT,G.BACK]:
            beam(Vector3(x,CAP-.19,z),peak,.33,.39,BEAM)
        # 议事区上方两榀用抬高的横梁，在两侧斜椽之间收短。
        var tie:=G.tie_level(x)
        var raised:=tie>G.TIE
        var inset:=(tie-CAP+.19)*G.DEPTH*.5/(G.RIDGE-CAP+.02) if raised else 0.
        beam(Vector3(x,tie,G.FRONT-inset),Vector3(x,tie,G.BACK+inset),.38,.44,BEAM)
        beam(peak,Vector3(x,tie,G.MID),.29,.33,OAK)
        if raised:
            for pier: Rect2 in [G.POST,G.PILLARS[2]]:
                var z:=pier.get_center().y
                beam(Vector3(x,G.TIE,z),Vector3(x,tie,z),.24,.27,OAK)
    finish()
    get_child(-1).name="Roof"
    for i in G.PILLARS.size():
        var p: Vector2=G.PILLARS[i].get_center()
        var y:=G.SPLICE
        var a:=Vector3(p.x,y,p.y)
        _box(a+Vector3.UP*(G.TIE-y)*.5,Vector3(.64,G.TIE-y,.64),OAK)
        var b:=Vector3(p.x,G.TIE,p.y)
        _box(b-Vector3.UP*.31,Vector3(.83,.36,.83),BEAM)
        for along: Vector3 in [Vector3.BACK,Vector3.RIGHT]:
            for side: float in [-1.,1.]:
                beam(b-Vector3.UP*2.08,b+along*1.95*side-Vector3.UP*.12,.28,.32,OAK)
                beam(b-Vector3.UP*1.58,b+along*1.47*side-Vector3.UP*.12,.19,.19,EDGE)
        finish()
        get_child(-1).name="Post%d"%i
    for z: float in [G.POST.get_center().y,G.PILLARS[2].get_center().y]:
        _box(Vector3(center.x,G.TIE,z),Vector3(G.WIDTH,.36,.39),BEAM)
        _box(Vector3(center.x,G.TIE-.16,z),Vector3(G.WIDTH,.071,.42),EDGE)
    finish()
    get_child(-1).name="Ties"
    for i in [0,4]:
        var l: float=G.TRUSSES[i]
        var r: float=G.TRUSSES[i+1]
        for post: Rect2 in [G.POST,G.PILLARS[2]]:
            var z:=post.get_center().y+.21
            swag(Vector3(l,G.TIE-.066,z),Vector3(r,G.TIE-.066,z),PATINA if i==0 else WINE,.74,.73)
    for x: float in [G.AXIS-6.,G.AXIS+6.]:
        _pennant(Vector3(x,CAP-.31,G.POST.get_center().y+.18),1.39,2.09,WINE if x<0 else PATINA)
    finish()
    get_child(-1).name="Drapery"
    _hall_pendant()
    finish()
    get_child(-1).name="HallPendant"
    for table: Rect2 in [G.DINING,G.COMMON]:
        var p:=G.pendant(table)
        var truss_x:=G.AXIS+signf(p.x-G.AXIS)*8.
        var suspension:=Vector3(p.x,G.tie_level(truss_x),p.z)
        beam(suspension,Vector3(truss_x,suspension.y,p.z),.14,.16,BEAM)
        for i in 8:
            var a:=p+radial(i*PI/4)*1.026
            var b:=p+radial((i+1)*PI/4)*1.026
            beam(a,b,.12,.14,BEAM)
            beam(a+Vector3.UP*.087,b+Vector3.UP*.087,.092,.044,METAL)
            if i%2==0:
                beam(a,suspension,.04,.04,METAL)
                _lantern(a+Vector3.DOWN*.48,.86)
        finish()
        get_child(-1).name="DiningPendant" if table==G.DINING else "SupperPendant"

# 中央吊枝灯从横梁下悬，六个灯盏围绕一根铜轴。
func _hall_pendant() -> void:
    var p:=G.HALL_LAMP
    var socket:=Vector3(p.x,G.TIE-.17,p.z)
    beam(socket,p,.074,.074,BEAM)
    drum(socket-Vector3.UP*.14,.13,.26,.163,METAL,10)
    drum(p-Vector3.UP*.13,.152,.235,.3,METAL,10)
    drum(p-Vector3.UP*.31,.053,.159,.19,GOLD,8)
    for i in 6:
        var arm:=radial(TAU*(i+.5)/6)
        var elbow:=p+arm*.59-Vector3.UP*.16
        var cup:=p+arm*.92+Vector3.UP*.073
        beam(p,elbow,.079,.093,METAL)
        beam(elbow,cup,.079,.093,METAL)
        drum(cup,.105,.268,.135,METAL,10)
        drum(cup+Vector3.UP*.135,.237,.295,.204,Color("ffde88"),10)
        drum(cup+Vector3.UP*.339,.295,.165,.148,Color("ffec9e"),10)
        drum(cup+Vector3.UP*.488,.165,.042,.025,GOLD,10)
