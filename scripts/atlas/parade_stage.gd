extends SubViewport
## 检阅共用战场的原分件采样和驻军待机。一个世界铺开所有编队，镜头平移时士兵留在原地。
const Garrison := preload("res://scripts/march_garrison.gd")
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const Company := Roster.Company
const KINDS := {TroopStats.Role.GUARD:"guard",TroopStats.Role.ARCHER:"archer",TroopStats.Role.SPEAR:"spear",TroopStats.Role.RAIDER:"raider"}
const TRAY_INCLINE := .515
const SCALE := .021
signal scrolled
const LIST := Rect2(32,126,1512,720)
const Deck := preload("res://scripts/atlas/parade_deck.gd")
@onready var _studio: MeshInstance3D = $Camera3D/Studio
@onready var _cloth: ShaderMaterial = _studio.material_override
var _shade:=StandardMaterial3D.new()
var _hot: int=-1
@onready var camera: Camera3D = $Camera3D
@onready var ranks: Garrison = $Garrison
@onready var stands: Node3D = $Stands
var offset := 0.
var _destination := 0.
var _signature: Array = []
const TRAVEL_TIME := .18
var _from := 0.
var _elapsed := TRAVEL_TIME
var _crowd: Dictionary[int,Array] = {}
var _uniforms: Dictionary[TroopStats,Garrison.Poses] = {}
var _platforms: Dictionary[int,Deck] = {}
var _muted: Dictionary[Texture2D,ShaderMaterial]={}
var _focus: int = -1


func _ready() -> void:
    process_priority=-1
    set_process(false)
    camera.rotation.x = -TRAY_INCLINE
    camera.size=1000.*SCALE
    ranks.process_mode = Node.PROCESS_MODE_INHERIT
    var fade:=GradientTexture2D.new()
    fade.gradient=Gradient.new()
    fade.gradient.offsets=PackedFloat32Array([0.,.68,1.])
    fade.gradient.colors=PackedColorArray([Color("0b534b88"),Color("104a4940"),Color("0b413e00")])
    fade.fill=GradientTexture2D.FILL_RADIAL
    fade.fill_from=Vector2(.5,.5)
    fade.fill_to=Vector2(1.,.56)
    _shade.albedo_texture=fade
    _shade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    _shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _travel(0.)

# 正交相机沿地面移动。滚动量和标签都以 1600 × 1000 画布坐标表示。
func _travel(y: float) -> void:
    offset = y
    camera.position = camera.basis.z*32. + Vector3.BACK*(y*SCALE/sin(TRAY_INCLINE))
    _project_light()
    scrolled.emit()

func scroll_to(y: float, animate: bool) -> void:
    if animate and y==_destination: return
    _from=offset
    _destination=y
    _elapsed=0. if animate and not is_equal_approx(y,offset) else TRAVEL_TIME
    set_process(moving())
    if not moving(): _travel(y)

func _process(delta: float) -> void:
    _elapsed=minf(TRAVEL_TIME,_elapsed+delta)
    var left:=1.-_elapsed/TRAVEL_TIME
    _travel(lerpf(_destination,_from,left*left*left))
    if not moving(): set_process(false)

func moving() -> bool:
    return _elapsed<TRAVEL_TIME

func _project_light() -> void:
    var uv:=Vector2(-10.,-10.)
    if _platforms.has(_focus):
        var plate:=_platforms[_focus]
        uv=camera.unproject_position(plate.global_position)/Vector2(size)
        _cloth.set_shader_parameter("extent",Vector2(.099,.119) if plate._width<6. else Vector2(.15,.177))
    _cloth.set_shader_parameter("focus",uv)

func highlight(number: int,hot: int) -> void:
    for id: int in [_focus,_hot,number,hot]:
        if _platforms.has(id): _platforms[id].highlight(id==number,id==hot)
    _focus=number
    _hot=hot
    _project_light()

func dim(number: int,disabled: bool) -> void:
    var plate:=_platforms[number]
    if not disabled:
        plate.dim(null)
        return
    var source:=plate.members[0].mesh.surface_get_material(0) as StandardMaterial3D
    var texture:=source.albedo_texture
    if not _muted.has(texture):
        var material:=ShaderMaterial.new()
        material.shader=preload("res://scripts/atlas/parade_inactive.gdshader")
        material.set_shader_parameter("sheet",texture)
        _muted[texture]=material
    plate.dim(_muted[texture])

func foot_visible(world: Vector3) -> bool:
    return camera.is_position_in_frustum(world) and LIST.has_point(camera.unproject_position(world))

func count_visible() -> int:
    var count:=0
    for pool: Array in _crowd.values():
        for actor: Garrison.Soldier in pool:
            if actor.body.visible and actor.body.mesh and foot_visible(actor.global_position): count+=1
    return count

func present(units: Array[Company], cells: Array[Rect2], focus: int, preview: TroopStats=null, amount:=0) -> void:
    var key: Array = [cells[0].size if not cells.is_empty() else Vector2.ZERO]
    for unit in units: key.append([unit.number,unit.total(),unit.stats])
    var changed := _signature!=key
    if changed:
        _signature = key
        for child in stands.get_children(): child.free()
        _platforms.clear()
        _focus = -1
        var used: Dictionary[int,int] = {}
        for i in units.size():
            _line_up(units[i],cells[i],used)
        for kind: int in _crowd:
            var pool: Array = _crowd[kind]
            while pool.size()>used.get(kind,0):
                var excess: Node3D = pool.pop_back()
                excess.free()
    # 改人数或分支时只切换待机采样，不重建整张阵台，也不挪动角色脚点。
    for unit in units:
        if unit.stats.role != TroopStats.Role.GUARD: continue
        var members := _platforms[unit.number].members
        for i in members.size():
            var actor := members[i].get_parent() as Garrison.Soldier
            var target := preview if preview and unit.number == focus and i<amount else unit.stats
            if target not in [Roster.HEAVY,Roster.ASSAULT]: target=Roster.GUARD
            if not _uniforms.has(target):
                _uniforms[target]=ranks._sample(ranks.guard,ranks.guard.idle_clip,false,_dress.bind(target))
            if actor.poses == _uniforms[target]: continue
            actor.poses=_uniforms[target]
            actor.frame=-1
            actor.update_pose(0.,ranks._camera_transform())
    highlight(focus,-1)

func _dress(visual: Node2D, _parts: Array[Sprite2D], stats: TroopStats) -> Callable:
    LegionSoldier.dress_parts(visual,Roster.uniform(stats))
    return Callable()

func _line_up(unit: Company, cell: Rect2, used: Dictionary[int,int]) -> void:
    var n := unit.total()
    var kind := unit.stats.role
    var compact := cell.size.x<300.
    var x := cell.get_center().x
    var columns := maxi(1,roundi(sqrt(n*(1.38 if compact else 1.95))))
    if compact and n==16: columns=4
    var rows := ceili(float(n)/columns)
    var w:=180. if compact else 491.
    var d:=minf(95.,rows*31.+7.) if compact else minf(200.,rows*48.+10.)
    var yaw:=-.298 if compact else -.19
    var pitch:=minf(minf((w-6.)/columns*1.18,(d-6.)/rows*1.84),58. if compact else 76.)
    var y:=cell.get_center().y-(5. if compact else 6.)
    if cell.size.y>500.:
        # 一两队的开局留出完整的单排行列，仍按实际人数逐个落脚。
        w=386. if n<=2 else 490.
        d=184. if n<=2 else 211.
        pitch=minf(245.,minf((w-6.)/columns*1.16,(d-6.)/rows*1.75))
        y+=52.
    var deck:=Deck.new()
    stands.add_child(deck)
    deck.position=Vector3(x-800.,0.,(y-500.)/sin(TRAY_INCLINE))*SCALE
    deck.rotation.y=yaw
    deck.build(w*SCALE,d*SCALE/sin(TRAY_INCLINE),columns,rows,n,_shade)
    _platforms[unit.number]=deck
    if not _crowd.has(kind): _crowd[kind]=[]
    var pool: Array = _crowd[kind]
    for i in n:
        var row := floori(float(i)*rows/n)
        var first := ceili(float(row)*n/rows)
        var count := ceili(float(row+1)*n/rows)-first
        var foot := deck.foot(i-first+(columns-count)*.5,row)
        var index: int = used.get(kind,0)
        if pool.size()==index: pool.append(ranks.spawn(KINDS[kind],foot,1.))
        var actor: Garrison.Soldier = pool[index]
        if kind==TroopStats.Role.GUARD and not _uniforms.has(Roster.GUARD):
            _uniforms[Roster.GUARD]=actor.poses
        actor.body.material_override=null
        deck.members.append(actor.body)
        actor.start=foot
        actor.position=foot
        actor.scale=Vector3.ONE*pitch*SCALE/1.75
        actor.body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        used[kind]=index+1
