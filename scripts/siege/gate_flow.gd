extends RefCounted
## 中军分两侧绕冲车。两队进入同一片门洞接战，穿出后各自按到达顺序归队。
const Field := preload("res://scripts/siege/contact_field.gd")
const Solver := preload("res://scripts/siege/footprint_solver.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const Support := preload("res://scripts/siege/rear_support.gd")
const Slots := preload("res://scripts/siege/contact_slots.gd")
const ENTRY := Solver.ENTRY
const EXIT := -3.25
const THROAT := Solver.THROAT
const SPEED := 4.4
const RALLY := -32.
const FILES := 4
var admitted := 0
var reached := 0
var front: Front
var assault_slots: Slots
var defense_slots: Slots
var _side: float
var _pitch: float
var _ranks: Array[int] = [0,0,0,0]
var _bodies: Array[Man] = []
var _speed: Dictionary[Man,float] = {}
var _start := PackedVector2Array()
var _points := PackedVector2Array()
var _solo := Field.new()
var _physics := Solver.new()
var _start_index := 0
var _ready := false
var _guards := 0
var _regroup := 0
var _rear: Support
var _engaged := false
var _entry: Dictionary[Man,float] = {}

func _init(side: float,pitch: float) -> void:
	_side = side
	_pitch = pitch
	_rear = Support.new(pitch,-1.,true)
	assault_slots = Slots.new(pitch,side)
	defense_slots = Slots.new(pitch,side)
	front = Front.new(3,pitch,side*pitch*.5,side,3.15)

func step(dt: float,attack: Array[Man],defense: Array[Man],ready: bool,hold: bool,ram_x: float,shared: Field = null) -> void:
	_ready = ready
	_bodies.clear()
	if ram_x>31.: return
	var field := shared if shared else _solo
	if not shared: field.begin(dt,_pitch,3.15,0.,Wall.HALF_GATE)
	_start_index = field.bodies.size()
	_points.clear()
	_start.clear()
	var leaders: Array[Man] = [null,null,null]
	if ready:
		front.read(attack,defense,dt)
		_aim_entry(attack)
		if not _engaged:
			for line in front.lines:
				if line.touching: _engaged = true
		var defended := defense.any(func(m: Man) -> bool: return m.hp>0.)
		_rear.observe(attack,_engaged and defended,dt,front)
		assault_slots.plan(front,attack,true,_bounds,dt)
		defense_slots.plan(front,defense,false,_bounds,dt)
		_rear.clear_corner(assault_slots.blocked,attack,THROAT,Wall.HALF_GATE-_pitch*.5,dt)
	for guard in defense:
		if guard.hp<=0.: continue
		if ready:
			_add(guard,_point(guard))
			continue
		var lane := guard.lane
		var z := (lane+.5)*_pitch
		var strip := front.lines[lane]
		var edge := -1.8
		var leader := leaders[lane]
		var p := _point(guard)
		if leader:
			var room := leader.pos.x-p.x-_pitch
			var step := guard.response.shield_step(room,leader.velocity.x,guard.velocity.x,2.6,_pitch,dt,leader==strip.guard)
			_add(guard,defense_slots.steer(guard,Vector2(p.x+step,move_toward(p.y,z,dt*1.6)),dt))
		else:
			var stride := guard.response.front(edge-p.x,guard.velocity.x,2.6,guard.swing>=0.,dt)
			_add(guard,defense_slots.steer(guard,Vector2(p.x+stride,move_toward(p.y,z,dt*1.65)),dt))
		leaders[lane] = guard
	_guards = _bodies.size()
	if ready:
		# 对侧还有人缠斗时，留给后排一个完整收步间距，直至最后一人结束挥击。
		var contact := _guards>0 or attack.any(func(a: Man) -> bool:
			return a.hp>0. and not a.passed and a.swing>=0.)
		_regroup = (_regroup+1)%6
		if reached>1 and _regroup==0: _exchange(attack)
		for man in attack:
			if man.hp<=0.: continue
			var p := _point(man)
			if not man.passed and p.x<=THROAT+3.3 and absf(p.y)<=_bounds(THROAT).y+.001:
				_add(man,p)
				continue
			if not hold or man.distance>=0.:
				var speed: float = _speed.get(man,SPEED)
				if p.x<THROAT+2.8 and not man.passed and _guards>0: speed = maxf(speed,2.15)
				var goal := _target(man,p)
				var following := _rear.contains(man) and p.x<ENTRY and p.x>THROAT+2.8
				if (contact and p.x<THROAT+6. or following) and not man.passed:
					p = _contact_step(man,p,assault_slots.aim(man,goal),attack,speed,dt)
					p = _rear.yield_step(man,_point(man),p,dt)
					p = assault_slots.steer(man,p,dt)
				else:
					# 本侧守军清空时，跨中线的攻击仍需在原位收势，之后按净位移恢复速度。
					man.response.release()
					if contact and p.x<ENTRY and not man.passed:
						speed = _brake(man,attack,speed)
					if man.swing>=0.:
						speed = minf(speed,.92)
					p = p.move_toward(goal,speed*dt)
			_add(man,p)
	# 先限制追向同伴肩部的速度，再用硬接触处理来不及收步的余量。
	if _guards>0 and _engaged: _anticipate(dt)
	for i in _bodies.size():
		var m := _bodies[i]
		var active := ready and not m.passed and (i<_guards or (
				m.pos.x<=THROAT+3.3 and absf(m.pos.z)<=_bounds(THROAT).y+.001))
		field.add(m,Vector2(_points[i].x,_points[i].y*_side),i<_guards,front,active)
	if not shared:
		field.plan()
		_physics.solve(field,false)
		apply(field,dt)
		field.clear()

func apply(field: Field,dt: float) -> void:
	for i in _bodies.size():
		var man := _bodies[i]
		var b := field.bodies[_start_index+i]
		var p := Vector2(b.goal.x,b.goal.y*_side)
		var next := Vector3(p.x,0.,p.y*_side)
		# 推挤只改变脚点，不抢走挥击的朝向。原地受压时也不反复切换跑步。
		if i<_guards:
			man.footwork(next,Vector3.RIGHT,dt)
		elif (_guards>0 and p.x<THROAT+2.8) or next.x>=man.pos.x-dt*.46:
			man.footwork(next,Vector3.LEFT,dt)
		else:
			man.walk(next)
		if not _ready: continue
		if i>=_guards:
			# 以实际让出的距离决定下一步速度。前排受阻，后排随之停步，避免每帧全速推向同一点。
			var advance := p.distance_to(_start[i])/dt if p.x<_start[i].x else 0.
			_speed[man] = clampf(advance+dt*12.,.42,SPEED)
			if man.distance<0. and p.x<=ENTRY:
				admitted += 1
			if not man.passed and p.x<=EXIT:
				man.passed = true
				reached += 1
				_assign_slot(man,p.y)
		man.distance = maxf(0.,ENTRY-p.x) if man.distance>=0. else ENTRY-p.x

# 侧前方同伴即将进入扫过的肩宽时提前收步。并排行进或远离本列时不干预。
func _brake(man: Man,allies: Array[Man],speed: float) -> float:
	var limit := speed
	for ally in allies:
		if ally.hp<=0. or ally.passed: continue
		var dx := man.pos.x-ally.pos.x
		if dx<=.45 or dx>_pitch*2.: continue
		var closing := speed+ally.velocity.x
		if closing<.4: continue
		var dz := absf(man.pos.z-ally.pos.z)
		if dz>=_pitch: continue
		var room := dx-sqrt(_pitch*_pitch-dz*dz)
		var safe := sqrt(2.*12.*maxf(0.,room-.08))
		limit = minf(limit,maxf(0.,-ally.velocity.x)+safe)
	return minf(speed,maxf(.65,limit))

# 门前八列交错汇入三列，按当前脚点在前方找遮挡者。行军时的排号无法表示接敌顺序。
func _ahead(man: Man,attack: Array[Man]) -> Man:
	var next: Man
	var best := _pitch*2.18
	for ally in attack:
		if ally.hp<=0. or ally.passed: continue
		var dx := man.pos.x-ally.pos.x
		if dx<.48 or dx>=best: continue
		var dz := absf(man.pos.z-ally.pos.z)
		if dz>_pitch*.71: continue
		var score := dx+dz*.55
		if score<best:
			next = ally
			best = score
	return next

# 同一空位有两个接替者并排到达时，已对正门洞的人先走。
# 外侧必须在门角切线外等出肩距，不能一边朝门内走一边把他横推到下一列。
func _wait_at_corner(man: Man,p: Vector2,attack: Array[Man]) -> bool:
	if p.x<=THROAT or p.x>THROAT+_pitch or man.swing>=0.: return false
	var outer := Wall.HALF_GATE-_pitch*.5
	if p.y<=outer+.001: return false
	var strip := front.lines.back() as Front.Strip
	if not strip.guard or strip.touching: return false
	for ally in attack:
		if ally.hp<=0. or ally.passed: continue
		var z := ally.pos.z*_side
		if z>outer or z<strip.z*_side-.35*_pitch: continue
		var dx := p.x-ally.pos.x
		if dx>=-.38*_pitch and dx<_pitch and p.y-z<1.12*_pitch: return true
	return false

func _contact_step(man: Man,p: Vector2,goal: Vector2,attack: Array[Man],speed: float,dt: float) -> Vector2:
	if _wait_at_corner(man,p,attack): return p
	var ahead := _ahead(man,attack)
	var forward := _brake(man,attack,speed) if p.x>THROAT+3. else speed
	if ahead:
		var lateral := absf(p.y)-absf(ahead.pos.z)
		var room := p.x-ahead.pos.x-sqrt(maxf(0.,_pitch*_pitch-lateral*lateral))
		var step := _rear.follow(man,ahead,room,forward,dt,ahead.swing>=0.)
		# 等位者保持肩部空间，只在转入门柱或前人已让路时横移。
		# 门外仍按分配的入口收拢。到达门柱后，前面有人时不隔着邻兵追远处残敌。
		var track := goal.y
		var file := front.lines[clampi(floori(p.y/_pitch),0,2)]
		if assault_slots.filling(file,man):
			track = file.z*_side
		elif p.x>THROAT+1.8:
			var weight := smoothstep(THROAT+1.8,THROAT+3.4,p.x)
			track = lerpf(track,_rear.lateral(man,goal.y*_side,step)*_side,weight)
		if p.x<=THROAT+1.8:
			var lane := clampi(floori(p.y/_pitch),0,2)
			if not front.lines[lane].guard:
				track = minf(absf(ahead.pos.z),Wall.HALF_GATE-_pitch*.5) if step>0. else p.y
		var lateral_speed := 1.25 if _rear.contains(man) and p.y<_bounds(THROAT).y else 1.9
		if p.x>THROAT+3.3 and _rear.contains(man):
			# 队尾几乎停住时先小步找空肩，前方真正开始流动才放开横移。
			var pace := maxf(-man.velocity.x,step/dt)
			lateral_speed = lerpf(.55,lateral_speed,smoothstep(.08,.85,pace))
		var side := clampf((track-p.y)*3.,-lateral_speed,lateral_speed)*dt
		if p.x>THROAT and man.swing<0.:
			# 后排先转向再并入。净空消失时仍由下方肩距立即截停。
			side = move_toward(man.velocity.z*_side,side/dt,dt*11.)*dt
		# 同伴占满内侧时等他先走，不能把侧移变成整列后退。
		if p.x>THROAT and absf(side)>.0001:
			side = _merge_space(man,p,attack,side)
		elif step<=0.:
			side = 0.
		return p+Vector2(-step,side).limit_length(speed*dt)
	# 前方已空才主动找接触面。允许邻列绕位，禁止整排跟着换目标。
	var stride := man.response.front(p.x-goal.x,-man.velocity.x,forward,man.swing>=0.,dt)
	var cap := .82 if man.swing>=0. else speed
	var transverse := clampf((goal.y-p.y)*5.,-cap,cap)
	var vz := move_toward(man.velocity.z*_side,transverse,dt*15.)
	return p+Vector2(-stride,vz*dt).limit_length(speed*dt)

func _merge_space(man: Man,p: Vector2,attack: Array[Man],side: float) -> float:
	var sign_z := signf(side)
	var room := absf(side)
	for ally in attack:
		if ally==man or ally.hp<=0. or ally.passed: continue
		var dx := ally.pos.x-p.x
		if absf(dx)>=_pitch: continue
		var dz := (ally.pos.z*_side-p.y)*sign_z
		if dz<=0.: continue
		room = minf(room,dz-sqrt(_pitch*_pitch-dx*dx))
		if room<=0.: return 0.
	return sign_z*room

func _point(man: Man) -> Vector2:
	return Vector2(man.pos.x,man.pos.z*_side)

func _add(man: Man,p: Vector2) -> void:
	_bodies.append(man)
	_start.append(_point(man))
	_points.append(p)

# 冲车让路后优先让靠前的幸存者展开。原排头倒下时，身后最近的友军可直接补空肩。
# 只引导接近区，进入接触区后立刻交给双方共用的脚点求解器。
func _aim_entry(attack: Array[Man]) -> void:
	_entry.clear()
	if _engaged: return
	var heads: Array[Man] = []
	for m in attack:
		if m.hp<=0. or m.passed or m.pos.x>ENTRY: continue
		heads.append(m)
	heads.sort_custom(func(a: Man,b: Man) -> bool:
		return a.pos.x+.26*absf(a.pos.z)<b.pos.x+.26*absf(b.pos.z))
	heads.resize(mini(heads.size(),front.lines.size()))
	heads.sort_custom(func(a: Man,b: Man) -> bool: return absf(a.pos.z)<absf(b.pos.z))
	for j in heads.size(): _entry[heads[j]] = (j+.5)*_pitch

func _target(man: Man,p: Vector2) -> Vector2:
	# 冲车退回后仍在路中，前排完整通过车头才向中间让出的空间收拢。
	if p.x>ENTRY:
		return Vector2(ENTRY,p.y)
	if _guards==0 and p.x>THROAT and p.y<=Wall.HALF_GATE-_pitch*.5:
		return Vector2(EXIT-.5,p.y)
	# 进入最后一段转弯前就开始对准当前能进的门列，目标在门角两侧连续。
	if p.x>THROAT+1.8:
		# 冲车两侧转向不同的门洞身位。最外列在前排占住时维持侧翼宽度。
		var z: float = _entry.get(man,(man.lane+.5)*_pitch)
		var lateral := maxf(0.,p.y-z)
		var approach := Vector2(THROAT-.6,z-.80*lateral)
		if _guards==0 or p.x>=THROAT+3.3: return approach
		var turn := smoothstep(THROAT+1.8,THROAT+3.3,p.x)
		approach.y = lerpf(_through(man,p).y,approach.y,turn)
		return approach
	return _through(man,p)

func _through(man: Man,p: Vector2) -> Vector2:
	if not man.passed:
		if _guards>0:
			var lane := clampi(floori(p.y/_pitch),0,2)
			var strip := front.lines[lane]
			# 先保持三人并肩，邻位失守再沿侧面贴近残余守军。
			if strip.guard and p.x>=strip.guard.pos.x-.35:
				var mark := strip.guard
				var stop := mark.pos.x+1.92-Front.step_out(man)
				return Vector2(stop,lerpf((lane+.5)*_pitch,absf(mark.pos.z),.52))
			if strip.lead==man and strip.flank:
				return Vector2(front.flank_stop(strip),strip.z*_side)
			if strip.lead==man and strip.intercept:
				return _point(strip.intercept)
			# 余兵跟随本列。前面的同伴仍在交战时由 _contact_step 保持肩距。
			return Vector2(EXIT-.5,strip.z*_side)
		# 外侧不能沿门柱向前硬顶，先让前方已经对齐的士兵通过。
		var outer := Wall.HALF_GATE-_pitch*.5
		# 进门后的门柱约束是 float32，微小舍入不能把目标切回门外。
		if p.x>THROAT and p.y>outer+.001: return Vector2(THROAT,outer-.04)
		return Vector2(EXIT-.5,minf(p.y,outer))
	if p.x>-5.:
		return Vector2(-5.,p.y)
	return _slot(man.rally_slot)

func _slot(index: int) -> Vector2:
	return Vector2(RALLY+floori(float(index)/FILES)*_pitch,(index%FILES+.5)*_pitch)

# 离开门洞后前后次序可能已改变。交换交叉的目的地，不交换人物位置。
func _exchange(attack: Array[Man]) -> void:
	for i in attack.size():
		var a := attack[i]
		if a.hp<=0. or not a.passed: continue
		var p := _point(a)
		var goal := _slot(a.rally_slot)
		for j in i:
			var b := attack[j]
			if b.hp<=0. or not b.passed: continue
			var other := _slot(b.rally_slot)
			if (p-_point(b)).dot(goal-other) < -.12:
				var slot := a.rally_slot
				a.rally_slot = b.rally_slot
				b.rally_slot = slot
				goal = other

# 优先分给本排距离最短的空位，避免让外列在门内横穿友军。
func _assign_slot(man: Man,z: float) -> void:
	var best := INF
	var lane := 0
	for i in FILES:
		var cost := _ranks[i]*_pitch*FILES+absf(z-(i+.5)*_pitch)
		if cost<best:
			best = cost
			lane = i
	man.rally_slot = _ranks[lane]*FILES+lane
	_ranks[lane] += 1

# 只约束接近方向。横向擦肩时沿切线继续走，空位的接替者保有路权。
func _anticipate(dt: float) -> void:
	for i in range(_guards,_bodies.size()):
		var m := _bodies[i]
		var p := _start[i]
		if p.x<=THROAT+1.8 or p.x>=ENTRY or m.swing>=0.: continue
		if front.lines[clampi(floori(p.y/_pitch),0,2)].lead==m: continue
		var step := _points[i]-p
		for j in range(_guards,_bodies.size()):
			if i==j: continue
			var offset := _start[j]-p
			if offset.x>.45 or offset.length_squared()>5.76: continue
			var dist := offset.length()
			if dist<=.001: continue
			var axis := offset/dist
			var closing := step.dot(axis)
			if closing<=0.: continue
			var v := _bodies[j].velocity
			var lead := maxf(0.,axis.dot(Vector2(v.x,v.z*_side)))
			var cap := (lead+maxf(0.,dist-_pitch-.03)*5.)*dt
			if closing>cap: step -= axis*(closing-cap)
		_points[i] = p+step

func _bounds(x: float) -> Vector2:
	var half := _pitch*.5
	var outer := Wall.HALF_GATE-half
	if x>THROAT: outer += (x-THROAT)*1.6
	elif x<-4.5: outer += minf(1.,-4.5-x)
	return Vector2(half,outer)
