extends Node2D
## Original two-beat rose wake. All positions are sampled from absolute clip time.
const INK := Color("#410819")
const RED := Color("#bd0022")
const LIGHT := Color("#ec122d")


const STEPS := 24
var _pool: Array[Polygon2D] = []
var _used := 0
var _petal := PackedVector2Array([Vector2(-.58,.06),Vector2(-.21,-.32),Vector2(.16,-.39),
    Vector2(.43,-.28),Vector2(.51,-.09),Vector2(.35,-.03),Vector2(.48,.1),
    Vector2(.21,.31),Vector2(-.12,.29)])
var _fold := PackedVector2Array([Vector2(-.54,.06),Vector2(.35,-.03),Vector2(.48,.1),
    Vector2(.21,.31),Vector2(-.12,.29)])

# The cloth follows the current cape socket. Only the detached particles retain
# their emission position. The short second dash has its own, shorter wake.
func sample(tick: float, motion: RubyPetalBurst) -> void:
    _used = 0
    if motion != null and motion.is_reaper():
        _reaper(tick,motion)
    elif motion != null and motion.is_red_dance():
        _red_dance(tick, motion)
    elif motion != null and motion.is_dance():
        _dance(tick,motion)
    elif motion != null and motion.is_flow():
        _pass(tick, motion, 60, 90, 102, 148)
        _vortex(tick, motion)
        _crosscut(tick, motion)
    for i: int in range(_used, _pool.size()):
        _pool[i].hide()
    visible = _used > 0

# The rear of the wake rolls up after the cape passes. Each cross section
# expands in place, then sheds its petals as the gust passes the target.
func _vortex(t: float, motion: RubyPetalBurst) -> void:
    if t < 90 or t >= 129:
        return
    var now := motion.offset_at_tick(t)
    for i: int in 6:
        var birth := 90.0 + i * 1.6
        var age := t - birth
        if age < 0 or age >= 29:
            continue
        var opacity := smoothstep(0, 5, age) * (1.0 - smoothstep(13, 29, age))
        var center := motion.offset_at_tick(birth) - now + Vector2(2.6 * age - 19, -30 - age * .54)
        var radius := 13.0 + 30.0 * smoothstep(0, 19, age)
        var phase := age * .32 - i * .9
        for j: int in 2:
            var angle := phase + PI * j
            var outer := PackedVector2Array()
            var inner := PackedVector2Array()
            for k: int in 13:
                var u := k / 12.0
                var a := angle + 2.55 * u
                var axis := Vector2(.36 * cos(a) - .2 * sin(a), sin(a))
                var width := 3.6 * sin(PI * u)
                outer.append(axis * (radius + width))
                inner.append(axis * (radius - width))
            inner.reverse()
            outer.append_array(inner)
            var shade := Color("#fff4db") if j == 0 else Color("#c01536")
            _piece(outer, Color(shade, opacity * .72), 8 if cos(angle + 1.27) > 0 else -6, center)
        for j: int in 5:
            var a := phase + TAU * j / 5.0
            var offset := Vector2(.42 * cos(a) - .22 * sin(a), sin(a)) * (radius + 7 * sin(i+j))
            _leaf(center + offset, a + PI/2, 7 + j, opacity, i+j)

# The slash remains in world space after Ruby has passed the dummy.
func _crosscut(t: float, motion: RubyPetalBurst) -> void:
    if t < 90 or t >= 195:
        return
    var beats := motion.contact_ticks()
    var now := motion.offset_at_tick(t)
    var center := motion.offset_at_tick(beats[0]) - now + Vector2(0, -31)
    var blade := PackedVector2Array([Vector2(-1,0), Vector2(-0.12,-1), Vector2(1,0), Vector2(0.13,1)])
    var angles := [-0.82, 0.18, -1.2, 0.85, -0.27, 1.42, 0.41, -0.95]
    for i: int in beats.size():
        var age := t - beats[i]
        if age < 0 or age >= 10:
            continue
        var power := 1.0 - smoothstep(1,10,age)
        var point := center + Vector2(sin(i*4.1)*7,cos(i*2.4)*9)
        var span := (90.0 if i == 7 else 64.0) * (0.63+0.37*smoothstep(0,3,age))
        var angle: float = angles[i]
        _piece(_petal, Color(0.16,0.14,0.66,0.55*power), 151,point,angle,Vector2(65,54)*power)
        for j: int in 6:
            var ray := Vector2.from_angle(angle+j*TAU/6)
            _piece(blade,Color(0.45,0.87,1,power),152,point+ray*(10+age*4),ray.angle(),Vector2(15,2)*power)
        _piece(blade,Color(1,0.02,0.27,power),153,point,angle,Vector2(span,10*power))
        _piece(blade,Color(1,0.65,0.95,power),154,point,angle,Vector2(span*.94,6*power))
        _piece(blade,Color(1,1,1,power),155,point,angle,Vector2(span*.9,3*power))
        _piece(blade,Color(1,1,1,power),155,point,angle+PI/2,Vector2(29,4)*power)
    for i: int in 34:
        var u := (t - 96 - i*1.9)/35.0
        if u <= 0 or u >= 1:
            continue
        var phase := i*2.4
        var p := center + Vector2(cos(phase)*u*75, sin(phase)*u*44+44*u*u-35*u)
        _leaf(p,phase+u*5,7+i%6,1-smoothstep(.5,1,u),i)
    for i: int in 6:
        var progress := (t-91-i*2)/19.0
        if progress > 0 and progress < 1:
            var p := Vector2(25+progress*204,-12-i*11)-now
            _piece(blade,Color(1,.13,.2,.8*sin(PI*progress)), -2,p,0.0,Vector2(84,2))
            _piece(blade,Color(1,.95,.9,sin(PI*progress)), -1,p,0.0,Vector2(71,.8))

func _pass(t: float, motion: RubyPetalBurst, start: int, launch: int, stop: int, end: int) -> void:
    if t < start or t >= end:
        return
    var now := motion.offset_at_tick(t)
    var anchor := to_local(motion.cape.global_position)
    var charge := smoothstep(start, launch, t)
    var release := smoothstep(stop-1, stop+10, t)
    var power := smoothstep(start, start+11, t) * (1-release)
    var distance := now.distance_to(motion.offset_at_tick(launch))
    var reach := (27.0+30*charge+minf(distance*0.86,112.0)) * (1-release)
    if power > 0.02:
        _mantle(anchor, reach, power, t, charge)
    # The outer pieces shear off the trailing edge rather than orbiting the head.
    for i: int in 32:
        var born := lerpf(start+3,stop,float(i)/31.0)
        var age := t-born
        var life := minf(end-born,17.0+9.0*sin(i*2.4))
        if age < 0 or age >= life:
            continue
        var u := age/life
        var seed_angle := i*2.4
        var origin := motion.offset_at_tick(born)-now
        var drift := minf(1.0,(born-start)/20.0)
        var x := -18.0 - drift*(11.0+10.0*sin(seed_angle)) - u*33.0
        var y := -19.0 - 12.0*drift + (8.0+24.0*u)*cos(seed_angle) + 13.0*u*u
        var alpha := smoothstep(0,0.16,u)*(1-smoothstep(0.58,1,u))
        _leaf(origin+Vector2(x,y), seed_angle+u*3, 8+i%7, alpha, i)
    if t >= launch:
        _slipstream(t,motion,launch,stop,end,now)

func _mantle(anchor: Vector2, reach: float, power: float, t: float, charge: float) -> void:
    for layer: int in 3:
        var path := PackedVector2Array()
        var normals := PackedVector2Array()
        for i: int in range(STEPS+1):
            var f := float(i)/STEPS
            var wave := sin(0.32*t - f*7.2)
            var lift := (8.0+9.0*charge)*sin(f*2.32)
            var depth := f*(1.0-0.1*layer)
            var y := -lift + wave*(1.2+4.2*f) + (layer-1)*f*9.0
            path.append(anchor + Vector2(-depth*reach, y))
            var width := (8.0+6.0*charge)*(0.6+0.4*sin(PI*f))*(1.0-smoothstep(0.65,1,f))
            normals.append(Vector2.DOWN*width*power)
        for shade: int in 2:
            var shape := PackedVector2Array()
            for i: int in range(STEPS+1):
                shape.append(path[i]-normals[i]*(1.0-0.12*shade))
            for i: int in range(STEPS-1,-1,-1):
                shape.append(path[i]+normals[i]*(1.0-0.55*shade))
            var shade_color: Color = [INK,Color("#95001c"),RED,Color("#b6001f")][layer+shade]
            _piece(shape,Color(shade_color,power),-3)

func _slipstream(t: float, motion: RubyPetalBurst, launch: int, stop: int, end: int, now: Vector2) -> void:
    # Each eddy grows only after the runner has passed this point.
    for i: int in 10:
        var born := lerpf(launch,stop,float(i)/10.0)
        var u := (t-born)/minf(37.0,end-born)
        if u <= 0 or u >= 1:
            continue
        var alpha := smoothstep(0,0.23,u)*(1.0-smoothstep(0.47,1,u))
        var source := motion.offset_at_tick(born)-now
        var center := source + Vector2(37*u, -4-24*u)
        for j: int in 3:
            var phase := i*2.4+j*2.09+u*5.5
            var offset := Vector2(cos(phase)*16,sin(phase)*38)*sqrt(u)
            var p := center+offset
            if j==0:
                _leaf(p,phase+1.3,8+i%6,alpha,i)
            else:
                _piece(_petal,Color("#9b765d",0.74*alpha),-4,p,phase,Vector2(5,3))
        var dust := Color("#e4ceb0",0.34*alpha)
        _piece(_petal,dust,-5,center+Vector2(-5,5),-0.38,Vector2(36,17)*sqrt(u))

func _piece(shape: PackedVector2Array, color: Color, z: int, pos := Vector2.ZERO,
        rot := 0.0, size := Vector2.ONE) -> void:
    if color.a < 0.015:
        return
    if _used == _pool.size():
        var node := Polygon2D.new()
        node.name = "Rose%d" % _used
        node.z_as_relative = false
        add_child(node)
        _pool.append(node)
    var part := _pool[_used]
    _used += 1
    part.polygon = shape
    part.transform = Transform2D(rot, size, 0, pos)
    part.color = color
    part.z_index = z
    part.show()

func _leaf(p: Vector2, a: float, size: float, alpha: float, index: int) -> void:
    if alpha < 0.025:
        return
    var scale_xy := Vector2(1.0,0.35+0.65*absf(cos(a*1.6))) * size * (0.54+0.46*alpha)
    var z := 12 if absf(p.x)>21 and index%3==0 else -1
    _piece(_petal, Color(INK,alpha), z,p,a,scale_xy)
    _piece(_petal, Color(RED if index%3 else LIGHT,alpha), z,p,a,scale_xy*0.84)
    _piece(_fold, Color(LIGHT if index%3 else RED,alpha*0.86), z,p,a,scale_xy*0.78)

# Full storm + conditional finale played consecutively for inspection. Petals
# detach at the blade's sampled position, so seeking never needs a previous draw.
func _dance(t: float, motion: RubyPetalBurst) -> void:
    var now := motion.offset_at_tick(t)
    for wave: int in 3:
        var age := t - (72 + wave * 21)
        if age <= 0 or age >= 36:
            continue
        for i: int in 20:
            var u := (age-i*0.32)/29.0
            if u <= 0 or u >= 1:
                continue
            var phase := i*2.39996+u*TAU+wave
            var p := Vector2(lerpf(-67,93,u), -24+sin(phase)*25-11*sin(PI*u))
            _leaf(p, phase+u*2, 7+i%6, sin(PI*u), i)
    var anchor := motion.weapon.get_node("Pose/Mechanism/MovingScythePart/BigScythPart/FrontScytheParts/BotFronBlade2") as Node2D
    var local_edge := motion.holding_bone.to_local(anchor.global_position)
    var basis := global_transform.affine_inverse() * motion.skeleton.global_transform
    var clip := motion.player.get_animation(RubyPetalBurst.DANCE)
    var pos_track := clip.find_track(^"Sword:position", Animation.TYPE_VALUE)
    var rot_track := clip.find_track(^"Sword:rotation", Animation.TYPE_VALUE)
    var fps := float(clip.get_meta(&"source_fps"))
    for born: int in range(maxi(0, floori(t)-22),floori(t)+1):
        var age := t-born
        var heading: float = clip.value_track_interpolate(rot_track, born/fps)
        var prev: float = clip.value_track_interpolate(rot_track, maxi(0,born-1)/fps)
        if absf(heading-prev) < 0.09:
            continue
        var origin: Vector2 = clip.value_track_interpolate(pos_track,born/fps)
        var radial := (local_edge * motion.holding_bone.scale).rotated(heading)
        var world := basis * (origin + radial) + motion.offset_at_tick(born) - now
        var tangent := radial.normalized().orthogonal() * signf(prev-heading)
        var u := age/22.0
        var drift := tangent*age*0.88 + Vector2(0,14*u*u)
        _leaf(world + drift, heading+u*3, 8+born%5, 1-smoothstep(0.14,1,u), born)
    # A short fan follows the hand's forward extension, then falls away.
    for i: int in 20:
        var u := (t-193-i*0.34)/32.0
        if u <= 0 or u >= 1:
            continue
        var a := sin(i*2.4)*0.64
        var reach: float = 18+(54+i%6*4)*(1-pow(1-u,3))
        var p := Vector2(0,-25)+Vector2.from_angle(a)*reach+Vector2(0,15*u*u)
        _leaf(p,a+u*4,9+i%6,sin(PI*u),i)

# 用同一条骨骼轨迹回采刀刃，拖尾与命中不依赖播放方向。
func _red_dance(t: float, motion: RubyPetalBurst) -> void:
    var clip := motion.player.get_animation(RubyPetalBurst.RED_DANCE)
    var edge := motion.weapon.get_node("Pose/Mechanism/MovingScythePart/BigScythPart/FrontScytheParts/BotFronBlade2") as Node2D
    var local := motion.holding_bone.to_local(edge.global_position) * motion.holding_bone.scale
    var basis := global_transform.affine_inverse() * motion.skeleton.global_transform
    var position_track := clip.find_track(^"Sword:position", Animation.TYPE_VALUE)
    var angle_track := clip.find_track(^"Sword:rotation", Animation.TYPE_VALUE)
    var fps := float(clip.get_meta(&"source_fps"))
    var contacts := motion.contact_ticks()
    # 回旋段连续扫过半圈以上，拖尾不会在两次接触之间断开。
    var fade := smoothstep(17,32,t)*(1.0-smoothstep(160,181,t))
    if fade > 0.02:
        var span := 21.0
        var last_outer := Vector2.ZERO
        var last_inner := Vector2.ZERO
        for i: int in 33:
            var u := i / 32.0
            var born := t - span * (1.0-u)
            var heading: float = clip.value_track_interpolate(angle_track, born/fps)
            var origin: Vector2 = clip.value_track_interpolate(position_track, born/fps)
            var radial := local.rotated(heading)
            var center := basis*(origin+radial) + motion.offset_at_tick(born)-motion.offset_at_tick(t)
            var width := 5.5*sin(PI*u*0.9)
            var normal := basis.basis_xform(radial).normalized()
            var outer := center + normal*width
            var inner := center - normal*width
            if i > 0:
                var strip := PackedVector2Array([last_outer,outer,inner,last_inner])
                if i == 1:
                    strip.resize(3)
                if not Geometry2D.triangulate_polygon(strip).is_empty():
                    _piece(strip,Color(RED.lerp(LIGHT,u),fade*(0.3+0.65*u)),6)
            last_outer = outer
            last_inner = inner
    for hit: int in contacts:
        var finish := hit == contacts[-1]
        var age := t - hit
        if age < (-3 if finish else 0) or age > 34:
            continue
        var contact_angle: float = clip.value_track_interpolate(angle_track,hit/fps)
        var grip: Vector2 = clip.value_track_interpolate(position_track,hit/fps)
        var impact := basis*(grip+local.rotated(contact_angle))+motion.offset_at_tick(hit)-motion.offset_at_tick(t)
        if finish:
            var flash_tick := roundf(motion.finisher_shots()[0] * fps)
            _cut_flash(impact, t-flash_tick, age)
            if age < 0:
                continue
        for i: int in (22 if finish else 6):
            var u := (age-i*0.35)/(24.0+i%6)
            if u <= 0 or u >= 1:
                continue
            var phase := i*2.4+hit
            var travel := Vector2(12+cos(phase)*23,-22+sin(phase)*23)*(1.0 if not finish else 1.4)
            if finish:
                travel = Vector2(17+sin(phase)*32, -28-absf(cos(phase))*36)
            var p := impact+travel*(2*u-u*u)+Vector2.DOWN*34*u*u
            _leaf(p,phase+5*u,7+i%5,sin(PI*sqrt(u)),i)

# 闪光只覆盖接触点。红色碎瓣沿用同一世界坐标，不随角色退回。
func _cut_flash(impact: Vector2, since_flash: float, age: float) -> void:
    if since_flash >= 0 and since_flash < 4:
        var ring := PackedVector2Array()
        for i: int in 24:
            ring.append(Vector2.from_angle(TAU*i/24.0))
        var pulse := 1.0 - smoothstep(0.6, 4.0, since_flash)
        var center := impact + Vector2(4,-4)
        for i: int in range(12,0,-1):
            var radius := (11.0 + i*2.2) * (0.65 + 0.35*pulse)
            var hot := Color.WHITE.lerp(Color("#ff6243"),smoothstep(5,12,i))
            _piece(ring,Color(hot,pulse*lerpf(0.42,0.025,i/12.0)),160,center,0,Vector2.ONE*radius)
    if age >= 0 and age < 7:
        var fade := 1.0 - smoothstep(1,7,age)
        var stroke := PackedVector2Array([Vector2(-1,0), Vector2(-0.1,-1),Vector2(1,0),Vector2(0,1)])
        var center := impact + Vector2(-age*1.7,age*0.6)
        _piece(stroke, Color(RED,0.88*fade),154,center,-0.18,Vector2(41,4)*fade)
        _piece(stroke, Color.WHITE,155,center,-0.18,Vector2(30,1.25)*fade)
        _piece(stroke, Color(Color.WHITE,fade),156,center,-1.16,Vector2(29,1.5)*fade)

# Red Reaper 的场景效果以假人所在位置为中心，拖动进度时不累积粒子。
func _reaper(t: float, motion: RubyPetalBurst) -> void:
    var focus := Vector2(134,0)-motion.offset_at_tick(t)
    var sky := smoothstep(140,156,t)*(1.0-smoothstep(348,357,t))
    var stage := PackedVector2Array([Vector2(-198,-195),Vector2(121,-195),Vector2(121,58),Vector2(-198,58)])
    if sky > 0.01:
        _piece(stage,Color(Color("#16203e"),sky),-30,focus)
        var moon := focus+Vector2(0,-97)
        var disk := PackedVector2Array()
        for i: int in 48:
            disk.append(Vector2.from_angle(TAU*i/48.0))
        for i: int in range(4,-1,-1):
            _piece(disk,Color(Color("#fff5d9"),sky*(1.0 if i == 0 else 0.07)),-27,moon,0,Vector2.ONE*(58+i*4))
        for i: int in 34:
            var p := focus+Vector2(-192+(i*83)%305,-188+(i*29)%149)
            var brightness := 0.65 + 0.32*sin(t*0.08+i)
            _piece(_petal,Color(Color("#f9eca9"),brightness*sky),-29,p,0,Vector2.ONE*(1.4+i%3))
        # 月下远景，边缘高，中央留出轮廓。
        for j: int in 2:
            var ridge := PackedVector2Array([Vector2(-198,58)])
            for i: int in 30:
                var x := -198.0+11*i
                ridge.append(Vector2(x,-5-absf(x)*0.16+10*sin(i*1.5+j)+j*19))
            ridge.append(Vector2(121,58))
            _piece(ridge,Color(Color("#414b71") if j==0 else Color("#252840"),sky),-24+j,focus)
    if t >= 136 and t < 162:
        _piece(stage,Color(Color.WHITE,smoothstep(136,142,t)*(1.0-smoothstep(142,162,t))),170,focus)
    if t >= 75 and t <= 117:
        for i: int in 15:
            var age := t-75-i*1.35
            if age > 0 and age < 20:
                var origin := motion.offset_at_tick(t-age)-motion.offset_at_tick(t)
                var h := -54+2.35*i+sin(i*2.4)*12
                _leaf(origin+Vector2(-age,h+age*0.32),i+age*0.2,9+i%6,sin(PI*age/20),i)
    for hit: int in motion.contact_ticks():
        var age := t-hit
        if age < 0 or age > 35:
            continue
        if age < 7:
            _cut_flash(focus+Vector2(0,-19),age,age)
        for i: int in (23 if hit==285 else 8):
            var u := (age-i*0.19)/28.0
            if u <= 0 or u >= 1:
                continue
            var drift := Vector2(52*cos(i*2.4),-45+24*sin(i*2.4))
            _leaf(focus+Vector2(0,-19+42*u*u)+drift*(2*u-u*u),i+5*u,10+i%5,sin(PI*sqrt(u)),i)
    _reaper_streaks(t,focus)
    _reaper_wipe(t,focus)

func _reaper_streaks(t: float, focus: Vector2) -> void:
    var streak := PackedVector2Array([Vector2(-1,0),Vector2(-0.2,-1),Vector2(1,0),Vector2(0,1)])
    # MOD 特效时钟独立于人物。十次空中闪光，最后一次间隔较长。
    for i: int in 10:
        var age := t-202-(258 if i==9 else i*25)
        if age < 0 or age >= 10:
            continue
        var u := age/10.0
        var p := focus+Vector2((1 if i%2==0 else -1)*(29+7*(i%3)),-115+92*u)
        var angle := 1.57+(0.31 if i%2==0 else -0.31)
        _piece(streak,Color(RED,1-u),8,p,angle,Vector2(30,4))
        _piece(streak,Color(Color.WHITE,1-u),9,p,angle,Vector2(23,1.5))
    if t >= 281 and t < 301:
        var f := smoothstep(281,285,t)*(1-smoothstep(286,301,t))
        for i: int in 3:
            var size := Vector2(113-i*9,13-i*5)*f
            var tint: Color = [INK,LIGHT,Color.WHITE][i]
            _piece(streak,Color(tint,f),155+i,focus+Vector2(0,-65),-1.08,size)

func _reaper_wipe(t: float, focus: Vector2) -> void:
    if t < 319 or t >= 431:
        return
    var fill := smoothstep(319,361,t)*(1.0-smoothstep(386,414,t))
    for side: int in [-1,1]:
        var x := -38.5+side*159.5
        var edge := x-side*fill*189.0
        if fill > 0.01:
            var curtain := PackedVector2Array([Vector2(x,58),Vector2(x,-195)])
            for i: int in 24:
                curtain.append(Vector2(edge+minf(fill*110,16)*sin(i*1.3+t*0.15),-195+11*i))
            _piece(curtain,Color("#990b29") if side<0 else Color("#bf0e2a"),171,focus)
        for i: int in 26:
            var u := (t-319-(i*13)%65)/43.0
            if u <= 0 or u >= 1:
                continue
            var p := focus+Vector2(x-side*282*u,-154+(i*67)%181+21*sin(i+u*6))
            var a := side*u*4+i
            var size := Vector2(1,0.45+0.42*absf(sin(a)))*(17+i%18)
            var alpha := sin(PI*u)
            _piece(_petal,Color(LIGHT if i%2 else RED,alpha),172,p,a,size)
            _piece(_fold,Color(INK,0.4*alpha),173,p,a,size)
