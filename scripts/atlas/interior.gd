extends "res://scripts/atlas/stonework.gd"
## 公会使用有屋架的跟随视角，其他店铺沿用剖面视角。
const Plan := preload("res://scripts/atlas/room_plan.gd")
const OAK := Color("85462d")
const HONEY := Color("c88345")
const EDGING := Color("482936")
const TEAL := Color("21717c")
const CRIMSON := Color("a52f42")
const LAMP := Color("ffcc52")
const DYES := {"guild":TEAL,"herbs":Color("368959"),"forge":Color("924335"),"market":Color("426bae")}
const Vault:=preload("res://scripts/atlas/guild_vault.gd")
var posts: Array[Array]=[]
var vault: Vault
var surround: ShaderMaterial
var lighting: ShaderMaterial
var kind: String
var tone: Color
var rng := RandomNumberGenerator.new()

func furnish(id: String) -> void:
    kind=id
    tone=DYES[id]
    rng.seed=8422
    if kind=="guild":
        var hall:=preload("res://scripts/atlas/guild_room.gd").new()
        hall.name="GuildHall"
        add_child(hall)
        hall.furnish()
        vault=Vault.new()
        add_child(vault)
        vault.furnish()
        for i in Plan.Guild.PILLARS.size():
            var key:="Post%d"%i
            posts.append([hall.get_node("HallFittings/"+key),vault.get_node(key),hall.get_node("Taproom/Glow%d"%i)])
        frame_hall(false,false,false)
    else:
        _shell()
        var craft := Plan.Workshops.new()
        add_child(craft)
        craft.furnish(kind)
        finish()
    var mat:=ShaderMaterial.new()
    if kind=="guild":
        _guild_light(mat)
    else:
        mat.shader=preload("res://scripts/atlas/hearth.gdshader")
        mat.set_shader_parameter("accent",Vector3(tone.r,tone.g,tone.b))
        mat.set_shader_parameter("fire",kind=="forge")
    for part: Node in find_children("*","MeshInstance3D",true,false):
        if (part as MeshInstance3D).mesh is not ArrayMesh: continue
        (part as MeshInstance3D).material_override=mat
        (part as MeshInstance3D).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON

# 只有主动展开平面图时才切顶。门口跟随镜头只让临街这一面让出视线。
func frame_hall(plan: bool, behind_entry: bool, upstairs: bool, eye:=Vector3.ZERO, walker:=Vector3.ZERO) -> void:
    var following:=eye!=Vector3.ZERO
    if lighting:
        lighting.set_shader_parameter("following",following)
        if following: lighting.set_shader_parameter("walker",walker+Vector3.UP*.96)
    # 将近景柱、柱头和灯具一起让开，避免从灯罩内部看大厅。
    for i in posts.size():
        var p: Vector2=Plan.Guild.PILLARS[i].get_center()
        var mask:=following and eye.z-p.y<3.35 and eye.z>p.y-.58 and absf(eye.x-p.x+.25)<1.75
        for part: Node3D in posts[i]: part.visible=not mask
    vault.get_node("Drapery").visible=not (following and eye.y>6.25)
    vault.get_node("HallPendant").visible=not (following and eye.z<Plan.Guild.HALL_LAMP.z+3.7 and absf(eye.x-Plan.Guild.AXIS)<2.65)
    vault.get_node("SupperPendant").visible=not (following and eye.z<Plan.Guild.COMMON.end.y+5. and eye.x>0.)
    vault.get_node("DiningPendant").visible=not (following and eye.z<Plan.Guild.DINING.end.y+5. and eye.x>0.)

    vault.visible=not plan
    vault.get_node("StreetWall").visible=not behind_entry
    vault.get_node("FrontWindows").visible=not behind_entry
    var open_office:=plan or (upstairs and walker.z<Plan.Guild.OFFICE_FRONT+.72)
    var show_upper:=not plan or upstairs
    for part in [$GuildHall/Council,$GuildHall/UpperMasonry,$GuildHall/UpperShell,$GuildHall/Arcade/Deck]: part.visible=show_upper
    $GuildHall/Arcade/EdgeBeam.visible=not plan
    $GuildHall/Council/Divider.visible=not plan
    $GuildHall/Council/Ceiling.visible=not plan and (not following or eye.y<Plan.Guild.FLOOR+7.23)
    $GuildHall/Council/Screen.visible=not open_office
    $GuildHall/Council/LowWalls.visible=open_office
    $GuildHall/Council.show_files(plan or upstairs)
    if surround: surround.set_shader_parameter("amount",1. if plan else 0.)

func _guild_light(mat: ShaderMaterial) -> void:
    lighting=mat
    mat.shader=preload("res://scripts/atlas/guild_light.gdshader")
    mat.set_shader_parameter("hall_lamp",Plan.Guild.HALL_LAMP+Vector3.UP*Plan.Guild.FLOOR)
    mat.set_shader_parameter("west",Plan.Guild.WEST)
    mat.set_shader_parameter("front",Plan.Guild.FRONT)
    mat.set_shader_parameter("axis",Plan.Guild.AXIS)
    mat.set_shader_parameter("sill",Plan.Guild.SILL)
    mat.set_shader_parameter("spring",Plan.Guild.SPRING)
    mat.set_shader_parameter("pane_radius",Plan.Guild.WINDOW_RADIUS)
    mat.set_shader_parameter("floor_y",Plan.Guild.FLOOR)
    mat.set_shader_parameter("common_table",Plan.Guild.COMMON.get_center())
    mat.set_shader_parameter("bar_span",Plan.Guild.BAR.size*.5)
    mat.set_shader_parameter("desk_span",Plan.Guild.DESK.size*.5)
    mat.set_shader_parameter("table_span",Plan.Guild.COMMON.size*.5)
    var contacts: PackedVector4Array=$GuildHall/Taproom.table_items.duplicate()
    contacts.append_array($GuildHall/Tavern.table_items)
    contacts.append_array($GuildHall/Registry.table_items)
    assert(contacts.size()<=24)
    mat.set_shader_parameter("item_count",contacts.size())
    contacts.resize(24)
    mat.set_shader_parameter("items",contacts)
    mat.set_shader_parameter("hearth",Plan.Guild.HEARTH.get_center())
    mat.set_shader_parameter("bar",Plan.Guild.BAR.get_center())
    mat.set_shader_parameter("deck_y",Plan.Guild.RAIL_LEVEL+Plan.Guild.FLOOR)
    mat.set_shader_parameter("council",Plan.Guild.COUNCIL.get_center())
    mat.set_shader_parameter("office",Plan.Guild.OFFICE.get_center())
    mat.set_shader_parameter("corridor",Plan.Guild.EDGE-1.24)
    mat.set_shader_parameter("cash_room",Plan.Guild.UPPER_ROOMS[2].get_center())
    mat.set_shader_parameter("office_files",Plan.Guild.UPPER_ROOMS[3].get_center())
    var lights:=Plan.Guild.wall_lights()
    for i in lights.size(): lights[i].y+=Plan.Guild.FLOOR
    mat.set_shader_parameter("lamps",lights)
    var panes:=Plan.Guild.REGISTRY_LIGHTS
    mat.set_shader_parameter("registry_windows",Vector3(panes[0],panes[1],panes[2]))
    mat.set_shader_parameter("rear",Plan.Guild.BACK)
    mat.set_shader_parameter("pendant_y",Plan.Guild.CHANDELIER+Plan.Guild.FLOOR-.48)
    mat.set_shader_parameter("far_post",Plan.Guild.PILLARS[1].get_center())
    mat.set_shader_parameter("near_post",Plan.Guild.PILLARS[2].get_center())
    var windows:=Plan.Guild.SIDE_WINDOWS
    mat.set_shader_parameter("west_glass",Plan.Guild.WEST_LOW[-1])
    mat.set_shader_parameter("pantry_glass",Plan.Guild.EAST_LOW[0])
    mat.set_shader_parameter("windows",Vector3(windows[0],windows[1],windows[2]))
    var sources:={"waiting":Plan.Guild.WAITING,
        "feast":Plan.Guild.DINING,"reception":Plan.Guild.DESK}
    for key: String in sources:
        mat.set_shader_parameter(key,sources[key].get_center())
    var veil:=MeshInstance3D.new()
    var quad:=QuadMesh.new()
    quad.size=Vector2(2,2)
    surround=ShaderMaterial.new()
    surround.shader=preload("res://scripts/atlas/guild_focus.gdshader")
    surround.render_priority=49
    var bounds:=Plan.Guild.SHELL
    surround.set_shader_parameter("shell",Vector4(bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y))
    quad.material=surround
    veil.mesh=quad
    veil.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    veil.extra_cull_margin=120.
    add_child(veil)

func _shell() -> void:
    var oak_floor:=kind in ["market","herbs"]
    _box(Vector3(0,-.66,0),Vector3(85,.14,85),Color("20192a"))
    _box(Vector3(0,-.29,0),Vector3(20.8,.51,14.75),EDGING)
    for row in 28:
        var z: float=-6.75+row*.5
        var x: float=-10
        while x<9.99:
            var width:=minf(10-x,rng.randf_range(2.26,4.5) if oak_floor else rng.randf_range(.9,1.8))
            var color:=Color("bc804f") if oak_floor else Color("ba9f8b")
            _box(Vector3(x+width*.5,-.046,z),Vector3(maxf(.013,width-.022),.089,.483),color.darkened(rng.randf_range(.01,.16)))
            x+=width
    _box(Vector3(0,2.9,-7.2),Vector3(20.8,5.8,.4),Color("e2bd89") if oak_floor else Color("cebbac"))
    for j in range(-5,6):
        _box(Vector3(j*2,2.9,-6.93),Vector3(.2,5.8,.2),DARK)
    for h: float in [.16,1.25,4.92,5.83]:
        _box(Vector3(0,h,-6.94),Vector3(20.9,.21,.37),EDGING)
    for side: float in [-1,1]:
        _box(Vector3(10.19*side,1.91,-4.55),Vector3(.35,3.82,5.36),CREAM)
        _box(Vector3(10.19*side,.51,2.6),Vector3(.35,1.02,9.2),TIMBER)
        _box(Vector3(10.19*side,1.06,2.6),Vector3(.48,.19,9.2),HONEY)
        _box(Vector3(5.86*side,.2,7.1),Vector3(8.56,.4,.36),EDGING)
        for z: float in [-7,-2,2.4,7]:
            var tall:=5.86 if z<0 else 1.56
            _box(Vector3(10.04*side,tall*.5,z),Vector3(.45,tall,.45),EDGING)
            _box(Vector3(10.04*side,tall,z),Vector3(.58,.18,.58),HONEY)
        for z: float in [-4.4,3.6]:
            _sconce(Vector3(9.78*side,2.04 if z<0 else 1.27,z))
        _window(Vector3(side*4.77,1.76,-6.78))
        _window(Vector3(side*8.95,1.76,-6.78))
        _box(Vector3(1.48*side,.54,7.05),Vector3(.28,1.08,.44),OAK)
        _box(Vector3(1.48*side,1.09,7.05),Vector3(.39,.18,.55),GOLD)
    _box(Vector3(0,.006,7.25),Vector3(2.71,.06,1.04),HONEY)
    _rug(Vector3(0,.015,2.61),2.82,8.46,tone)
    _box(Vector3(0,.137,Plan.DAIS.get_center().y),Vector3(Plan.DAIS.size.x,.24,Plan.DAIS.size.y),OAK)
    for j in range(-4,5):
        var p:=Vector3(j*2.35,4.97,-6.45)
        if j%2==0: _sconce(p)
        else:
            _box(p+Vector3.DOWN*.74,Vector3(.86,1.74,.08),tone)
            _tri(p+Vector3(-.43,-1.61,.03),p+Vector3(0,-2.14,.03),p+Vector3(.43,-1.61,.03),tone)
            beam(p+Vector3(-.29,-.88,.09),p+Vector3(.29,-.44,.09),.09,.09,GOLD)
            beam(p+Vector3(.29,-.88,.09),p+Vector3(-.29,-.44,.09),.09,.09,GOLD)

func _rug(p: Vector3,w: float,d: float,base: Color) -> void:
    _box(p,Vector3(w,.022,d),base.darkened(.3))
    _box(p+Vector3.UP*.013,Vector3(w-.15,.018,d-.15),Color("ecad51"))
    _box(p+Vector3.UP*.025,Vector3(w-.25,.015,d-.25),base)
    for s: float in [-1,1]:
        _box(p+Vector3(0,.04,s*(d*.5-.29)),Vector3(w-.24,.01,.058),RIM)

func _window(p: Vector3) -> void:
    _box(p+Vector3.UP*1.03,Vector3(1.53,2.05,.15),DARK)
    var glass:=Color("ffc275")
    _box(p+Vector3(0,1,.1),Vector3(1.24,1.84,.07),glass)
    var center:=p+Vector3(0,2,.12)
    for j in 10:
        var a:=Vector3(cos(j*PI/10),sin(j*PI/10),0)*.7
        var b:=Vector3(cos((j+1)*PI/10),sin((j+1)*PI/10),0)*.7
        _tri(center,center+a,center+b,glass)
        beam(center+a,center+b,.1,.12,TIMBER)
    _box(p+Vector3(0,1.25,.19),Vector3(.075,2.5,.09),TIMBER)
    for h: float in [1,2]: _box(p+Vector3(0,h,.19),Vector3(1.41,.1,.09),TIMBER)

func _sconce(p: Vector3) -> void:
    _box(p,Vector3(.42,.56,.39),LAMP)
    for s: float in [-1,1]:
        _box(p+Vector3.UP*.31*s,Vector3(.53,.1,.51),EDGING)
        _box(p+Vector3(.2*s,0,.2),Vector3(.053,.57,.047),OAK)
