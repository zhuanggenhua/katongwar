extends "res://scripts/atlas/guild_carpentry.gd"
## 餐区和楼梯旁等候席。
# 使用物件自身位置投影接触阴影，移动酒具时阴影跟随。
var table_items:=PackedVector4Array()

func _contact(q: Vector3, rx: float, rz: float) -> void:
    # 只投到桌面与台面，略过高架及端起的杯盘。
    if q.y<1.05 or q.y>1.15:
        return
    table_items.append(Vector4(q.x,q.z,1./rx,1./rz))

func furnish() -> void:
    rng.seed=263
    _taproom()
    finish()
    get_child(-1).name="WaitingBench"
    _banquet(_trestle(G.DINING, HONEY))
    finish()
    get_child(-1).name="Dinner"
    _mess(_trestle(G.COMMON, Color("995533")))
    finish()
    get_child(-1).name="Supper"

func _bottle(q: Vector3, tint:=Color.TRANSPARENT) -> void:
    _contact(q,.164,.157)
    var glass: Color=[Color("347561"),Color("a03936"),Color("25698c"),Color("b25829")][rng.randi()%4]
    if tint.a>0.:
        glass=tint
    drum(q,.123,.117,.39,glass,8)
    drum(q+Vector3.UP*.38,.115,.052,.104,glass,8)
    drum(q+Vector3.UP*.47,.054,.05,.16,glass,8)
    drum(q+Vector3.UP*.614,.061,.061,.036,glass.lightened(.12),8)
    drum(q+Vector3.UP*.65,.038,.043,.037,HONEY,8)
    drum(q+Vector3.UP*.09,.127,.127,.18,CREAM,8)
    drum(q+Vector3.UP*.112,.129,.129,.018,glass,8)

func _mug(q: Vector3) -> void:
    _contact(q,.202,.185)
    var tin:=Color("9ab0ba")
    drum(q,.153,.14,.37,tin,9)
    drum(q,.163,.163,.047,EDGING,9)
    drum(q+Vector3.UP*.325,.155,.162,.063,RIM,9)
    for j in 3:
        _round(q+Vector3((j-1)*.082,.397,sin(j*4)*.064),Vector3(.099,.062,.091),RIM)
    var handle:=tin.darkened(.13)
    for h: float in [.112,.289]:
        _box(q+Vector3(.192,h,0),Vector3(.112,.046,.054),handle)
    _box(q+Vector3(.246,.2,0),Vector3(.045,.213,.054),handle)
    drum(q+Vector3.UP*.049,.154,.155,.017,GOLD,9)

func _round(c: Vector3,r: Vector3,dye: Color) -> void:
    for row in 5:
        var a:=PI*(row*.2-.5)
        var b:=a+PI*.2
        for i in 9:
            var u:=radial(i*TAU/9.)
            var v:=radial((i+1)*TAU/9.)
            _quad(c+r*(u*cos(a)+Vector3.UP*sin(a)),c+r*(v*cos(a)+Vector3.UP*sin(a)),
                c+r*(v*cos(b)+Vector3.UP*sin(b)),c+r*(u*cos(b)+Vector3.UP*sin(b)),dye)

# 长凳和桌边留出相同端距，保证东侧走道和四角都在占地外。
func _trestle(bounds: Rect2, timber: Color) -> Vector3:
    var p:=_at(bounds)
    var width:=bounds.size.x
    var seat_z:=bounds.size.y*.5-.205
    var leg_x:=width*.5-.49
    var plank:=1.12/4.
    for i in 4:
        _plank(p+Vector3(0,.98,(i-1.5)*plank),Vector3(width,.16,plank-.009),timber.lightened((i%3)*.029))
    for side: float in [-1.,1.]:
        var seat:=p+Vector3.BACK*seat_z*side
        _plank(seat+Vector3.UP*(G.BENCH_HEIGHT-.072),Vector3(width-.26,.144,.41),timber)
        for sign_x: float in [-1.,1.]:
            var foot:=seat+Vector3.RIGHT*leg_x*sign_x
            var h:=G.BENCH_HEIGHT-.144
            _box(foot+Vector3.UP*h*.5,Vector3(.16,h,.342),wood(EDGING,Vector3.AXIS_Y))
            drum(foot+Vector3.UP*G.BENCH_HEIGHT,.026,.026,.008,GOLD,6)
        var end:=p+Vector3.RIGHT*leg_x*side
        _box(end+Vector3.UP*.096,Vector3(.26,.192,.93),EDGING)
        _box(end+Vector3.UP*.518,Vector3(.206,.66,.57),wood(OAK,Vector3.AXIS_Y))
        _box(end+Vector3.UP*.83,Vector3(.252,.14,.98),EDGING)
        for sign_z: float in [-1.,1.]:
            beam(end+Vector3(0,.39,.14*sign_z),end+Vector3(0,.81,.46*sign_z),.12,.086,timber)
    _box(p+Vector3.UP*.363,Vector3(leg_x*2.+.54,.14,.177),wood(EDGING,Vector3.AXIS_X))
    return p+Vector3.UP*1.06

func _banquet(table: Vector3) -> void:
    var roast:=table+Vector3(-.28,0,-.004)
    _contact(roast,.55,.52)
    drum(roast,.417,.529,.102,Color("65909a"),16)
    drum(roast+Vector3.UP*.1,.5,.5,.023,RIM,16)
    for j in 7:
        var q:=roast+Vector3.UP*.16+radial(j*.9)*.366
        _round(q,Vector3(.123,.098,.123),Color("bf3c22") if j%3==0 else Color("61903a"))
    _round(roast+Vector3.UP*.31,Vector3(.367,.238,.292),Color("ae4315"))
    for j in 3:
        var at:=roast+Vector3((j-1)*.127,.521,0)
        beam(at+Vector3(-.043,0,-.095),at+Vector3(.044,0,.095),.035,.033,Color("732210"))
    var bone:=roast+Vector3(.46,.56,.03)
    beam(roast+Vector3(.15,.34,.03),bone,.084,.088,RIM)
    for s: float in [-1,1]: _round(bone+Vector3(.035*s,-.035*s,0),Vector3.ONE*.071,RIM)
    var bowl:=table+Vector3(1.06,0,.096)
    _contact(bowl,.331,.313)
    drum(bowl,.198,.353,.26,Color("376275"))
    drum(bowl+Vector3.UP*.25,.37,.359,.05,RIM)
    drum(bowl+Vector3.UP*.294,.317,.317,.013,Color("ed8a24"))
    for j in 4:
        drum(bowl+Vector3.UP*.305+radial(j*1.62)*.17,.064,.049,.033,Color("618738"),7)
    beam(bowl+Vector3.UP*.27,bowl+Vector3(.43,.49,.1),.044,.042,DARK)
    var bread:=table+Vector3(-1.241,0,.156)
    _contact(bread,.435,.38)
    drum(bread,.33,.367,.042,Color("c9b5a3"))
    _round(bread+Vector3.UP*.132,Vector3(.31,.118,.204),Color("ce701b"))
    for i in [-1,0,1]:
        var nick:=bread+Vector3(i*.116,.232,0)
        beam(nick+Vector3(-.04,0,-.078),nick+Vector3(.04,0,.078),.036,.018,CREAM)
    _mug(table+Vector3(-1.78,0,-.34))
    _mug(table+Vector3(.39,0,-.37))
    _mug(table+Vector3(-1.89,0,.32))
    _bottle(table+Vector3(1.81,0,-.18))
    _haze(bowl+Vector3.UP*.75,Vector2(.56,.98),true)

func _haze(at: Vector3,size: Vector2,steam:=false) -> void:
    var mesh:=QuadMesh.new()
    mesh.size=size
    var mat:=ShaderMaterial.new()
    mat.shader=preload("res://scripts/atlas/guild_air.gdshader")
    mat.set_shader_parameter("steam",steam)
    mat.render_priority=48
    mesh.material=mat
    var sprite:=MeshInstance3D.new()
    sprite.mesh=mesh
    sprite.position=at
    sprite.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(sprite)

func _taproom() -> void:
    var sockets:=G.wall_lights()
    for i in sockets.size():
        _haze(sockets[i]+Vector3.BACK*.15,Vector2(2.17,2.17))
        get_child(-1).name="Glow%d"%i
    _waiting_bench()

func _waiting_bench() -> void:
    var p:=_at(G.WAITING)
    var width:=G.WAITING.size.x
    var depth:=G.WAITING.size.y
    var back:=-depth*.5+.045
    _box(p+Vector3(0,.902,back),Vector3(width-.18,.91,.09),EDGING)
    _box(p+Vector3(0,1.35,back),Vector3(width,.083,.09),HONEY)
    _box(p+Vector3(0,.966,back+.064),Vector3(width-.42,.61,.052),TEAL)
    _box(p+Vector3(0,G.BENCH_HEIGHT-.18,.045),Vector3(width-.14,.116,depth-.09),OAK)
    var w:=(width-.34)/3.
    for i in 3:
        _box(p+Vector3((i-1)*w,G.BENCH_HEIGHT-.065,.05),Vector3(w-.027,.13,depth-.11),TEAL.lightened(.10))
    for side: float in [-1.,1.]:
        var end:=p+Vector3.RIGHT*(width*.5-.105)*side
        for dz: float in [-1.,1.]:
            _box(end+Vector3(0,.46,dz*(depth*.5-.071)),Vector3(.138,.92,.132),EDGING)
        _box(end+Vector3.UP*.93,Vector3(.186,.103,depth),HONEY)
        drum(end+Vector3(0,.979,depth*.5-.094),.086,.056,.128,GOLD,8)
    # 挎包靠在等候席一端，避开来访者。
    var bag:=p+Vector3(.972,G.BENCH_HEIGHT,.006)
    _box(bag+Vector3.UP*.269,Vector3(.66,.538,.302),OAK)
    _box(bag+Vector3(0,.426,.056),Vector3(.675,.265,.281),HONEY)
    _box(bag+Vector3(0,.329,.182),Vector3(.112,.375,.053),EDGING)
    _box(bag+Vector3(0,.277,.209),Vector3(.167,.108,.051),GOLD)
    for side: float in [-1.,1.]:
        beam(bag+Vector3(.188*side,.535,0),bag+Vector3.UP*.723,.062,.084,EDGING)

func _mess(p: Vector3) -> void:
    # 近门一桌只留一份便餐，青色窄桌旗与另一桌的烤肉拼盘做区分。
    _box(p+Vector3.UP*.009,Vector3(1.77,.018,1.138),TEAL)
    for side: float in [-1.,1.]:
        _box(p+Vector3(0,-.123,.57*side),Vector3(1.77,.278,.02),TEAL)
        _box(p+Vector3(0,-.222,.57*side),Vector3(1.77,.028,.025),CREAM)
        _box(p+Vector3(.802*side,.02,0),Vector3(.025,.009,1.14),CREAM)
    var cloth:=p+Vector3.UP*.018
    var dish:=cloth+Vector3(.29,0,.035)
    _contact(dish,.51,.50)
    drum(dish,.42,.48,.084,RIM,14)
    drum(dish+Vector3.UP*.087,.38,.38,.028,Color("c57532"),14)
    _round(dish+Vector3(-.11,.15,.04),Vector3(.18,.08,.095),Color("ffcb64"))
    var roll:=cloth+Vector3(-.526,0,-.17)
    _contact(roll,.298,.251)
    _round(roll+Vector3.UP*.138,Vector3(.264,.151,.23),HONEY)
    _mug(p+Vector3(-1.32,0,.18))
    _bottle(p+Vector3(1.11,0,-.21))
