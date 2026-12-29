extends RefCounted
## 接战后，后排在局部判断何时收步、跟随和靠向空肩。观察结果与碰撞解算分离。
const Man := preload("res://scripts/siege/fighter.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const INTERVAL := .10

class Pocket:
	var guide: Man
	var standing := 0
	var moving := 0
	var flow := 0.
	var shoulder := 0.
	var side := 0.
	var pressure := 0.

var _groups: Dictionary[Man,Pocket] = {}
var _scan := 0.
var _yielding: Dictionary[Man,Vector2] = {}
var _backoff := 0.
var _pitch: float
var _direction: float
var _free: bool

func _init(pitch: float,forward: float,free: bool) -> void:
	_pitch = pitch
	_direction = forward
	_free = free

# 从同一个物理步取样。邻域只在本队、本通道内建立，后排无权越过通道或替前排选敌。
func observe(units: Array[Man],engaged: bool,dt: float,front: Front = null) -> void:
	if not engaged:
		_groups.clear()
		_scan = 0.
		return
	_scan -= dt
	if _scan>0.: return
	_scan += INTERVAL
	var heads: Array[Man] = []
	for m in units:
		if m.hp<=0. or m.passed: continue
		var order := front.order(m) if front else null
		if not order or not order.passing: heads.append(m)
	for m in units:
		var depth := 0.
		for a in heads:
			if absf(a.pos.z-m.pos.z)<1.35*_pitch:
				depth = maxf(depth,(a.pos.x-m.pos.x)*_direction)
		if m.hp<=0. or m.passed or m.swing>=0. or depth<_pitch*1.4 or depth>_pitch*9.:
			_groups.erase(m)
			continue
		var group: Pocket = _groups.get(m)
		if not group:
			group = Pocket.new()
			_groups[m] = group
		_look(m,group,units)

func _look(m: Man,group: Pocket,units: Array[Man]) -> void:
	var ahead: Man
	var best := INF
	var flow := 0.
	var load_left := 0.
	var load_right := 0.
	group.standing = 0
	group.moving = 0
	for a in units:
		if a.hp<=0. or a.passed: continue
		var dx := (a.pos.x-m.pos.x)*_direction
		if dx<.28*_pitch or dx>2.7*_pitch: continue
		var dz := a.pos.z-m.pos.z
		if absf(dz)>1.63*_pitch: continue
		var v := a.velocity.x*_direction
		var stopped := a.swing>=0. or v<.42
		if stopped: group.standing += 1
		else:
			group.moving += 1
			flow += v
		var burden := (1. if stopped else .24)*(1.-dx/(_pitch*3.))
		if dz<-.32*_pitch: load_left += burden
		if dz>.32*_pitch: load_right += burden
		if absf(dz)>.74*_pitch: continue
		var score := dx+.64*absf(dz)
		if a==group.guide: score -= .26*_pitch
		if score<best:
			best = score
			ahead = a
	group.guide = ahead
	var total := group.standing+group.moving
	group.flow = lerpf(group.flow,flow/maxi(1,total),.55)
	# 邻近几人同时堵住才给后排留制动距离。前面只有一人探身时不启动整组。
	group.pressure = move_toward(group.pressure,clampf((group.standing-1.)/3.,0.,1.),.38)
	if not _free: return
	var shoulder := 0.
	if ahead and group.standing>=2:
		var difference := load_left-load_right
		if absf(difference)>.45:
			shoulder = signf(difference)
		elif group.side*difference>.12:
			shoulder = group.side
	group.side = shoulder
	group.shoulder = move_toward(group.shoulder,shoulder*.38*_pitch,.15)

# 净空始终由本帧真正的前兵决定。周围的人只能影响收步距离和起步时机。
func follow(m: Man,leader: Man,room: float,top: float,dt: float,support: bool) -> float:
	var info: Pocket = _groups.get(m)
	var pace := leader.velocity.x*_direction
	var slack := 0.
	if info and not support and room<_pitch:
		var pressure := info.pressure*(1.-smoothstep(.22,_pitch,room))
		slack = pressure*_pitch*(.13 if _free else .055)
		if pace>0.: pace = lerpf(pace,minf(pace,info.flow),.65*pressure)
	return m.response.follow(room-slack,pace,m.velocity.x*_direction,top,_pitch,dt,support)

func lateral(m: Man,normal: float,step: float) -> float:
	var info: Pocket = _groups.get(m)
	if not info or not info.guide or info.guide.hp<=0. or info.guide.passed: return normal
	if info.pressure<=.05: return normal
	var tail := info.guide.pos.z+info.shoulder
	var bias := minf(.89,info.pressure)
	if absf(step)<.001 and info.shoulder==0. and info.standing>=3: return m.pos.z
	return lerpf(normal,tail,bias)

func contains(m: Man) -> bool:
	return _groups.has(m)

# 门角卡住时，补位请求下一次重试之前先卸掉外围的侧压。
# 只呼叫紧贴本列外侧的待命者及其后一人，不移动正在接敌的前排。
func clear_corner(blocked: Array[Man],units: Array[Man],throat: float,outer: float,dt: float) -> void:
	_backoff = maxf(0.,_backoff-dt)
	if _backoff>0.: return
	_yielding.clear()
	for lead in blocked:
		if lead.pos.x<throat or lead.pos.x>throat+1.8*_pitch: continue
		var inside := false
		var outside := false
		for ally in units:
			if ally==lead or ally.hp<=0. or ally.passed: continue
			if ally.pos.distance_squared_to(lead.pos)>pow(_pitch+.10,2.): continue
			if absf(ally.pos.x-lead.pos.x)>.7*_pitch: continue
			if absf(ally.pos.z)<absf(lead.pos.z): inside = true
			else: outside = true
		if not inside or not outside: continue
		for ally in units:
			var z := absf(ally.pos.z)
			if ally==lead or ally.hp<=0. or ally.passed or ally.swing>=0.: continue
			if z<=outer or z>outer+1.42*_pitch: continue
			if ally.pos.x<throat or ally.pos.x>throat+1.8*_pitch: continue
			if absf(ally.pos.x-lead.pos.x)>_pitch: continue
			_yielding[ally] = Vector2(ally.pos.x+.18,z+.33)
			if _yielding.size()==2: break
		if not _yielding.is_empty():
			_backoff = .40
			break

func yield_step(m: Man,point: Vector2,next: Vector2,dt: float) -> Vector2:
	if m.swing>=0. or not _yielding.has(m): return next
	return point.move_toward(_yielding[m],dt*1.45)
