extends "res://scripts/atlas/guild_carpentry.gd"
## 二楼按桌、椅、柜的实际通行占地布置；房间分隔和楼层切换由公会建筑负责。
const WALNUT := Color("693737")
const INK := Color("163442")
const CLOTH := Color("226081")
const LINEN := Color("e4c9a5")

func furnish() -> void:
    rng.seed=178
    var fittings: Dictionary=G.UPPER_FURNITURE
    _office(fittings.chief_desk,fittings.chair)
    _library(fittings.books,3)
    _conference(fittings.map_table)
    _map_rack(fittings.map_rack)
    _treasury(fittings.cashbox,fittings.accounts,fittings.safe)
    _registry(fittings.writing,fittings.ledger)
    _library(fittings.files,4)
    for pane: Vector2 in G.REAR_HIGH:
        if G.UPPER_ROOMS[0].has_point(Vector2(pane.x,G.BACK+.5)):
            _drapes(pane,CLOTH)
        elif G.UPPER_ROOMS[1].has_point(Vector2(pane.x,G.BACK+.5)):
            _drapes(pane,TEAL)
    finish()

func _drapes(pane: Vector2,cloth: Color) -> void:
    var p:=Vector3(pane.x,0,G.BACK+.366)
    var half:=pane.y*.5
    _box(p+Vector3.UP*3.02,Vector3(pane.y+.48,.073,.078),HONEY)
    # 打褶的两片帘子在腰间束紧，让出窗心和坐姿轮廓。
    for side: float in [-1.,1.]:
        var tie:=p+Vector3((half+.02)*side,1.57,.037)
        var top:=Vector3.ZERO
        var waist:=Vector3.ZERO
        var bottom:=Vector3.ZERO
        for i in 9:
            var t:=i/8.-.5
            var pleat:=.035 if i%2 else 0.
            var gather:=tie+Vector3(t*.24,0,pleat)
            var header:=p+Vector3((half-.09)*side+.49*t,3.,pleat)
            var hem:=p+Vector3((half+.04)*side+.30*t,.69+pleat,.045+pleat)
            if i>0:
                var tone:=cloth.lightened(.105*(i%2))
                _quad(waist,gather,header,top,tone)
                _quad(bottom,hem,gather,waist,tone)
                beam(bottom,hem,.021,.036,HONEY)
            top=header
            waist=gather
            bottom=hem
        _box(tie+Vector3.BACK*.021,Vector3(.29,.079,.137),GOLD)
        drum(tie+Vector3(-side*.08,-.214,.051),.063,.022,.19,HONEY,6)

func _chair(rect: Rect2, shade: Color, facing:=1.) -> void:
    var p:=_at(rect)
    for dx: float in [-.22,.22]:
        for dz: float in [-.204,.204]:
            _box(p+Vector3(dx,.245,dz),Vector3(.074,.49,.074),WALNUT)
    _box(p+Vector3.UP*.48,Vector3(rect.size.x,.11,rect.size.y),OAK)
    _box(p+Vector3.UP*(G.BENCH_HEIGHT-.05),Vector3(rect.size.x-.025,.10,rect.size.y-.025),shade)
    var back:=p+Vector3(0,.886,-facing*(rect.size.y*.5-.04))
    _box(back,Vector3(.56,.72,.08),EDGING)
    _box(back+Vector3(0,.018,.047*facing),Vector3(.51,.60,.052),shade)
    for side: float in [-1.,1.]:
        var corner:=back+Vector3(.262*side,.31,0)
        beam(corner,back+Vector3.UP*.447,.105,.088,HONEY)
        drum(corner,.052,.034,.117,GOLD,6)

func _desk(rect: Rect2) -> void:
    var width:=rect.size.x
    var depth:=rect.size.y
    var p:=_at(rect)
    var top:=p+Vector3.UP*.98
    _box(top,Vector3(width,.14,depth),OAK)
    _box(top-Vector3.UP*.10,Vector3(width-.05,.067,depth-.04),HONEY)
    _box(top-Vector3.UP*.193,Vector3(width-.16,.14,depth-.16),EDGING)
    for dx: float in [-1.,1.]:
        for dz: float in [-1.,1.]:
            var foot:=p+Vector3((width*.5-.21)*dx,0,(depth*.5-.18)*dz)
            drum(foot,.11,.075,.77,WALNUT,8)
            drum(foot+Vector3.UP*.60,.09,.116,.09,HONEY,8)

func _book(base: Vector3,cover: Color) -> void:
    _box(base+Vector3.UP*.075,Vector3(.404,.127,.484),STONE)
    for h: float in [.013,.137]:
        _box(base+Vector3.UP*h,Vector3(.44,.026,.51),cover)
    _box(base+Vector3(-.206,.075,0),Vector3(.046,.146,.511),cover)
    _box(base+Vector3(.035,.153,0),Vector3(.143,.015,.169),HONEY)

func _office(rect: Rect2,seat: Rect2) -> void:
    var desk:=_at(rect)
    _rug(desk+Vector3.BACK*.26,3.13,3.69,CRIMSON)
    _chair(seat,CRIMSON)
    _desk(rect)
    _box(desk+Vector3(0,.54,.28),Vector3(rect.size.x-.35,.73,.115),WALNUT)
    _box(desk+Vector3(0,.54,.355),Vector3(rect.size.x-.52,.53,.05),TEAL)
    _box(desk+Vector3(0,.54,.40),Vector3(rect.size.x-.66,.39,.048),INK)
    var paper:=desk+Vector3.UP*1.065
    _box(paper,Vector3(.65,.03,.72),RIM)
    for i in 4:
        _box(paper+Vector3(-.04,.02,-.275+i*.10),Vector3(.51-i*.038,.01,.032),WALNUT)
    drum(paper+Vector3(.18,.017,.26),.103,.098,.035,CRIMSON,9)
    _book(desk+Vector3(.747,1.05,.09),TEAL)
    _book(desk+Vector3(.682,1.20,.055),WALNUT)
    var pot:=desk+Vector3(-.645,1.05,-.08)
    drum(pot,.122,.091,.172,INK,8)
    drum(pot+Vector3.UP*.165,.107,.105,.036,GOLD,8)
    var tip:=pot+Vector3(-.356,.73,0)
    beam(pot+Vector3.UP*.18,tip,.026,.026,HONEY)
    for dx: float in [-.1,.1]:
        _tri(pot+Vector3(-.122,.37,0),pot+Vector3(-.26+dx,.594,0),tip,RIM)

func _conference(rect: Rect2) -> void:
    var p:=_at(rect)
    _rug(p,rect.size.x+.71,rect.size.y+1.74,TEAL)
    _desk(rect)
    for seat: Rect2 in G.MEETING_CHAIRS:
        var north:=seat.get_center().y<rect.get_center().y
        _chair(seat,CLOTH if north else TEAL,1. if north else -1.)
    # 地图上的河道、城标与行军标记，不另占走道。
    var paper:=p+Vector3.UP*1.064
    _box(paper,Vector3(2.64,.028,.80),STONE)
    for side: float in [-1.,1.]:
        var edge:=paper+Vector3(1.32*side,.055,0)
        beam(edge-Vector3.BACK*.44,edge+Vector3.BACK*.44,.091,.097,RIM)
    var river: Array[Vector2]=[Vector2(-1.28,-.28),Vector2(-.41,.06),Vector2(.13,-.14),Vector2(.68,.22),Vector2(1.25,.30)]
    for i in range(1,river.size()):
        var a:=river[i-1]
        var b:=river[i]
        beam(paper+Vector3(a.x,.022,a.y),paper+Vector3(b.x,.022,b.y),.07,.01,BLUE)
    for point: Vector2 in [Vector2(-.76,.19),Vector2(-.26,.22),Vector2(.67,-.22)]:
        var pin:=paper+Vector3(point.x,.014,point.y)
        drum(pin,.098,.058,.144,CRIMSON if point.y<0 else TEAL,6)
        drum(pin+Vector3.UP*.144,.052,.03,.07,GOLD,6)
    var fort:=paper+Vector3(.28,.072,.18)
    _box(fort,Vector3(.218,.112,.169),WALNUT)
    for s: float in [-1.,1.]:
        drum(fort+Vector3(s*.098,-.053,0),.063,.061,.19,HONEY,6)

func _map_rack(rect: Rect2) -> void:
    var p:=_at(rect)
    _box(p+Vector3.UP*.23,Vector3(rect.size.x,.46,rect.size.y),WALNUT)
    for sign_z: float in [-1.,1.]:
        var post:=p+Vector3(0,.76,sign_z*(rect.size.y*.5-.06))
        _box(post,Vector3(rect.size.x-.02,1.52,.12),OAK)
        _box(post+Vector3.UP*.62,Vector3(rect.size.x,.09,.13),HONEY)
    for i in 8:
        var scroll:=p+Vector3(-.055*(i%2),.46,(i-3.5)*.29)
        var h:=.93+.195*((i*3)%4)
        drum(scroll,.11,.104,h,LINEN if i%3 else RIM,8)
        drum(scroll+Vector3.UP*(h-.24),.115,.115,.081,CRIMSON if i%2 else TEAL,8)
        drum(scroll+Vector3.UP*h,.057,.057,.012,WALNUT,8)
    _box(p+Vector3(-.205,1.04,0),Vector3(.076,.125,rect.size.y),EDGING)

func _treasury(chest: Rect2,accounts: Rect2,safe: Rect2) -> void:
    var p:=_at(chest)
    var span:=chest.size
    _box(p+Vector3.UP*.333,Vector3(span.x,.666,span.y),OAK)
    for i in 4:
        var depth:=span.y-.18*i
        _box(p+Vector3.UP*(.68+.064*i),Vector3(span.x-.057,.073,depth),HONEY.darkened(.04*i))
    for side: float in [-1.,1.]:
        _box(p+Vector3(side*.282,.42,0),Vector3(.10,.84,span.y+.02),INK)
    _box(p+Vector3(0,.61,span.y*.5),Vector3(.21,.28,.053),GOLD)
    _box(p+Vector3(0,.61,span.y*.5+.03),Vector3(.052,.12,.02),INK)
    _desk(accounts)
    var desk:=_at(accounts)+Vector3.UP*1.05
    _book(desk+Vector3.RIGHT*.31,INK)
    for i in 3:
        var stack:=desk+Vector3(-.24+.175*(i%2),0,-.13+i*.116)
        drum(stack,.087,.087,.08+i*.051,GOLD,9)
    var q:=_at(safe)
    _box(q+Vector3.UP*1.064,Vector3(safe.size.x,2.128,safe.size.y),INK)
    for y: float in [.10,1.99]:
        _box(q+Vector3.UP*y,Vector3(safe.size.x+.043,.14,safe.size.y+.04),HONEY)
    for i in 3:
        var drawer:=q+Vector3(-safe.size.x*.5,.465+i*.575,0)
        _box(drawer,Vector3(.051,.51,safe.size.y-.12),WALNUT)
        _box(drawer+Vector3.LEFT*.04,Vector3(.071,.103,.36),GOLD)

func _registry(rect: Rect2,ledger: Rect2) -> void:
    _desk(rect)
    var top:=_at(rect)+Vector3.UP*1.05
    for s: float in [-1.,1.]:
        var leaf:=top+Vector3(.213*s,.064,0)
        _box(leaf,Vector3(.417,.122,.547),RIM)
        for i in 4:
            _box(leaf+Vector3(0,.064,(i-1.5)*.09),Vector3(.31-i*.028,.01,.022),WALNUT)
    _book(top+Vector3.LEFT*.87,TEAL)
    _book(top+Vector3(-.79,.15,0),CRIMSON)
    var scroll:=top+Vector3(.86,.10,.16)
    beam(scroll+Vector3.LEFT*.27,scroll+Vector3.RIGHT*.27,.183,.184,LINEN)
    _box(scroll,Vector3(.087,.20,.19),CRIMSON)
    var p:=_at(ledger)
    _box(p+Vector3.UP*.545,Vector3(ledger.size.x,1.09,ledger.size.y),EDGING)
    for i in 6:
        var front:=p+Vector3((i%2-.5)*.814,.23+floorf(i/2.)*.335,-ledger.size.y*.5)
        _box(front,Vector3(.792,.30,.06),OAK)
        _box(front+Vector3.FORWARD*.04,Vector3(.30,.127,.023),HONEY)
        _box(front+Vector3.FORWARD*.073,Vector3(.189,.047,.063),GOLD)
    _box(p+Vector3.UP*1.13,Vector3(ledger.size.x,.08,ledger.size.y),HONEY)
    _book(p+Vector3(.42,1.17,0),CLOTH)

func _library(rect: Rect2,levels: int) -> void:
    var p:=_at(rect)
    var width:=rect.size.y
    var depth:=rect.size.x
    var height:=.16+.59*levels
    _box(p+Vector3((depth-.055)*.5,height*.5,0),Vector3(.055,height,width),EDGING)
    for dz: float in [-1.,0.,1.]:
        _box(p+Vector3(0,height*.5,dz*(width*.5-.038)),Vector3(depth,height,.076),WALNUT)
    for i in range(levels+1):
        var shelf:=p+Vector3.UP*(.11+.59*i)
        _box(shelf,Vector3(depth,.081,width),OAK)
        _box(shelf+Vector3.LEFT*(depth*.5),Vector3(.024,.047,width),HONEY)
    var colors: Array[Color]=[TEAL,CRIMSON,CLOTH,HONEY,WALNUT]
    for row in levels:
        for side: float in [-1.,1.]:
            var base:=p+Vector3(0,.151+row*.59,side*width*.25)
            var span:=width*.5-.15
            if row==0 or (row==2 and side>0):
                _box(base+Vector3.UP*.21,Vector3(depth-.09,.42,span),WALNUT)
                _box(base+Vector3(-depth*.5+.032,.20,0),Vector3(.046,.16,.38),STONE)
                _box(base+Vector3(-depth*.5,.20,0),Vector3(.031,.053,.20),HONEY)
            else:
                var offset:=-span*.5
                while offset<span*.5-.16:
                    var thick:=minf(rng.randf_range(.119,.211),span*.5-offset)
                    var h:=rng.randf_range(.36,.48)
                    var spine:=base+Vector3(-.052,h*.5,offset+thick*.5)
                    _box(spine,Vector3(depth-.13,h,thick-.012),colors[rng.randi_range(0,4)])
                    _box(spine+Vector3((.028-depth)*.5,h*.26,0),Vector3(.019,.038,thick-.021),GOLD)
                    offset+=thick
