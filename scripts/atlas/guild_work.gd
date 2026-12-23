extends "res://scripts/atlas/guild_taproom.gd"
## 一楼厨房。炉膛单独出网格，便于和屋顶烟道实测对轴。
const ASHLAR:=Color("ae8972")
const SOOT:=Color("37222b")
const COPPER:=Color("bb6d34")

func furnish() -> void:
    rng.seed=721
    _screens()
    _pantry()
    finish()
    get_child(-1).name="Scullery"
    _chimneypiece()
    finish()
    get_child(-1).name="Fireplace"
    var span:=G.PREP.size.y
    var center:=_at(G.PREP)
    _prep_sideboard(center,span)
    _hanging_ware(_at(G.DISPATCH),G.DISPATCH.size.y)
    finish()
    get_child(-1).name="Kitchen"
    _haze(_at(G.HEARTH)+Vector3(0,1.22,.38),Vector2(1.96,1.61))

func _screens() -> void:
    # 西隔墙顶到二层楼板，柜子和餐具设在回折案上，不挡东侧备餐窗。
    var r:=G.SERVICE_SCREEN
    var c:=_at(r)
    var ceiling:=G.RAIL_LEVEL-.32
    _box(c+Vector3.UP*ceiling*.5,Vector3(r.size.x-.038,ceiling,r.size.y-.04),Color("d7b793"))
    for y: float in [.16,1.19,ceiling-.114]:
        _box(c+Vector3.UP*y,Vector3(r.size.x,.19,r.size.y),EDGING)
    for offset: float in [-1.,0.,1.]:
        var at:=c+Vector3.BACK*offset*(r.size.y*.5-.107)
        _box(at+Vector3.UP*ceiling*.5,Vector3(r.size.x-.016,ceiling,.185),OAK)
        if offset!=0.:
            beam(at+Vector3.UP*(ceiling-1.25),at+Vector3(0,ceiling-.12,-offset*1.14),r.size.x-.005,.16,OAK)
    var r_end:=G.DISPATCH
    var p:=_at(r_end)
    _box(p+Vector3.UP*.508,Vector3(r_end.size.x-.12,1.016,r_end.size.y-.084),OAK)
    _plank(p+Vector3.UP*1.06,Vector3(r_end.size.x,.144,r_end.size.y),HONEY)
    _box(p+Vector3(0,.573,r_end.size.y*.5-.041),Vector3(r_end.size.x-.191,.75,.049),EDGING)
    _box(p+Vector3(0,.573,r_end.size.y*.5-.021),Vector3(r_end.size.x-.26,.679,.036),TEAL)
    _contact(p+Vector3(0,1.132,.69),.23,.22)
    for i in 3:
        drum(p+Vector3(0,1.132+i*.076,.69),.171,.24,.076,CREAM)
    _bottle(p+Vector3(.08,1.132,-.71))

func _pantry() -> void:
    # 四桶生啤在北墙边，右侧进货通道直通吧台。
    var r:=G.LARDER
    var radius:=.46
    for col in 2:
        for row in 2:
            var p:=Vector3(r.position.x+radius+col*(r.size.x-2*radius),0,
                r.position.y+radius+row*(r.size.y-2*radius))
            var h:=1.13+.11*col-.084*row
            var timber:=wood(OAK.lightened(.058*(col+row)),Vector3.AXIS_Y)
            drum(p,.374,.45,h*.48,timber,12)
            drum(p+Vector3.UP*h*.48,.45,.374,h*.52,timber,12)
            drum(p+Vector3.UP*h,.335,.335,.022,HONEY,12)
            for t: float in [.06,.48,.91]:
                var band:=.454-.131*absf(t-.48)
                drum(p+Vector3.UP*(h*t-.037),band,band,.081,EDGING,12)
            var bung:=p+Vector3(.14,h+.022,.056)
            drum(bung,.057,.052,.046,COPPER,8)

func _chimneypiece() -> void:
    var p:=_at(G.HEARTH)
    var w:=G.HEARTH.size.x
    var d:=G.HEARTH.size.y
    # 灰缝、炉口与拱石。炉口略抬高，让大厅视角可以越过柜面看见火光。
    _box(p+Vector3.UP*.28,Vector3(w-.09,.56,d-.08),Color("775154"))
    _box(p+Vector3.UP*.55,Vector3(w,.14,d),ASHLAR)
    _box(p+Vector3(0,1.52,-.41),Vector3(w-.21,1.89,.24),SOOT)
    for s: float in [-1.,1.]:
        for j in 3:
            _box(p+Vector3(s*(w*.5-.23),.76+j*.31,0),Vector3(.39,.298,d-.034),ASHLAR.darkened(.09*((j+1)%2)))
        _box(p+Vector3(s*(w*.5-.23),1.56,0),Vector3(.46,.13,d),STONE)
    var center:=p+Vector3.UP*1.606
    # 楔形拱石背后封实两肩，避免从斜角透出炉后墙面。
    var radius:=w*.5-.02
    var surround:=center+Vector3.BACK*(d*.5-.115)
    var high:=surround+Vector3.UP*.82
    _box(p+Vector3.UP*2.285,Vector3(radius*2.-.045,.25,d-.28),SOOT)
    for side: float in [-1.,1.]:
        _box(p+Vector3(side*(radius-.065),1.998,-.031),Vector3(.13,.793,d-.168),ASHLAR)
    for j in 9:
        var a:=Vector3(cos(j*PI/9.),sin(j*PI/9.)*.73,0)
        var b:=Vector3(cos((j+1)*PI/9.),sin((j+1)*PI/9.)*.73,0)
        var front:=center+Vector3.BACK*(d*.5-(.026 if j==4 else .075))
        var r:=.51 if j==4 else .554
        _quad(surround+a*radius,high+Vector3.RIGHT*a.x*radius,high+Vector3.RIGHT*b.x*radius,surround+b*radius,Color("986951"))
        _quad(front+a*r,front+a*radius,front+b*radius,front+b*r,STONE if j==4 else ASHLAR.lightened(.125*(j%2)))
        _quad(front+a*radius,surround+a*radius,surround+b*radius,front+b*radius,ASHLAR)
        _quad(front+b*r,center+b*r,center+a*r,front+a*r,Color("a75a35"))
    _box(p+Vector3.UP*2.47,Vector3(w,.16,d),ASHLAR)
    _box(p+Vector3.UP*2.58,Vector3(w-.16,.082,d-.02),STONE)
    # 烟罩向上收至屋顶烟道的实际截面。
    var flue:=G.FLUE.size
    var cap:=_at(G.FLUE)+Vector3.UP*3.66
    var bottom:=p+Vector3.UP*2.62
    var lower:=Vector3((w-.34)*.5,0,(d-.065)*.5)
    var upper:=Vector3(flue.x*.5,0,flue.y*.5)
    var flip:=Vector3(-1,1,1)
    _quad(bottom+lower*flip,bottom+lower,cap+upper,cap+upper*flip,Color("cb9262"))
    for s: float in [-1.,1.]:
        var side:=Vector3(s,1,1)
        var far:=Vector3(s,1,-1)
        _quad(bottom+lower*side,bottom+lower*far,cap+upper*far,cap+upper*side,Color("996547"))
    var length:=G.RAIL_LEVEL-cap.y
    _box(cap+Vector3.UP*length*.5,Vector3(flue.x,length,flue.y),Color("884b3b"))
    _box(cap+Vector3.DOWN*.048,Vector3(flue.x-.009,.096,flue.y-.011),ASHLAR)
    # 木柴与前后错开的火舌，保证斜俯视角有体积。
    for s: float in [-1.,1.]:
        beam(p+Vector3(-.63,.733+s*.047,.162),p+Vector3(.63,.733-s*.047,.162),.15,.14,Color("6c3023"))
    for i in 5:
        var base:=p+Vector3((i-2)*.18,.73,.114+(.032 if i%2 else 0.))
        var height:=.59+.28*sin(i*2.7)+(.47 if i==2 else 0.)
        var waist:=base+Vector3(.06,.28*height,0)
        var tip:=base+Vector3(.11*sin(i*2.1),height,0)
        for j in 6:
            var a:=radial(j*TAU/6.)*Vector3(.172,0,.114)
            var b:=radial((j+1)*TAU/6.)*Vector3(.172,0,.114)
            _quad(base+a*.6,base+b*.6,waist+b,waist+a,LAMP)
            _tri(waist+a,waist+b,tip,Color("ff8522"))
        _tri(base+Vector3(-.09,0,.127),base+Vector3(.119,0,.127),
            waist+Vector3(0,height*.38,.127),Color("ffed79"))
    _box(p+Vector3(0,.719,.318),Vector3(1.08,.057,.044),EDGING)
    for i in 5:
        var post:=p+Vector3((i-2)*.23,.617,.315)
        drum(post,.029,.029,.315,EDGING,6)
        drum(post+Vector3.UP*.312,.045,.019,.065,COPPER,6)

func _prep_sideboard(c: Vector3, span: float) -> void:
    _box(c+Vector3.UP*.517,Vector3(G.PREP.size.x-.12,1.034,span-.1),EDGING)
    _plank(c+Vector3.UP*1.072,Vector3(G.PREP.size.x,.123,span),HONEY)
    var plank:=(span-.18)/3.
    for i in 3:
        var front:=c+Vector3(-G.PREP.size.x*.5+.073,.522,plank*(i-1))
        _box(front,Vector3(.054,.807,plank-.039),wood(OAK,Vector3.AXIS_Y))
        _box(front+Vector3.LEFT*.035,Vector3(.028,.643,plank-.164),Color("66382e"))
        _box(front+Vector3(-.034,.228,0),Vector3(.072,.067,.15),COPPER)
    var surface:=c+Vector3.UP*1.1335
    var bread:=surface+Vector3(-.014,0,-.704)
    _contact(bread,.392,.52)
    _box(bread+Vector3.UP*.034,Vector3(.592,.068,.768),CREAM)
    _round(bread+Vector3.UP*.203,Vector3(.207,.146,.321),Color("c97328"))
    for i in [-1,0,1]:
        var nick:=bread+Vector3(0,.332,.128*i)
        beam(nick+Vector3(.091,0,.037),nick+Vector3(-.091,0,-.037),.032,.023,CREAM)
    var bowl:=surface+Vector3(0,0,.047)
    _contact(bowl,.228,.219)
    drum(bowl,.179,.317,.238,TEAL)
    drum(bowl+Vector3.UP*.238,.33,.328,.047,STONE)
    for i in 5:
        var fruit:=bowl+Vector3.UP*.299+radial(i*TAU/5.)*.173
        _round(fruit,Vector3(.106,.096,.106),Color("83a342") if i%2 else Color("b43222"))
        drum(fruit+Vector3.UP*.084,.018,.01,.053,Color("66492a"),5)
    _round(bowl+Vector3.UP*.393,Vector3(.129,.118,.127),Color("e3a22a"))
    var pot:=surface+Vector3(.024,0,.779)
    _contact(pot,.204,.195)
    drum(pot,.164,.24,.311,Color("a45536"))
    drum(pot+Vector3.UP*.311,.24,.155,.151,Color("b96936"))
    drum(pot+Vector3.UP*.462,.176,.172,.055,CREAM)
    for s: float in [-1.,1.]:
        var tip:=pot+Vector3(.072*s,.765,.176*s)
        beam(pot+Vector3.UP*.496,tip,.041,.046,TIMBER)
        _round(tip,Vector3(.056,.119,.077),HONEY)

func _hanging_ware(c: Vector3, span: float) -> void:
    var shelf:=c+Vector3(-.08,2.775,0)
    _box(shelf,Vector3(.55,.102,span),OAK)
    _box(shelf+Vector3.RIGHT*.257,Vector3(.055,.078,span),HONEY)
    for edge: float in [-1.,1.]:
        var bracket:=shelf+Vector3(-.218,-.052,edge*(span*.5-.094))
        beam(bracket+Vector3.DOWN*.47,bracket+Vector3.RIGHT*.418,.091,.091,EDGING)
        _box(bracket+Vector3.DOWN*.795,Vector3(.133,1.59,.11),EDGING)
    for dz: float in [-.946,-.636,.707]:
        _bottle(shelf+Vector3(-.046,.051,dz))
    var jars:=shelf+Vector3(-.012,.051,.072)
    for i in 4:
        drum(jars+Vector3.UP*(i*.074),.169,.212,.069,STONE if i%2 else TEAL)
    var pole:=shelf+Vector3(.203,-.161,0)
    _box(pole,Vector3(.049,.046,span-.26),SOOT)
    for dz: float in [-.886,.886]:
        _box(pole+Vector3(0,.079,dz),Vector3(.045,.158,.057),SOOT)
    # 锅底朝向吧台，用长短柄和铜铁色区分尺寸。
    _pan(pole+Vector3.FORWARD*.626,.298,COPPER)
    _pan(pole+Vector3.BACK*.011,.217,Color("61727a"))
    var hook:=pole+Vector3.BACK*.529
    beam(hook,hook+Vector3.DOWN*.504,.042,.041,EDGING)
    _round(hook+Vector3.DOWN*.544,Vector3(.109,.139,.129),Color("b29a72"))

func _pan(hook: Vector3, radius: float, metal: Color) -> void:
    var center:=hook+Vector3.DOWN*(.301+radius)
    beam(hook,center+Vector3.UP*(radius-.036),.075,.052,EDGING)
    var start:=verts.size()
    drum(Vector3.ZERO,radius,radius*.83,.11,metal,14)
    drum(Vector3.UP*.108,radius*.733,radius*.721,.015,metal.lightened(.16),14)
    for i in range(start,verts.size()):
        verts[i]=center+verts[i].rotated(Vector3.BACK,PI*.5)
        norms[i]=norms[i].rotated(Vector3.BACK,PI*.5)
