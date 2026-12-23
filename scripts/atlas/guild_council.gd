extends "res://scripts/atlas/guild_carpentry.gd"
## 北侧二楼的隔墙、门、内窗和顶板。外墙由公会外壳生成。以二楼完成面为零点。
const Furniture := preload("guild_office_furniture.gd")
const HEIGHT := G.OFFICE_HEIGHT
const CLEAR := G.LINTEL
const WALL := .20
const OPENING := G.OFFICE_WIDTH
const WALNUT := Color("693737")
const INK := Color("163442")
const LINEN := Color("e4c9a5")

func furnish() -> void:
    _dividers()
    _batch("Divider")
    _screen(false)
    # 门楣上方的走廊灯沿通道分布，切开前墙时一起收起。
    for j in 5:
        var x: float=G.WEST+1.13+5.30*j
        var p:=Vector3(x,2.65,G.EDGE-1.24)
        beam(p+Vector3.UP*.13,p+Vector3.UP*.56,.039,.039,EDGING)
        drum(p+Vector3.DOWN*.21,.145,.195,.40,Color("fff0a1"),6)
        drum(p+Vector3.UP*.19,.244,.046,.14,EDGING,6)
        drum(p+Vector3.DOWN*.26,.09,.18,.07,HONEY,6)
        for k in 6: beam(p+radial(TAU*k/6.)*.148+Vector3.DOWN*.21,p+radial(TAU*k/6.)*.198+Vector3.UP*.19,.019,.019,EDGING)
    _batch("Screen")
    _screen(true)
    _batch("LowWalls",false)
    _ceiling()
    _batch("Ceiling")
    _inner_wall(false)
    _batch("ArchiveWall")
    _inner_wall(true)
    _batch("Files",false)
    _flue()
    _batch("Flue")
    var contents:=Furniture.new()
    contents.name="CouncilFurniture"
    add_child(contents)
    contents.furnish()

func _batch(label: String,shown:=true) -> void:
    finish()
    var mesh:=get_child(-1) as MeshInstance3D
    mesh.name=label
    mesh.visible=shown

# 保留外部切层入口。南墙的真实窗洞在大厅视角保留，俯看仅保留窗台高的护墙。
func show_files(cut: bool) -> void:
    $Files.visible=cut
    $ArchiveWall.visible=not cut

func _ceiling() -> void:
    var span:=G.EDGE-G.BACK
    var p:=Vector3(G.AXIS,HEIGHT,G.BACK+span*.5)
    _box(p+Vector3.UP*.10,Vector3(G.WIDTH,.20,span),Color("9d7059"))
    for room: Rect2 in G.UPPER_ROOMS:
        var bays:=ceili(room.size.x/2.6)
        for i in range(1,bays+1):
            var x:=room.position.x+i*room.size.x/bays
            _box(Vector3(x,HEIGHT-.082,p.z),Vector3(.16,.164,span),EDGING)
    _box(Vector3(G.AXIS,HEIGHT-.08,G.EDGE-.14),Vector3(G.WIDTH,.16,.28),EDGING)

func _flue() -> void:
    var shaft: Rect2=G.FLUE.intersection(G.INSIDE)
    var p:=_at(shaft)
    _box(p+Vector3.UP*HEIGHT*.5,Vector3(shaft.size.x,HEIGHT,shaft.size.y),Color("9b7461"))
    for y: float in [.14,1.05,HEIGHT-.13]:
        _box(p+Vector3.UP*y,Vector3(shaft.size.x+.045,.133,shaft.size.y+.054),Color("79524c"))

# 踢脚和护墙与上方墙体分批。即便同时收掉顶板和门楣，三个房间分界仍落在原处。
func _dividers() -> void:
    for i in range(1,G.UPPER_ROOMS.size()):
        var room: Rect2=G.UPPER_ROOMS[i]
        var x:=room.position.x-WALL*.5
        var p:=Vector3(x,0,room.get_center().y)
        _box(p+Vector3.UP*(HEIGHT*.5),Vector3(WALL,HEIGHT,room.size.y),LINEN)
        _box(p+Vector3.UP*.49,Vector3(WALL+.015,.98,room.size.y),WALNUT)
        for h: float in [.09,.98,HEIGHT-.09]:
            _box(p+Vector3.UP*h,Vector3(WALL+.057,.13,room.size.y),EDGING)
        for z: float in [room.position.y+.081,room.get_center().y,room.end.y-.081]:
            _box(Vector3(x,HEIGHT*.5,z),Vector3(WALL+.051,HEIGHT,.16),OAK)

func _screen(cut: bool) -> void:
    var west: Rect2=G.UPPER_ROOMS[0]
    var east: Rect2=G.UPPER_ROOMS[-1]
    var z:=G.OFFICE_FRONT
    var a:=west.position.x
    for i in G.UPPER_DOORS.size():
        var x: float=G.UPPER_DOORS[i]
        _panel(a,x-OPENING*.5,z,cut)
        _doorway(Vector3(x,0,z),i,cut)
        a=x+OPENING*.5
    _panel(a,east.end.x,z,cut)
    if cut:
        for i in range(1,G.UPPER_ROOMS.size()):
            var room: Rect2=G.UPPER_ROOMS[i]
            var p:=_at(room)-Vector3.RIGHT*(room.size.x+WALL)*.5
            _box(p+Vector3.UP*.30,Vector3(WALL,.60,room.size.y),WALNUT)
            _box(p+Vector3.UP*.64,Vector3(WALL+.05,.08,room.size.y),HONEY)

func _panel(a: float,b: float,z: float,cut: bool) -> void:
    var p:=Vector3((a+b)*.5,0,z)
    var h:=.60 if cut else .97
    var span:=b-a
    _box(p+Vector3.UP*(h*.5),Vector3(span,h,WALL),WALNUT)
    _box(p+Vector3.UP*.08,Vector3(span,.16,WALL+.05),EDGING)
    _box(p+Vector3.UP*(h+.04),Vector3(span,.08,WALL+.04),HONEY)
    if cut: return
    _box(p+Vector3.UP*((HEIGHT+h)*.5),Vector3(span,HEIGHT-h,WALL),LINEN)
    _box(p+Vector3.UP*(HEIGHT-.12),Vector3(span,.24,WALL+.04),EDGING)
    var count:=ceili(span/2.25)
    for i in range(1,count):
        _box(Vector3(a+span*i/count,HEIGHT*.5,z),Vector3(.14,HEIGHT,.22),OAK)

func _doorway(p: Vector3,i: int,cut: bool) -> void:
    var locked:=i>=2
    var h:=.76 if cut else HEIGHT
    var trim: Color=[CRIMSON,TEAL,INK,TEAL][i]
    for side: float in [-1.,1.]:
        var post:=p+Vector3.RIGHT*(OPENING*.5+.077)*side
        _box(post+Vector3.UP*(h*.5),Vector3(.154,h,.29),EDGING)
        _box(post+Vector3.UP*(h-.046 if cut else CLEAR+.07),Vector3(.19,.092,.32),HONEY)
    if not cut:
        _box(p+Vector3.UP*((HEIGHT+CLEAR)*.5),Vector3(OPENING,HEIGHT-CLEAR,WALL),WALNUT)
        _box(p+Vector3.UP*(CLEAR+.11),Vector3(OPENING+.36,.21,.28),EDGING)
        var plaque:=p+Vector3(0,CLEAR+.49,.13)
        _box(plaque,Vector3(1.22,.46,.09),HONEY)
        _box(plaque+Vector3.BACK*.05,Vector3(1.13,.38,.05),trim)
        for sign_y: float in [-1.,1.]:
            _tri(plaque+Vector3(-.36,0,.081),plaque+Vector3(.36,0,.081),
                plaque+Vector3(0,.134*sign_y,.081),GOLD if sign_y>0 else HONEY)
    if locked:
        _door_leaf(p,Vector3.RIGHT,Vector3.BACK,cut)
        var clasp:=p+Vector3(.52,.57 if cut else 1.05,.097)
        _box(clasp,Vector3(.24,.237,.095),HONEY)
        _box(clasp+Vector3.BACK*.054,Vector3(.062,.112,.022),INK)
        _box(clasp+Vector3.UP*.103,Vector3(.119,.096,.068),GOLD)
    else:
        # 会长室右铰，议事室左铰。打开后门扇在室内，走廊不收窄。
        var hand:=1. if i==0 else -1.
        var opened:=p+Vector3(hand*(OPENING*.5-.024),0,-(WALL+OPENING)*.5)
        _door_leaf(opened,Vector3.FORWARD,Vector3.LEFT*hand,cut)

func _door_leaf(p: Vector3,axis: Vector3,normal: Vector3,cut: bool) -> void:
    var h:=.63 if cut else CLEAR-.03
    var half:=OPENING*.5-.012
    var mid:=p+Vector3.UP*(.012+h*.5)
    beam(mid-axis*half,mid+axis*half,.045,h,OAK)
    for i in range(1,6):
        var seam:=mid+axis*((i/3.-1.)*half)
        _box(seam,axis.abs()*.021+normal.abs()*.052+Vector3.UP*h,WALNUT)
    for y: float in [.13,h-.11]:
        var band:=p+Vector3.UP*y
        beam(band-axis*half,band+axis*half,.078,.126,EDGING)
    if axis==Vector3.RIGHT: return
    var latch:=p+axis*(half-.18)+normal*.042+Vector3.UP*(h-.14 if cut else 1.05)
    _box(latch,axis.abs()*.16+normal.abs()*.072+Vector3.UP*.24,HONEY)
    drum(latch+normal*.063-Vector3.UP*.05,.061,.058,.10,GOLD,7)

func _inner_wall(cut: bool) -> void:
    var a:=G.STAIR.end.x+.05
    var b: float=G.UPPER_ROOMS[-1].end.x
    var z:=G.EDGE-.10
    var p:=Vector3((a+b)*.5,0,z)
    _box(p+Vector3.UP*.45,Vector3(b-a,.90,.20),WALNUT)
    _box(p+Vector3.UP*.10,Vector3(b-a,.19,.28),EDGING)
    _box(p+Vector3.UP*.925,Vector3(b-a,.05,.30),HONEY)
    if cut: return
    _box(p+Vector3.UP*((2.71+HEIGHT)*.5),Vector3(b-a,HEIGHT-2.71,.20),WALNUT)
    _box(p+Vector3.UP*(HEIGHT-.10),Vector3(b-a,.20,.31),EDGING)
    var left:=a
    for x: float in G.INNER_WINDOWS:
        _pier(left,x-.83,z)
        _tracery(Vector3(x,0,z))
        left=x+.83
    _pier(left,b,z)

func _pier(a: float,b: float,z: float) -> void:
    var p:=Vector3((a+b)*.5,1.83,z)
    _box(p,Vector3(b-a,1.76,.20),Color("ab805e"))
    _box(p,Vector3(.159,2.46,.234),OAK)
    for h: float in [-.80,.80]:
        _box(p+Vector3.UP*h,Vector3(.22,.087,.255),HONEY)

# 中间保持通透，廊内和大厅都能看见镂空花格。
func _tracery(p: Vector3) -> void:
    for side: float in [-1.,1.]:
        _box(p+Vector3(side*.855,1.81,0),Vector3(.092,1.86,.28),EDGING)
    _box(p+Vector3.UP*2.73,Vector3(1.78,.094,.28),HONEY)
    _box(p+Vector3.UP*2.16,Vector3(1.66,.083,.22),EDGING)
    _box(p+Vector3.UP*1.55,Vector3(.072,1.22,.15),OAK)
    for n in 4:
        var top:=p+Vector3((n-2)*.41,2.695,0)
        var bottom:=top+Vector3(.205,-.522,0)
        beam(top,bottom,.070,.059,HONEY)
        beam(top+Vector3.RIGHT*.41,bottom,.070,.059,HONEY)
