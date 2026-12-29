extends RefCounted
## 大厅跟随镜头。地面坐标以门为南，始终朝北，避免转身时点击方向反转。
const G:=preload("res://scripts/atlas/guild_plan.gd")

static func follow(camera: Camera3D, focus: Vector3, zoom: float) -> void:
    var upstairs:=smoothstep(0.,G.RAIL_LEVEL,focus.y)
    var progress:=smoothstep(0.,8.5,G.ENTRY.y-focus.z)
    # 走入两排桌席之间时抬高视线，越过近侧坐席。门厅和楼梯沿用原高度。
    var seating:=smoothstep(G.AXIS+3.,G.DINING.position.x+1.,focus.x)
    progress=maxf(progress,.71*seating)
    var distance:=lerpf(4.16,6.36,progress)*zoom
    var height:=lerpf(2.91,5.85,progress)*sqrt(zoom)
    var y:=minf(G.FLOOR+G.TIE-.64,G.FLOOR+focus.y+lerpf(height,2.83,upstairs))
    var z:=minf(focus.z+lerpf(distance,4.25*zoom,upstairs),G.FRONT+2.2)
    var near_desk:=smoothstep(G.EDGE+4.,G.EDGE-.75,focus.z)*(1.-upstairs)
    y=lerpf(y,G.FLOOR+3.24,near_desk)
    # 侧席处限制横移，避免视线越过外墙。上层从回廊朝桌面看。
    var margin:=maxf(.72,(z-G.FRONT+.33)*1.38)
    var x:=clampf(focus.x,G.WEST+margin,G.EAST-margin)
    # 近距离面谈时从桌角斜看，避免队长遮住接待者。
    var office:=upstairs*(1.-smoothstep(G.OFFICE_FRONT-.3,G.OFFICE_FRONT+1.,focus.z))
    if focus.x<G.PARTITION:
        x=lerpf(x,clampf(focus.x+2.16,G.WEST+1.,G.PARTITION-.50),office)
    var board:=1.-smoothstep(.5,3.5,Vector2(focus.x,focus.z).distance_to(G.STOPS.notices[1]))
    x+=board*2.4*(1.-upstairs)
    var angle:=atan2(focus.x-x,maxf(2.,z-focus.z))
    camera.position=Vector3(x,y,z)
    camera.fov=lerpf(76.,64.,maxf(progress,upstairs))+(zoom-1.)*6.
    var pitch:=atan2(y-G.FLOOR-focus.y,maxf(1.6,Vector2(focus.x-x,z-focus.z).length()))
    var lead:=lerpf(25.,12.,progress)
    camera.rotation=Vector3(-maxf(.095,pitch-deg_to_rad(lerpf(lead,14.,upstairs))),-angle,0.)

static func converse(camera: Camera3D, foot: Vector3, office: bool) -> void:
    var aim:=foot+Vector3(0,.92,0)
    camera.fov=50.
    camera.position=aim+(Vector3(1.31,.65,3.24) if office else Vector3(G.BAY*.50,.74,4.42))
    camera.look_at(aim+Vector3(.22 if office else .46,-.22,0.))

static func plan(camera: Camera3D, fov: float, upper:=false) -> void:
    var focus:=Vector3(G.AXIS,2.15,G.MID)
    if upper:
        focus=Vector3(G.AXIS,4.9,G.BACK+5.15)
        camera.fov=46.
        camera.position=focus+Vector3(.0,17.,12.8)
        camera.look_at(focus)
        return
    camera.fov=fov
    camera.position=focus+Vector3(4.,25.7,22.5)
    camera.look_at(focus)

