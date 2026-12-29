extends RefCounted
## 开口上的连续接触。所有参战者先报同一个时刻的世界脚点，再选择动作。
## 行军列号只在通道外有意义。此处只认身体、朝向、邻兵、墙面和已经承诺的出手。
const Man := preload("res://scripts/siege/fighter.gd")
const Front := preload("res://scripts/siege/front_line.gd")

class Body:
	var index: int
	var man: Man
	var p: Vector2
	var goal: Vector2
	# 野战感知时确定的单步位移上限（米），含碰撞让位。城门与坡道另有通道限制。
	var open_step_limit: float
	var dir: float
	# 队伍转向后前后排沿新正面投影。城门沿用固定通道方向。
	var axis := Vector2.ZERO
	var shoulder_line := Vector2.INF

	func forward() -> Vector2:
		return axis if axis!=Vector2.ZERO else Vector2(dir,0.)

	func side() -> Vector2:
		return -forward().orthogonal()*dir

	func project(delta: Vector2) -> Vector2:
		return Vector2(delta.dot(forward()),delta.dot(side()))
	var line: Front
	var fighting: bool
	var near: Array[Body] = []
	var ahead: Body
	var foe: Body
	var primary: Body
	var helper: Body
	var rear: Body
	var load := 0.
	var force := 0.
	var room := INF
	var contact := false
	var role: Front.Strip
	var stop := -INF

var bodies: Array[Body] = []
var _targets: Dictionary[Man,Man] = {}
var _passing: Dictionary[Man,bool] = {}
var _pitch: float
var _home: float
var _dt: float
var _width: float
var _centre: float

func begin(dt: float,pitch: float,home: float,centre: float,half_width: float) -> void:
	clear()
	_dt = dt
	_pitch = pitch
	_home = home
	_centre = centre
	_width = half_width-pitch*.5

func clear() -> void:
	# GDScript 的强引用不能让相互指向的邻兵跨步持有。
	for b in bodies:
		b.near.clear()
		b.foe = null
		b.primary = null
		b.helper = null
		b.ahead = null
		b.rear = null
	bodies.clear()

func add(m: Man,goal: Vector2,defense: bool,line: Front,engage: bool) -> void:
	var b := Body.new()
	b.man = m
	b.dir = 1. if defense else -1.
	b.axis = Vector2(b.dir,0.)
	b.p = Vector2(m.pos.x,m.pos.z)
	b.goal = goal
	b.line = line
	b.fighting = engage
	bodies.append(b)

func plan() -> void:
	for i in bodies.size():
		var b := bodies[i]
		if b.man.passed: continue
		for j in i:
			var a := bodies[j]
			if a.man.passed or (not a.fighting and not b.fighting): continue
			var sense := _pitch*4. if a.dir==b.dir else _width*2.+_pitch
			if a.p.distance_squared_to(b.p)>sense*sense: continue
			b.near.append(a)
			a.near.append(b)
	for b in bodies:
		if b.fighting: _observe(b)
	for b in bodies:
		if b.fighting: _strength(b)
	_sample_front()
	# 正面与侧面各一次竞标。被侧击的人仍然占位，只有实际错开身体才可通过。
	for b in bodies:
		if b.dir<0. and b.foe and not b.ahead:
			var enemy := b.foe
			if not enemy.primary or _bid(b,enemy)<_bid(enemy.primary,enemy): enemy.primary = b
	for b in bodies:
		if b.dir<0. and b.foe and not b.ahead and b.foe.primary!=b:
			var enemy := b.foe
			if absf(b.p.y-enemy.p.y)>b.man.melee_reach() or _can_enter(b,enemy): continue
			if not enemy.helper or _bid(b,enemy,true)<_bid(enemy.helper,enemy,true): enemy.helper = b
	_targets.clear()
	_passing.clear()
	for b in bodies:
		if not b.fighting: continue
		if b.dir<0.: _issue(b)
		_steer(b)

# 有同伴牵制且有一条整肩宽的路径，先穿过再整队。重新封口时立刻恢复接敌。
func _can_enter(b: Body,enemy: Body) -> bool:
	if not enemy.primary or enemy.primary==b or not enemy.primary.contact: return false
	var clearance := _pitch+(.02 if _passing.has(b.man) else .17)
	for g in b.near:
		if g.dir==b.dir or g.p.x>b.p.x+.35: continue
		if absf(g.p.y-b.p.y)<clearance: return false
	return true

func _bid(b: Body,g: Body,side := false) -> float:
	var cost := b.p.distance_to(g.p)
	if not side: cost += absf(g.p.y-b.p.y)*.84
	if _targets.get(b.man)==g.man: cost -= .38
	if b.man.swing>=0.: cost -= .32
	return cost

func _observe(b: Body,open_field := false) -> void:
	var best := INF
	var link := 0.
	var forward := b.axis if open_field and b.axis!=Vector2.ZERO else Vector2(b.dir,0.)
	for a in b.near:
		var d := a.p-b.p
		var x := d.dot(forward)
		var z := absf(d.cross(forward))
		if a.dir!=b.dir:
			if not a.fighting: continue
			if not open_field and x<-.35 and b.dir<0.: continue
			if x>_pitch*4.: continue
			# 先拦住正面威胁。孤立的敌人即使与自己错开几个肩宽，也须有人截住。
			var cost := d.length()+z*.52+maxf(-x,0.)
			if open_field and d.length_squared()<=b.man.melee_reach()**2:
				# 无城门的战场会遭遇侧后夹击，已贴身的威胁优先于远处的正面人选。
				cost = d.length()+.19*z+.12*maxf(-x,0.)-2.
			if _targets.get(b.man)==a.man: cost -= .28
			if cost<best:
				best = cost
				b.foe = a
			continue
		if x>.34*_pitch and z<_pitch*.84:
			var free := x-sqrt(_pitch*_pitch-z*z)
			if free<b.room:
				b.room = free
				b.ahead = a
		# 支撑必须指向身后，且两肩间的净距足以传力。断开的排不贡献质量。
		if x>-.5*_pitch or z>=_pitch: continue
		if open_field and a.axis.dot(forward)<.45: continue
		var pressure := (1.-smoothstep(.09,.42,d.length()/_pitch-1.))*pow(-x/d.length(),2.)
		if pressure>link:
			link = pressure
			b.rear = a
	b.load = link
	if b.foe and b.foe.p.distance_to(b.p)<=b.man.melee_reach():
		b.contact = true
		b.ahead = null

func _strength(b: Body,open_field := false) -> void:
	var m := b.man
	var stats := m.profile.stats
	var strength := stats.body_mass*(.54+.46*m.hp/stats.health)
	if m.armor>0.: strength += .18
	var follower := b
	# 进攻纵队持续向内压，架盾者优先维持阵位。后排只有贴近了才有影响。
	var weight := .44 if b.dir>0. else .66
	if open_field: weight = .60
	for depth in 3:
		weight *= follower.load
		follower = follower.rear
		if not follower or weight<.015: break
		var r := follower.man
		var coming := Vector2(r.velocity.x,r.velocity.z).dot(b.axis) if open_field else r.velocity.x*b.dir
		strength += weight*r.profile.stats.body_mass*(1.+clampf(coming,0.,3.)*.17)
		weight *= .62
	if m.hurt>0.: strength *= .36
	if (not open_field and b.dir>0.) or (open_field and m.armor>0.):
		strength += .26*(stats.brace_factor-1.)
	b.force = strength

func _issue(b: Body) -> void:
	var role := Front.Strip.new()
	b.role = role
	role.lead = b.man
	role.z = b.p.y
	b.line.task(b.man,role)
	var enemy := b.foe
	if not enemy or b.ahead: return
	if enemy.primary==b:
		role.guard = enemy.man
	elif enemy.helper==b:
		role.flank = enemy.man
	elif enemy.primary and enemy.primary.contact and absf(enemy.p.y-b.p.y)>=_pitch-.001:
		role.passing = true
		_passing[b.man] = true
		return
	else:
		role.intercept = enemy.man
	_targets[b.man] = enemy.man

# 在前方一个肩距处求可用横截面，沿真实圆弦截去邻兵占用的部分。
# 拥堵时只向可达的空肩挪动。没有空位就等前人移动。
func _opening(b: Body) -> float:
	var x := _pitch*.92
	var lo := _centre-_width-b.p.y
	var hi := _centre+_width-b.p.y
	var blocker := b.ahead
	for a in b.near:
		if a.dir!=b.dir or a==blocker: continue
		var delta := b.project(a.p-b.p)
		var dx := absf(delta.x-x)
		if dx>=_pitch: continue
		var half := sqrt(_pitch*_pitch-dx*dx)
		if delta.y<0.: lo = maxf(lo,delta.y+half)
		else: hi = minf(hi,delta.y-half)
	var obstacle := b.project(blocker.p-b.p)
	var dz := obstacle.x-x
	if absf(dz)>=_pitch: return 0.
	var shoulder := sqrt(_pitch*_pitch-dz*dz)
	var left := obstacle.y-shoulder
	var right := obstacle.y+shoulder
	var velocity := Vector2(b.man.velocity.x,b.man.velocity.z)
	var prefer := (b.foe.p-b.p).dot(b.side()) if b.foe else velocity.dot(b.side())*.32
	if left>=lo and right<=hi and absf(prefer-obstacle.y)<.015: return 0.
	if left>=lo and left<=hi and (right>hi or absf(left-prefer)<absf(right-prefer)): return left
	if right<=hi and right>=lo: return right
	return 0.

# 从同一批感知结果取相邻接触点，拐角处两支不同朝向的分队不能互相拉直。
func _sample_front() -> void:
	for b in bodies:
		b.shoulder_line = Vector2.INF
		if not b.fighting or (not b.contact and (b.ahead or not b.foe)): continue
		var left: Body
		var right: Body
		var side := b.side()
		for a in b.near:
			if a.dir!=b.dir or not a.contact or a.axis.dot(b.axis)<.65: continue
			var d := (a.p-b.p)/_pitch
			var z := d.dot(side)
			if absf(d.dot(b.axis))>.84 or absf(z)>1.66 or absf(z)<.7: continue
			if z<0. and (not left or (a.p-left.p).dot(side)>0.): left = a
			if z>0. and (not right or (a.p-right.p).dot(side)<0.): right = a
		if left and right: b.shoulder_line = (left.p+right.p)*.5
		elif left: b.shoulder_line = left.p+side*_pitch*1.03
		elif right: b.shoulder_line = right.p-side*_pitch*1.03

# 优先速度只合成一次。接战者沿局部切线收肩，后排受前方实际净空约束。
# 保留横移、后退和已承诺的出手，最终碰撞仍交给脚点求解器。
func _resolve(b: Body, wish: Vector2, speed: float, dt: float, correction := Vector2.ZERO) -> Vector2:
	var axis := b.axis
	if b.contact and b.shoulder_line.is_finite() and b.man.swing<0.:
		var tangent := b.p.direction_to(b.foe.p).orthogonal()
		var error := (b.shoulder_line-b.p).dot(tangent)
		wish += tangent*clampf(error*1.45,-.62,.62)
	elif not b.contact:
		wish += correction
		if b.ahead and b.room<_pitch*.6 and b.ahead.axis.dot(axis)>.45:
			var lead := b.ahead.man.velocity
			var available := maxf(0.,b.room)/dt+maxf(0.,Vector2(lead.x,lead.z).dot(axis))
			wish -= axis*maxf(0.,wish.dot(axis)-available)
	return wish.limit_length(speed)

func _steer(b: Body) -> void:
	var m := b.man
	var sign_x := b.dir
	var defense := sign_x>0.
	var speed := 2.74 if defense else 3.75
	var v := m.velocity.x*sign_x
	var stride := 0.
	var z := b.p.y
	var target := b.foe
	if b.ahead:
		var a := b.ahead
		if defense:
			stride = m.response.shield_step(b.room,a.man.velocity.x,v,speed,_pitch,_dt,a.contact)
		else:
			stride = m.response.follow(b.room,-a.man.velocity.x,v,speed,_pitch,_dt,a.contact)
		if b.room<.6 and absf(a.man.velocity.x)<.7 and m.swing<0.:
			z += _opening(b)
	elif not defense and (not target or b.role.passing):
		m.response.release()
		stride = (.92 if m.swing>=0. else speed)*_dt
	elif not target:
		stride = m.response.front(_home-b.p.x,v,speed,m.swing>=0.,_dt)
	else:
		var d := target.p-b.p
		var side := absf(d.y)
		var dz := minf(side,_pitch*.94)
		var radius := _pitch+.39-Front.step_out(m)*.65
		var free := d.x*sign_x-sqrt(maxf(.0,radius*radius-dz*dz))
		# 两个相邻接触点可向相反方向移动。疲弱的盾、受击和斜压只影响这对邻兵。
		var ratio := b.force-target.force
		if target.helper and target.helper!=b and target.helper.contact: ratio += .34
		if b.helper and b.helper.contact: ratio -= .34
		if b.contact:
			free = free*.36+clampf(ratio*.56,-.49,.49)
		if defense:
			# 没有实际接触时守住门线，不追到门外。接触后才允许沿受力方向反推。
			var reach := _home+1.1 if b.contact else maxf(_home,b.p.x)
			free = clampf(free,_home-4.05-b.p.x,reach-b.p.x)
		stride = m.response.front(free,v,speed,m.swing>=0.,_dt)
		if b.role and b.role.flank:
			z = target.p.y-signf(d.y)*_pitch
		elif side>.08:
			# 守军扑向空肩，攻方从斜侧贴身。近身时仅小步调整，避免互换左右。
			z += d.y*(.21 if b.contact else .78)
		if b.contact and side>.15:
			z -= signf(d.y)*maxf(0.,-ratio)*.28
	z = clampf(z,_centre-_width,_centre+_width)
	var cap := .86 if m.swing>=0. else 1.95
	var lateral := move_toward(m.velocity.z,clampf((z-b.p.y)*3.,-cap,cap),_dt*12.)
	var velocity := _resolve(b,Vector2(stride*sign_x/_dt,lateral),speed,_dt)
	b.goal = b.p+velocity*_dt
	b.goal.y = clampf(b.goal.y,_centre-_width,_centre+_width)
