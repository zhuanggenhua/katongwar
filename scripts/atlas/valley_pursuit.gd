extends RefCounted
## 地图上的一次追踪。只接收侦察确认的目标，不读取玩家节点、目的地或未来路径。
const Routes:=preload("res://scripts/atlas/routes.gd")
const Terrain:=preload("res://scripts/atlas/valley_terrain.gd")
enum State { PATROL, CHASE, SEARCH, RETURN }
const NOTICE:=1.6
const SCAN_TIME:=2.6
const MAX_OUT:=12.
const RECOVER:=3.
const REPLAN:=.35
const FOOT_STEP:=1.35
const TRAIL_LIFE:=6.
var state:=State.PATROL
var pos:=Vector2.INF
var facing:=Vector2.UP
var last_seen:=Vector2.INF
var home:=Vector2.INF
var attention:=0.
var delay:=0.
var _departed:=0.
var _repath:=0.
var _scan:=0.
var _lost:=0.
var _look:=Vector2.UP
var _until:=0.
var _waypoints:=PackedVector2Array()
var _next:=0
var _goal:=Vector2.INF
var prints:Array[Vector4]=[] # x, z, 方向角，行军时间
var _stride:=0.
var walking:=true

func _route(nav:Routes,goal:Vector2) -> void:
    _goal=goal
    # 转向时先走完当前小段，避免寻路把半格上的队伍拉回上一格。
    var start:=_waypoints[_next] if _next<_waypoints.size() else pos
    _waypoints=nav.route(start,goal)
    if start!=pos and not _waypoints.is_empty(): _waypoints.insert(0,start)
    _next=0
    _repath=REPLAN
    if state==State.RETURN and not _waypoints.is_empty() and _waypoints[-1]!=home:
        _waypoints.append(home)

func _back(nav:Routes) -> void:
    state=State.RETURN
    last_seen=Vector2.INF
    _route(nav,home)

func _walk(nav:Routes,dt:float) -> void:
    while dt>0. and _next<_waypoints.size():
        var target:=_waypoints[_next]
        var speed:=nav.terrain.speed_to(target)*(.76 if state==State.CHASE else .62)
        var distance:=pos.distance_to(target)
        if distance>.0001: facing=pos.direction_to(target)
        pos=pos.move_toward(target,speed*dt)
        dt-=distance/speed
        if pos!=target: break
        _next+=1

func _track(old:Vector2,clock:float,dt:float) -> void:
    while not prints.is_empty() and clock-prints[0].w>TRAIL_LIFE: prints.pop_front()
    if not old.is_finite() or dt<=0.: return
    var travelled:=old.distance_to(pos)
    walking=travelled>.00001
    if not walking: return
    _stride+=travelled
    if _stride>=FOOT_STEP:
        _stride-=FOOT_STEP
        var axis:=old.direction_to(pos)
        var p:=pos-axis*_stride
        prints.append(Vector4(p.x,p.y,axis.angle(),clock-dt*_stride/travelled))

# 每次移动后由外层重算视野，再传入这次确实看见的坐标。
func advance(nav:Routes,clock:float,dt:float,patrol_pos:Vector2,patrol_heading:Vector2) -> void:
    var old:=pos
    if state==State.PATROL:
        pos=patrol_pos
        facing=patrol_heading
    elif dt>0.:
        _repath-=dt
        _walk(nav,dt)
        if state==State.CHASE and pos.distance_to(last_seen)>.01:
            facing=pos.direction_to(last_seen)
        if _next>=_waypoints.size():
            if state==State.SEARCH:
                if _scan==0.: _look=facing
                _scan+=dt
                facing=_look.rotated(TAU*_scan/SCAN_TIME)
                if _scan>=SCAN_TIME: _back(nav)
            elif state==State.RETURN and pos.is_equal_approx(home):
                delay+=clock-_departed
                state=State.PATROL
                _until=clock+RECOVER
    _track(old,clock,dt)

func let_pass(clock:float) -> void:
    attention=0.
    _until=clock+RECOVER

func observe(nav:Routes,clock:float,dt:float,seen:Vector2,reach:float) -> bool:
    if dt<=0. or state==State.RETURN or clock<_until: return false
    if state==State.PATROL:
        attention=attention+dt if seen.is_finite() else 0.
        if attention+.000001<NOTICE: return false
        attention=0.
        home=pos
        _departed=clock
    elif clock-_departed>=MAX_OUT:
        _back(nav)
        return false
    if seen.is_finite():
        if seen.distance_to(pos)<=reach:
            _back(nav)
            return true
        _lost=0.
        last_seen=seen
        var acquired:=state!=State.CHASE
        state=State.CHASE
        if acquired or (_repath<=0. and Terrain.cell(seen)!=Terrain.cell(_goal)):
            _route(nav,seen)
        if _waypoints.is_empty(): _back(nav)
    elif state==State.CHASE:
        _lost+=dt
        if _lost<.3: return false
        state=State.SEARCH
        _scan=0.
        if Terrain.cell(last_seen)!=Terrain.cell(_goal): _route(nav,last_seen)
    return false
