extends RefCounted
## 只依赖河谷坐标和行军时间。镜头、帧率、角色动画不改变交会结果。
const Places:=preload("res://scripts/atlas/places.gd")
const Routes:=preload("res://scripts/atlas/routes.gd")
const Terrain:=preload("res://scripts/atlas/valley_terrain.gd")
const Watch:=preload("res://scripts/atlas/valley_watch.gd")
const Pursuit:=preload("res://scripts/atlas/valley_pursuit.gd")
var hunt:=Pursuit.new()
var terrain:Terrain
var scouting:=false
var shortest:=false
var detouring:=false
const REACH:=1.9
const WAIT_STEP:=.1
var clock:=0.
var paused:=false
var rate:=1.
var contacts:=0
var choosing:=false
var danger:=Vector2.INF
var bypass:=PackedVector2Array()
var bypass_seconds:=0.
var wait_seconds:=0.
var remaining:=0.
var holding:=0.
var label: String
var hostile: Dictionary
var _meet_in:=INF
var _let_pass:=0.

func _init() -> void:
    for patrol: Dictionary in Places.PATROLS:
        if patrol.id=="outlaws": hostile=patrol

static func at(patrol: Dictionary, t: float) -> Vector2:
    var a: Vector2=patrol.a
    return a.lerp(patrol.b,pingpong(t/patrol.seconds,1.))

static func heading(patrol:Dictionary,t:float) -> Vector2:
    var direction:Vector2=patrol.a.direction_to(patrol.b)
    return direction if floori(t/patrol.seconds)%2==0 else -direction

func speed_to(q:Vector2) -> float:
    return terrain.speed_to(q) if terrain else Terrain.SPEED

func duration(start: Vector2, route: PackedVector2Array) -> float:
    var seconds:=0.
    for p: Vector2 in route:
        seconds+=start.distance_to(p)/speed_to(p)
        start=p
    return seconds

# 把玩家的一段直线按对方掉头时刻拆分，再求相对运动线段第一次入圈的时刻。
func _crossing(p: Vector2, q: Vector2, begin: float, span: float) -> float:
    if span<=0.: return INF
    begin-=hunt.delay
    var t:=0.
    var leg: float=hostile.seconds
    var velocity:=(q-p)/span
    while t<span:
        var turn:=(floorf((begin+t)/leg)+1.)*leg-begin
        if turn<=t+.000001: turn+=leg
        var stop:=minf(span,turn)
        var start:=at(hostile,begin+t)
        var relative:=p+velocity*t-start
        var drift:=velocity*(stop-t)-(at(hostile,begin+stop)-start)
        var c:=relative.length_squared()-REACH*REACH
        if c<=0.: return t
        var a:=drift.length_squared()
        var b:=relative.dot(drift)
        var disc:=b*b-a*c
        if a>.0000001 and b<0. and disc>=0.:
            var fraction:=(-b-sqrt(disc))/a
            if fraction<=1.: return t+(stop-t)*fraction
        t=stop
    return INF

func _first_hit(p: Vector2, route: PackedVector2Array, departure: float) -> float:
    var t:=0.
    for q: Vector2 in route:
        var span:=p.distance_to(q)/speed_to(q)
        var hit:=_crossing(p,q,departure+t,span)
        if is_finite(hit): return t+hit
        p=q
        t+=span
    return INF

# 原地让行只消耗时间。查不到安全出发窗口时不提供等待选项。
func _delay(p: Vector2, route: PackedVector2Array, departure: float, after_contact:=false) -> float:
    for n in range(1,ceili(2.*hostile.seconds/WAIT_STEP)+1):
        var delay:=n*WAIT_STEP
        # 预计安全等待时连原地停留也需安全。已接触后的让行单独计算。
        if not after_contact and is_finite(_crossing(p,p,departure,delay)): return INF
        if not is_finite(_first_hit(p,route,departure+delay)): return delay
    return INF

func clear() -> void:
    scouting=false
    shortest=false
    detouring=false
    choosing=false
    danger=Vector2.INF
    remaining=0.
    holding=0.
    _meet_in=INF
    _let_pass=0.
    wait_seconds=0.
    bypass=PackedVector2Array()
    bypass_seconds=0.
    label=""

func plan(p: Vector2, route: PackedVector2Array, key: String, nav: Routes, spotted:=true, by_distance:=false) -> void:
    clear()
    terrain=nav.terrain
    shortest=by_distance
    label=Places.REGION[key][0] if Places.REGION.has(key) else "指定位置"
    remaining=duration(p,route)
    # 未侦察到时只计算地形耗时，首次发现时由区域重新评估剩余路线。
    scouting=not spotted
    if scouting or hunt.state!=Pursuit.State.PATROL: return
    _meet_in=_first_hit(p,route,clock)
    if not is_finite(_meet_in): return
    choosing=true
    wait_seconds=_delay(p,route,clock)
    # 绕行应避开巡逻线两侧的近身发现范围，给主动追击留出距离。
    bypass=nav.around(p,route[-1],hostile.a,hostile.b,Watch.CLOSE)
    if not bypass.is_empty():
        if is_finite(_first_hit(p,bypass,clock)): bypass.clear()
        else: bypass_seconds=duration(p,bypass)
    var elapsed:=0.
    for i in route.size():
        var span:=p.distance_to(route[i])/speed_to(route[i])
        if span>0. and elapsed+span>=_meet_in:
            danger=p.move_toward(route[i],(_meet_in-elapsed)*speed_to(route[i]))
            _let_pass=_delay(danger,route.slice(i),clock+_meet_in,true)
            return
        elapsed+=span
        p=route[i]

func choose(action: String, route: PackedVector2Array) -> PackedVector2Array:
    if not choosing: return route
    match action:
        "detour":
            if bypass.is_empty(): return route
            detouring=true
            route=bypass
            remaining=bypass_seconds
        "wait":
            if not is_finite(wait_seconds): return route
            holding=wait_seconds
        "direct":
            if not is_finite(_let_pass): return route
            choosing=false
            return route
        _: return route
    _meet_in=INF
    danger=Vector2.INF
    choosing=false
    return route

func advance_patrol(nav:Routes,seconds:float) -> void:
    var phase:=clock-hunt.delay
    var returning:=hunt.state==Pursuit.State.RETURN
    hunt.advance(nav,clock,seconds,at(hostile,phase),heading(hostile,phase))
    if returning and hunt.state==Pursuit.State.PATROL and remaining>0. and holding<=0.:
        scouting=true

func observe(nav:Routes,seconds:float,seen:Vector2) -> bool:
    var previous:=hunt.state
    var caught:=hunt.observe(nav,clock,seconds,seen,REACH)
    if previous==Pursuit.State.PATROL and hunt.state!=previous:
        # 离开巡逻线后作废原时刻表的交会，保留玩家已经选好的行军路线。
        _meet_in=INF
        danger=Vector2.INF
        holding=0.
        _let_pass=0.
        scouting=false
    if caught:
        contacts+=1
        if remaining>0.: holding=1.
    return caught

func route_name() -> String:
    return "绕行" if detouring else "最短" if shortest else "最快"

func contact_in() -> float:
    return _meet_in

func direct_seconds() -> float:
    return remaining+holding+(_let_pass if is_finite(_meet_in) else 0.)

## 返回本帧真正用于赶路的秒数。快速推进也逐个处理接触、让行、抵达。
func step(delta: float, traveling: bool) -> float:
    if paused or choosing: return 0.
    var budget:=delta*rate
    if not traveling:
        clock+=budget
        return 0.
    var movement:=0.
    while budget>0. and remaining>0.:
        if holding>0.:
            var spent:=minf(budget,holding)
            clock+=spent
            holding-=spent
            budget-=spent
            if budget<=0.: break
        var run:=minf(minf(remaining,budget),_meet_in)
        movement+=run
        clock+=run
        budget-=run
        remaining-=run
        _meet_in-=run
        if _meet_in<=0.:
            contacts+=1
            hunt.let_pass(clock+_let_pass)
            holding=_let_pass
            _meet_in=INF
            danger=Vector2.INF
    # 给最后一个微小网格段留出浮点误差，避免落点前停一步。
    return movement+.0001 if remaining==0. else movement
