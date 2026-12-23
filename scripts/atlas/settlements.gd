extends "res://scripts/atlas/stonework.gd"
const Stonework := preload("res://scripts/atlas/stonework.gd")
var sails := Stonework.new()
const Places := preload("res://scripts/atlas/places.gd")

func _ready() -> void:
    _capital(Places.CITY)
    var village := Places.VILLAGE
    drum(village,.0,3,.044,Color("d1b575"),18)
    for i in 5:
        var p := village+radial(1+i*1.06)*1.78
        _cottage(p,1.32,1.4,.91+i%2*.48,Color("a34b31") if i%2 else TILE)
    _cottage(village,1.35,1.55,1.85,BLUE)
    flag(village+Vector3.UP*2.55,.86,Color("1a9d8d"))
    _mill(Places.MILL)
    _quarry(Places.MINE)
    finish()

func _cottage(p: Vector3,w: float,d: float,h: float,dye: Color) -> void:
    _box(p+Vector3.UP*h*.5,Vector3(w,h,d),CREAM)
    _box(p+Vector3.UP*.15,Vector3(w+.04,.3,d+.04),FOUNDATION)
    _box(p+Vector3(0,.35,d*.5),Vector3(.34,.66,.08),TIMBER)
    for s: float in [-1,1]:
        _box(p+Vector3(w*.43*s,h*.49,d*.5),Vector3(.09,h,.08),TIMBER)
        _box(p+Vector3(w*.5*s,h*.64,.0),Vector3(.075,.35,.26),DARK)
    _roof(p+Vector3.UP*h,w-.2,d-.15,w*.49,dye,CREAM)

func _capital(p: Vector3) -> void:
    drum(p,6.98,6.98,.06,Color("d8b688"),24)
    var prev := p+Vector3(1.38,0,6.6)
    for i in range(1,12):
        var t := p+radial(.206+(TAU-.412)*i/11)*6.74
        wall(prev,t,1.38)
        if i%2==0 and i!=6:
            turret(t,.57,2.24,BLUE)
        prev = t
    for side: float in [-1,1]:
        turret(p+Vector3(side*1.38,0,6.6),.73,2.65,BLUE,true)
    _box(p+Vector3(0,1.97,6.64),Vector3(2.3,.59,.8),RIM)
    _box(p+Vector3(0,1.0,6.61),Vector3(1.65,1.97,.15),DARK)
    _box(p+Vector3(0,.88,6.70),Vector3(1.37,1.75,.12),Color("b65d25"))
    for j in 2:
        _box(p+Vector3(0,.38+j*.93,6.80),Vector3(1.35,.12,.1),GOLD)
    _roof(p+Vector3(0,2.23,6.6),1.98,.8,.46,BLUE,STONE)
    for i in 13:
        var a := .474+i*.442
        _cottage(p+radial(a)*4.84,1.32,1.5,1.1+.35*(i%3),[TILE,Color("e17b3b"),Color("9f4931"),Color("397b88")][i%4])
    for side: float in [-1,1]:
        for j in 3:
            _cottage(p+Vector3(2.14*side,0,2.83-j*1.93),1.27,1.27,1.62-.24*j,TILE)
    var hall := p+Vector3(0,0,-1.96)
    _cottage(hall,2.61,3,3.55,BLUE)
    for s: float in [-1,1]:
        turret(hall+Vector3(s*1.56,0,-.97),.71,4.5+s*.47,BLUE,true)
    var crest := hall+Vector3(0,2.81,1.56)
    _box(crest,Vector3(.81,.92,.13),GOLD)
    _box(crest+Vector3.BACK*.09,Vector3(.65,.79,.1),BLUE.darkened(.35))
    for s: float in [-1,1]:
        beam(crest+Vector3(s*.27,-.31,.16),crest+Vector3(-s*.27,.31,.16),.085,.09,RIM)
        _box(hall+Vector3(s*.84,1.18,1.54),Vector3(.34,1.19,.15),TIMBER)
        _box(hall+Vector3(s*.84,1.18,1.63),Vector3(.23,.95,.11),GOLD)
    _box(hall+Vector3(0,.71,1.54),Vector3(.82,1.42,.2),DARK)
    drum(p+Vector3(0,0,1.81),.79,.79,.25,STONE)
    drum(p+Vector3(0,.26,1.81),.61,.61,.03,Color("38b9d3"))

func _mill(p: Vector3) -> void:
    drum(p,1.22,.81,3.26,CREAM)
    drum(p+Vector3.UP*3.26,1.34,.04,1.38,TILE)
    _box(p+Vector3(0,.57,1.11),Vector3(.61,1.14,.16),TIMBER)
    for h: float in [.33,2.41,3.21]:
        var radius := 1.28-.12*h
        drum(p+Vector3.UP*h,radius,radius,.11,TIMBER)
    for i in 3:
        _box(p+radial(i*1.3)*.98+Vector3.UP*1.86,Vector3(.34,.48,.19),DARK)
    sails.position=p+Vector3(0,2.84,1.41)
    add_child(sails)
    var hub := Vector3.ZERO
    for i in 4:
        var a := PI*i*.5+.56
        var n := Vector3(sin(a),cos(a),0)
        var delta := Vector3(n.y,-n.x,0)*.23
        sails.beam(hub,hub+n*2.23,.10,.10,TIMBER)
        sails._quad(hub+n*.53,hub+n*.53+delta*2,hub+n*2.21+delta*2,hub+n*2.21,RIM)
        for j in 4:
            var crossbar := n*(.61+j*.51)+Vector3.BACK*.032
            sails.beam(crossbar,crossbar+delta*2,.045,.045,TIMBER)
    sails._box(hub,Vector3(.41,.41,.4),DARK)
    sails.finish()
    _cottage(p+Vector3(-1.42,0,-.8),1.3,1.6,1.19,TILE)

func _process(delta: float) -> void:
    if is_visible_in_tree(): sails.rotate_z(-delta*.65)

func _quarry(p: Vector3) -> void:
    for i in 6:
        drum(p+radial(1.08+i*.82)*1.1,1.15,.4,1.56+sin(i*.74)*1.34,Color("817e89"),6)
    _box(p+Vector3(0,.96,.81),Vector3(1.65,1.92,.23),Color("332337"))
    for s: float in [-1,1]:
        _box(p+Vector3(.83*s,1.02,1.01),Vector3(.23,2.04,.32),TIMBER)
    _box(p+Vector3(0,1.98,1.01),Vector3(2.33,.32,.34),Color("bf7041"))
