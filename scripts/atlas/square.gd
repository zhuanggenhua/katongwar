extends "res://scripts/atlas/stonework.gd"
const Places := preload("res://scripts/atlas/places.gd")
var rng := RandomNumberGenerator.new()

func _ready() -> void:
    rng.seed = 753
    _paving()
    _district()
    _frontages()
    for p: Vector3 in Places.LINDENS:
        _linden(p,.82+.21*absf(sin(p.x+p.z)))
    _fountain(Vector3(Places.FOUNTAIN.x,0,Places.FOUNTAIN.y))
    var board:=Places.BOARD.get_center()
    _notice(Vector3(board.x,0,board.y))
    for center: Vector3 in Places.PLANTERS: _planter(center)
    for lamp: Vector2 in Places.LAMPS: _lantern(Vector3(lamp.x,0,lamp.y))
    _canal()
    _belfry()
    for i in Places.STALLS.size():
        var s: Vector2=Places.STALLS[i]
        var base:=Vector3(s.x,0,s.y)
        _stall(base,1,i)
        for dx: float in [-1.32,1.32]: drum(base+Vector3(dx,0,0),.058,.058,2.43,TIMBER,6)
        _box(base+Vector3.UP*2.37,Vector3(3.15,.13,.2),TIMBER)
    _garland(Vector3(-6.5,3.8,17),Vector3(6.5,3.8,17))
    for dx: float in [-6.5,6.5]: drum(Vector3(dx,0,17),.087,.087,4,TIMBER)
    finish()

func _linden(p: Vector3, s: float) -> void:
    drum(p,1.16*s,1.16*s,.35,STONE)
    drum(p+Vector3.UP*.35,1.02*s,.93*s,.22,Color("7caa3f"))
    drum(p,.37*s,.16*s,3.4*s,TIMBER,8)
    for i in 8:
        var n := radial(i*2.4+p.z)
        var q := p+(n*(1.0-i*.098)+Vector3.UP*(2.8+i*.33))*s
        beam(p+Vector3.UP*1.76*s,q,.21,.23,TIMBER)
        var c: Color = [Color("518947"),Color("78a64c"),Color("52985e"),Color("8bb84a")][i%4]
        c=c.lerp(Color("43846c"),.29+.28*sin(p.x))
        var r := s*rng.randf_range(.8,1.16)
        drum(q-Vector3.UP*.94*r,.48*r,1.05*r,.72*r,c.darkened(.11),8)
        drum(q-Vector3.UP*.22*r,1.05*r,.94*r,.67*r,c,8)
        drum(q+Vector3.UP*.45*r,.94*r,.43*r,.49*r,c.lightened(.06),8)

func _paving() -> void:
    var mat:=ShaderMaterial.new()
    mat.shader=preload("res://scripts/atlas/courtyard.gdshader")
    var turn:=Places.Guild.BEND
    var bay:=Places.Guild.UNLOAD
    mat.set_shader_parameter("service_yard",Vector4(bay.x,bay.y,turn.x,Places.CROSSINGS[0]))
    mat.set_shader_parameter("rear_wall",Places.Guild.BACK)
    for side: float in [-1,1]:
        var floor_tile:=MeshInstance3D.new()
        var plane:=PlaneMesh.new()
        plane.size=Vector2(145,223)
        plane.material=mat
        floor_tile.mesh=plane
        floor_tile.position=Vector3(22+side*75.5,-.002,5)
        floor_tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(floor_tile)
    for side: float in [-1,1]:
        _box(Vector3(3.9*side,.008,24),Vector3(.31,.04,27),RIM)
        _box(Vector3(4.19*side,.01,24),Vector3(.17,.04,27),Color("8f7161"))
    var o := Vector3(0,.023,8)
    for i in 48:
        var a := radial(i*TAU/48)
        var b := radial((i+1)*TAU/48)
        for ring: Array in [[1.8,3.24,Color("b39b88")],[3.24,3.44,RIM],[3.44,3.57,TIMBER],[3.57,3.88,RIM]]:
            var color: Color = ring[2]
            _quad(o+a*ring[0],o+a*ring[1],o+b*ring[1],o+b*ring[0],color.darkened((i%2)*.06))
        if i%6==0:
            _tri(o+radial((i-.93)*TAU/48)*3.56,o+a*4.42,o+radial((i+.93)*TAU/48)*3.56,RIM)

func _district() -> void:
    var last := Vector3.ZERO
    for i in 49:
        var theta:=lerpf(.13,TAU-.13,i/48.0)
        var p:=Vector3(47*sin(theta),0,5+39*cos(theta))
        if i>0:
            if maxf(last.x,p.x)>19 and minf(last.x,p.x)<25:
                _water_gate(last,p)
            else:
                wall(last,p,4.6)
        if i%3==0: turret(p,1.64,6.15,BLUE,i%6==0)
        last=p
    for s: float in [-1,1]:
        turret(Vector3(s*4.5,0,37.7),1.5,5.7,BLUE,true)
        wall(Vector3(s*4.5,0,37.7),Vector3(s*6.12,0,43.7),3.3)
    var homes:=preload("res://scripts/atlas/homes.gd").new()
    homes.name="Residences"
    add_child(homes)
    for i in 156:
        var n:=radial(i*2.4)
        var dist:=rng.randf_range(1.13,1.71)
        var p:=Vector3(n.x*47*dist,0,5+n.z*39*dist)
        if absf(p.x-22)<4.4 or absf(p.x)<5: continue
        var h:=rng.randf_range(2.6,6.1)
        drum(p,.3,.14,h*.65,TIMBER,6)
        for j in 3:
            drum(p+Vector3.UP*h*(.24+.19*j),h*(.44-.088*j),.16,h*.55,Color("338963").lightened(.075*j),9)
    for i in 21:
        drum(Vector3(-103+10*i,-1,-96-rng.randf_range(0,13)),21,1,rng.randf_range(10,24),Color("79a192"),9)

func _frontages() -> void:
    for id: String in ["forge","herbs","market"]:
        var shop := preload("res://scripts/atlas/shopfronts.gd").new()
        shop.kind=id
        shop.name=id
        shop.position=Places.TOWN[id][1]+Vector3.BACK*3.5
        add_child(shop)

func _canal() -> void:
    var surface:=MeshInstance3D.new()
    var water:=PlaneMesh.new()
    water.size=Vector2(6.24,222)
    var mat:=ShaderMaterial.new()
    mat.shader=preload("res://scripts/atlas/canal.gdshader")
    water.material=mat
    surface.mesh=water
    surface.position=Vector3(22,-.52,4)
    add_child(surface)
    for side: float in [-1,1]:
        for i in range(-44,51):
            var shore:=Vector3(22+side*3.04,0,i)
            _box(shore+Vector3.DOWN*.47,Vector3(.44,1,1.0),Color("948687"))
            if absi(i-6)%20 in [0,1,2,18,19]: continue
            _box(shore+Vector3.UP*.17,Vector3(.58,.31,.98),STONE)
            if i%3==0:
                drum(shore,.21,.19,.99,TIMBER,8)
                drum(shore+Vector3.UP*.94,.23,.2,.16,GOLD,8)
    for z: float in Places.CROSSINGS:
        for i in 17:
            var x:=22+(i-8)*.43
            _box(Vector3(x,-.088,z),Vector3(.418,.23,4.58),Color("b97845") if i%2 else Color("ce9157"))
        for s: float in [-1,1]:
            for i in 5:
                var foot:=Vector3(18.6+i*1.7,0,z+2.14*s)
                _box(foot,Vector3(.21,2.16,.21),DARK)
                _box(foot+Vector3.UP*1.12,Vector3(.31,.15,.31),GOLD)
            for h: float in [.42,.87]:
                _box(Vector3(22,h,z+2.14*s),Vector3(7,.15,.14),TIMBER)

func _water_gate(a: Vector3, b: Vector3) -> void:
    # Follow the curve of the rampart but leave a clear channel under it.
    beam(a+Vector3.UP*3.96,b+Vector3.UP*3.96,1.76,1.28,STONE)
    beam(a+Vector3.UP*4.14,b+Vector3.UP*4.14,2.16,.55,RIM)
    for f: float in [.25,.75]:
        var c:=a.lerp(b,f)+Vector3.UP*4.92
        beam(c-(b-a)*.145,c+(b-a)*.145,1.8,.92,RIM)
    for x: float in [19,25]:
        var t:=(x-a.x)/(b.x-a.x)
        if t>=0 and t<1:
            var foot:=a.lerp(b,t)
            drum(foot+Vector3.DOWN*.8,.94,.72,4.6,STONE,8)
            drum(foot+Vector3.UP*2.85,.83,1.14,.52,RIM,8)
    for end: Vector3 in [a,b]:
        if end.x<19 or end.x>25:
            var edge:=clampf(end.x,19,25)
            var shore:=a.lerp(b,(edge-a.x)/(b.x-a.x))
            beam(end+Vector3.UP*1.69,shore+Vector3.UP*1.69,1.75,3.38,STONE)

func _belfry() -> void:
    var p: Vector3=Places.NEIGHBORHOODS.belfry[1]
    _house(p,8.9,8.3,5.5,3.9,Color("476494"),3)
    for s: float in [-1,1]:
        turret(p+Vector3(s*3.55,0,3.52),1.32,7.6,BLUE,true)
    var hall:=p+Vector3(0,0,3.66)
    _box(hall+Vector3.UP*5.4,Vector3(3.5,10.8,2.4),STONE)
    _roof(hall+Vector3.UP*10.63,3.81,2.82,2.4,BLUE,STONE)
    var face:=hall+Vector3(0,8.64,1.26)
    for i in 16:
        var n:=Vector3(cos(i*PI/8),sin(i*PI/8),0)
        var b:=Vector3(cos((i+1)*PI/8),sin((i+1)*PI/8),0)
        _tri(face,face+n*1.35,face+b*1.35,DARK)
        beam(face+n*1.35,face+b*1.35,.15,.14,GOLD)
        beam(face+n*1.14+Vector3.BACK*.06,face+n*1.25+Vector3.BACK*.06,.09,.07,RIM)
    beam(face+Vector3.BACK*.09,face+Vector3(.61,.51,.09),.1,.14,GOLD)
    beam(face+Vector3.BACK*.09,face+Vector3(-.15,1,.09),.1,.14,RIM)
    var arch:=hall+Vector3(0,2.89,1.41)
    for j in 12:
        var a:=Vector3(cos(j*PI/12),sin(j*PI/12),0)
        var b:=Vector3(cos((j+1)*PI/12),sin((j+1)*PI/12),0)
        _tri(arch,arch+a*1.12,arch+b*1.12,Color("633c2a"))
        beam(arch+a*1.19,arch+b*1.19,.38,.27,RIM if j%2 else Color("bfac96"))
    for y: float in [4.52,6.73,10.35]:
        _box(hall+Vector3.UP*y,Vector3(3.87,.26,2.89),RIM)
    for j in range(-1,2):
        var win:=hall+Vector3(j*.91,5.61,1.27)
        _box(win,Vector3(.66,1.36,.15),TIMBER)
        _box(win+Vector3.BACK*.091,Vector3(.48,1.18,.07),Color("517381"))
        _box(win+Vector3.BACK*.14,Vector3(.062,1.19,.055),DARK)
        for y: float in [-.19,.19]: _box(win+Vector3(0,y,.14),Vector3(.55,.051,.06),DARK)
    _box(hall+Vector3(0,1.69,1.33),Vector3(2.16,2.44,.17),DARK)
    for s: float in [-1,1]:
        _box(hall+Vector3(s*.53,1.72,1.46),Vector3(.98,2.36,.08),Color("ad562b"))
        for h: float in [1.05,2.44]:
            _box(hall+Vector3(s*.62,h,1.53),Vector3(.86,.13,.1),DARK)
        _box(hall+Vector3(s*.24,1.69,1.57),Vector3(.17,.17,.16),GOLD)
        _box(hall+Vector3(s*1.22,1.61,1.41),Vector3(.29,2.73,.43),RIM)
        var tower:=p+Vector3(s*3.55,0,4.9)
        _box(tower+Vector3.UP*5.72,Vector3(1.59,.12,.16),GOLD)
        _box(tower+Vector3.UP*4.4,Vector3(1.13,2.56,.1),BLUE)
        _tri(tower+Vector3(-.57,3.13,.05),tower+Vector3(0,2.45,.05),tower+Vector3(.57,3.13,.05),BLUE)
        _box(tower+Vector3(0,4.47,.08),Vector3(.64,.64,.09),GOLD)
    for i in 3: _box(hall+Vector3(0,.105+i*.2,2.29-.26*i),Vector3(4,.21,1.9-.52*i),RIM)

func _notice(p: Vector3) -> void:
    for side: float in [-1,1]:
        _box(p+Vector3(side*.91,1.05,0),Vector3(.14,2.1,.16),TIMBER)
    _box(p+Vector3(0,1.4,0),Vector3(2.27,1.45,.16),DARK)
    _box(p+Vector3(0,1.4,.12),Vector3(2.03,1.15,.1),Color("965934"))
    _box(p+Vector3(0,2.16,0),Vector3(2.52,.19,.58),TILE)
    for i in 4:
        var q := p+Vector3(-.72+i*.46,1.47-.19*(i%2),.19)
        _box(q,Vector3(.39,.66,.03),CREAM)
        _box(q+Vector3(0,.25,.04),Vector3(.08,.08,.04),TILE)
        for j in 3: _box(q+Vector3(0,.07-.092*j,.031),Vector3(.26,.03,.015),TIMBER)

func _garland(a: Vector3,b: Vector3) -> void:
    for i in 12:
        var u := float(i)/12
        var v := u+1.0/12
        var p := a.lerp(b,u)-Vector3.UP*sin(u*PI)*.66
        var q := a.lerp(b,v)-Vector3.UP*sin(v*PI)*.66
        beam(p,q,.036,.036,DARK)
        _tri(p,p.lerp(q,.52)-Vector3.UP*.51,q,[GOLD,TILE,Color("27a789"),RIM][i%4])

func _lantern(p: Vector3) -> void:
    drum(p,.27,.19,.52,FOUNDATION,8)
    drum(p+Vector3.UP*.48,.10,.068,2.65,DARK,8)
    var head:=p+Vector3.UP*3.13
    drum(head,.20,.29,.57,Color("ffe09f"),6)
    for i in 4:
        var n:=radial(i*PI/2+PI/4)
        beam(head+n*.19,head+n*.29+Vector3.UP*.59,.054,.054,DARK)
    drum(head+Vector3.UP*.57,.41,.08,.29,Color("365069"),8)
    drum(head+Vector3.UP*.85,.084,.02,.17,GOLD,8)
    var s:=1.0 if p.x<0 else -1.0
    var top:=head+Vector3(s*.56,-.27,0)
    _box(top,Vector3(1.19,.081,.09),DARK)
    _tri(top+Vector3(-.41,0,0),top+Vector3(.41,0,0),top+Vector3(0,-1.16,0),Color("b64937") if s>0 else BLUE)
    _box(top+Vector3(0,-.33,.018),Vector3(.24,.19,.037),GOLD)

func _planter(p: Vector3) -> void:
    _box(p+Vector3.UP*.22,Vector3(2,.44,.74),TIMBER)
    _box(p+Vector3.UP*.4,Vector3(2.08,.12,.81),Color("b57a41"))
    for i in 6:
        var q := p+Vector3(-.84+i*.33,.43,.07*sin(i*2))
        drum(q,.28,.16,.23,Color("629038"),7)
        drum(q+Vector3.UP*.2,.12,.13,.16,[Color("ff7550"),GOLD,RIM][i%3],6)

func _fountain(p: Vector3) -> void:
    var water := Color("46c8ce")
    drum(p,2.04,2.04,.16,Color("aa9390"),16)
    drum(p+Vector3.UP*.16,1.76,1.85,.52,STONE,16)
    drum(p+Vector3.UP*.63,1.93,1.93,.17,RIM,16)
    drum(p+Vector3.UP*.81,1.64,1.64,.03,water,16)
    drum(p+Vector3.UP*.83,.47,.27,.64,STONE)
    drum(p+Vector3.UP*1.47,.4,1.02,.42,STONE)
    drum(p+Vector3.UP*1.86,1.06,1.06,.14,RIM)
    drum(p+Vector3.UP*2,.94,.94,.028,water)
    drum(p+Vector3.UP*2,.26,.12,.64,GOLD,8)
    for i in 7:
        var n := radial(i*TAU/7)
        for j in 7:
            var t := j/7.0
            var u := t+1.0/7
            var a := p+n*(.84+t*.61)+Vector3.UP*(2.03+.68*t-1.87*t*t)
            var b := p+n*(.84+u*.61)+Vector3.UP*(2.03+.68*u-1.87*u*u)
            beam(a,b,.073,.073,Color("96eeeb"))
        drum(p+n*1.46+Vector3.UP*.85,.131,.08,.09,RIM,6)
