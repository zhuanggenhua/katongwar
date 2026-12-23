extends "res://scripts/atlas/guild_taproom.gd"
## 酒水台。东侧保留送餐通道，西端与回折案衔接。
const GREEN:=Color("205858")
const WALNUT:=Color("613438")
const AMBER:=Color("eea746")
const TOP:=1.132

func furnish() -> void:
    var center:=_at(G.BAR)
    _counter(center)
    finish()
    get_child(-1).name="Counter"
    rng.seed=198
    var top:=center+Vector3.UP*TOP
    _mug(top+Vector3(-1.33,0,.155))
    _bottle(top+Vector3(-1.69,0,-.261))
    _bottle(top+Vector3(-1.97,0,-.163),Color("2d6b58"))
    var tray:=top+Vector3(.41,0,-.03)
    _contact(tray,.40,.359)
    drum(tray,.304,.332,.051,EDGING)
    drum(tray+Vector3.UP*.051,.287,.287,.013,AMBER)
    _mug(tray+Vector3(-.042,.064,.036))
    var tap:=top+Vector3(1.596,0,-.064)
    _contact(tap,.41,.36)
    _draught(tap+Vector3.UP*.358)
    finish()
    get_child(-1).name="TapAndTray"

func _counter(p: Vector3) -> void:
    var w:=G.BAR.size.x
    var d:=G.BAR.size.y
    _box(p+Vector3(0,.51,-.062),Vector3(w-.09,1.02,d-.227),WALNUT)
    for i in 3:
        _plank(p+Vector3(0,TOP-.072,(i-1)*d/3.),Vector3(w,.144,d/3.-.002),HONEY.darkened(.036*i))
    _box(p+Vector3.UP*.12,Vector3(w,.12,d),wood(EDGING,Vector3.AXIS_X))
    var face:=p+Vector3.BACK*(d*.5-.168)
    var pitch:=(w*.5-.706)/5.
    for side: float in [-1.,1.]:
        for j in 5:
            var offset:=side*(.49+pitch*(.5+j))
            _box(face+Vector3(offset,.574,0),Vector3(pitch-.012,.751,.06),wood(OAK.lightened(.044*(j%3)),Vector3.AXIS_Y))
        var cap:=face+Vector3(side*(w*.5-.106),.574,0)
        _box(cap,Vector3(.13,.815,.066),EDGING)
        for y: float in [-.332,.332]:
            _box(cap+Vector3(0,y,.036),Vector3(.139,.071,.022),AMBER)
    for y: float in [.218,.951]:
        _box(face+Vector3.UP*y,Vector3(w-.06,.046,.08),AMBER)
    # 醒目的泡沫酒杯徽章替代重复的受理柜台纹样。
    var crest:=face+Vector3(0,.59,.03)
    _box(crest,Vector3(.94,.79,.055),AMBER)
    _box(crest+Vector3.BACK*.03,Vector3(.875,.731,.036),GREEN)
    var mug:=crest+Vector3(-.061,-.043,.066)
    _box(mug,Vector3(.366,.361,.043),GOLD)
    _box(mug+Vector3.UP*.182,Vector3(.418,.081,.052),RIM)
    for j in 3:
        _round(mug+Vector3((j-1)*.122,.233+.042*(j%2),.017),Vector3(.09,.066,.038),RIM)
        _box(mug+Vector3((j-1)*.109,0,.027),Vector3(.029,.263,.014),HONEY)
    for sign_y: float in [-1.,1.]:
        _box(mug+Vector3(.247,.098*sign_y,0),Vector3(.145,.055,.04),GOLD)
    _box(mug+Vector3(.316,0,0),Vector3(.05,.248,.04),GOLD)

func _draught(c: Vector3) -> void:
    for side: float in [-1.,1.]:
        var foot:=c+Vector3(side*.203,-.277,0)
        _box(foot,Vector3(.108,.162,.55),DARK)
    var start:=verts.size()
    for side: float in [-1.,1.]:
        drum(Vector3.ZERO,.301,.264,side*.255,OAK)
        drum(Vector3.UP*(side*.166),.299,.288,side*.053,EDGING)
        drum(Vector3.UP*(side*.255),.243,.243,side*.02,HONEY)
    for i in range(start,verts.size()):
        verts[i]=c+verts[i].rotated(Vector3.RIGHT,PI*.5)
        norms[i]=norms[i].rotated(Vector3.RIGHT,PI*.5)
    var tap:=c+Vector3(0,-.074,.274)
    _box(tap+Vector3.BACK*.058,Vector3(.066,.065,.135),AMBER)
    drum(tap+Vector3(0,-.088,.114),.044,.045,.22,GOLD,8)
    _box(tap+Vector3(0,.129,.114),Vector3(.158,.049,.044),EDGING)

