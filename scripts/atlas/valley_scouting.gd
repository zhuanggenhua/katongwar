extends RefCounted
## 河谷侦察提示。只显示视野内的历史足迹，方向和位置取自行军时钟。
const Region:=preload("res://scripts/atlas/region.gd")
const Sight:=preload("res://scripts/atlas/valley_sight.gd")
const March:=preload("res://scripts/atlas/valley_march.gd")
const TRACK_LIFE:=March.Pursuit.TRAIL_LIFE
const SPACING:=March.Pursuit.FOOT_STEP
var inspecting:=false
var sector_visible:=false
var marks:Array[Vector4]=[]
var ages:=PackedFloat32Array()
var exit_labels:=PackedVector2Array()

func clear(region:Region) -> void:
    marks.clear()
    ages.clear()
    exit_labels.clear()
    sector_visible=false
    region.terrain_material.set_shader_parameter("watch_active",false)

func refresh(camera:Camera3D,region:Region,sight:Sight,march:March,enabled:bool,player:Vector2) -> void:
    if not enabled:
        clear(region)
        return
    marks.clear()
    ages.clear()
    exit_labels.clear()
    var guard:=sight.guard
    var material:=region.terrain_material
    # 扇区和近身圈只辅助林中隐蔽，侦察开关单独控制足迹。
    sector_visible=sight.in_woods and sight.sees(guard.origin)
    material.set_shader_parameter("watch_active",sector_visible)
    if sector_visible:
        material.set_shader_parameter("watch_pose",Vector4(guard.origin.x,guard.origin.y,guard.forward.x,guard.forward.y))
        material.set_shader_parameter("watch_shape",Vector3(guard.HALF_ANGLE,guard.CLOSE,guard.REACH))
        material.set_shader_parameter("watch_ranges",guard.lengths)
        material.set_shader_parameter("watch_ink",Color("ff5236") if sight.watched else Color("ffcf78") if sight.concealed else Color("ff9561"))
    for p in region.exits:
        var top:=Vector3(p.x,region.height_at(p)+2.45,p.y)
        if not camera.is_position_behind(top) and player.distance_to(p)<14.:
            exit_labels.append(camera.unproject_position(top))
    if not inspecting: return
    for patrol:Dictionary in March.Places.PATROLS:
        if patrol.id!=march.hostile.id: _trail(camera,region,sight,patrol,march.clock)
    for mark in march.hunt.prints:
        _mark(camera,region,sight,march.hunt.pos,Vector2(mark.x,mark.y),Vector2.from_angle(mark.z),maxf(0.,march.clock-mark.w))

func _trail(camera:Camera3D,region:Region,sight:Sight,patrol:Dictionary,clock:float) -> void:
    # 每条往返路径按等距落点取样。回头时同一位置仅保留最新脚印。
    var units:float=patrol.a.distance_to(patrol.b)
    var count:=maxi(1,roundi(units/SPACING))
    var leg:float=patrol.seconds
    var now:=March.at(patrol,clock)
    for n in count:
        var forward_time:=leg*(n+.5)/count
        var back_time:=2.*leg-forward_time
        var age:=minf(fposmod(clock-forward_time,2.*leg),fposmod(clock-back_time,2.*leg))
        if age>clock or age>TRACK_LIFE: continue
        var stamp:=clock-age
        var p:=March.at(patrol,stamp)
        _mark(camera,region,sight,now,p,March.heading(patrol,stamp),age)

func _mark(camera:Camera3D,region:Region,sight:Sight,now:Vector2,p:Vector2,direction:Vector2,age:float) -> void:
    if not sight.sees(p) or age>TRACK_LIFE: return
    if sight.sees(now) and p.distance_squared_to(now)<1.: return
    var world:=Vector3(p.x,region.height_at(p)+.08,p.y)
    if camera.is_position_behind(world): return
    var pos:=camera.unproject_position(world)
    var ahead:=camera.unproject_position(world+Vector3(direction.x,0.,direction.y))
    var axis:=(ahead-pos).normalized()
    marks.append(Vector4(pos.x,pos.y,axis.x,axis.y))
    ages.append(age)
