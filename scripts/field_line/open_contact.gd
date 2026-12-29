extends "res://scripts/siege/contact_field.gd"
## 开阔地没有门线和攻守岗位。共用肩距、后排支撑和邻兵让位，独立判定挥击。
## 一次感知覆盖数个物理步，碰撞仍逐步求解。新伤亡在下个物理步立刻撤出。
const Solver := preload("res://scripts/siege/footprint_solver.gd")
const Rule := preload("res://scripts/field_line/order_rule.gd")
const INTERVAL := 5
const SPEED := 3.62
const Duty := preload("res://scripts/field_line/field_duty.gd").Kind
enum Stance { FREE, WALL, ASSAULT }
# 值越高越优先。每次军令重新竞选；近战自卫在感知拍临时接管，不删除军令。
enum Intent { FREE, DEPTH, DRESS, POST, FORM, SEAM, SPECIAL, SAFETY }
enum Travel { LOCAL, COLUMN, RELIEF }
class Foot extends Body:
	var stance := Stance.FREE
	var protected_id := -1
	var hook := -1
	var hook_side := 0.
	var hook_retry := 0.
	var wing_deadline := 0.
	var outer := false
	var hook_entry := Vector2.ZERO
	var hook_point := Vector2.INF
	var turned := false
	var last_cover := -100
	var last_hook := -100
	var filling := false
	var last_fill := -100
	var id: int
	var team: int
	var group: int
	var active := false
	var committed := false
	var step := Vector2.ZERO
	var facing := Vector2.RIGHT
	# 防守朝向独立于 2D 贴图的左右翻转。起手时另存武器轴，防止追踪到身后。
	var guard_axis := Vector2.RIGHT
	var strike_axis := Vector2.RIGHT
	var guard_ready := 0
	var last_block := -100
	var last_assist := -100
	var last_attacker := -1
	var last_contact := -100
	var last_axis := Vector2.ZERO
	var block_axis := Vector2.ZERO
	var order := Vector2.ZERO
	var pace: float
	var opposition := PackedInt32Array()
	var exposed := 0
	var pressing := false
	var shoulder := Vector2.ZERO
	var company: int
	var duty := -1
	var yielding := false
	# 跨队让位只对当前感知的期望速度生效，与后撤、自卫和原阵位相互独立。
	var passage_for := -1
	var passage_shift := Vector2.ZERO
	var closing_file := false
	var job := -1
	var seat := Vector2.ZERO
	var objective := -1
	var locked_until := 0.
	var support := Vector2.ZERO
	var has_support := false
	var preferred_company: int = -1
	# 两次指挥之间真正结算过的对手。格挡也属于交锋，单纯进入攻击半径不写入。
	var exchanged := PackedInt32Array()

	func exchange(other: Foot) -> void:
		if not exchanged.has(other.company): exchanged.append(other.company)

	func trading_with(other: Foot) -> bool:
		return exchanged.has(other.company) or (man.swing>=0. and not man.released and man.focus==other.id)

	# 仅当分队交回或更换侧击目标时，允许脱离这支旧队。仍保留脚点和受击。
	var release_companies := PackedInt32Array()
	var reserve := false
	var screening := false
	# 列进要求保留阵位。接防途中仍可绕开没有让行的其他友队。
	var travel := Travel.LOCAL
	var column_move: bool:
		get: return travel!=Travel.LOCAL
	var penetrating := false
	var seam_until := 0.
	var seam_point := Vector2.ZERO

	var sensed_axis := Vector2.ZERO
	var intent := Intent.FREE
	var station := Vector2.ZERO
	var weight := 0.

	func observed_face() -> Vector2:
		return sensed_axis if sensed_axis!=Vector2.ZERO else forward()

	func begin_order() -> void:
		preferred_company = -1
		if not release_companies.is_empty(): release_companies = PackedInt32Array()
		passage_for = -1
		passage_shift = Vector2.ZERO
		clear_order()

	# 断后兵、正在朝本兵出手的退兵仍可阻拦。已出手者由近战结算正常收招。
	func giving_way_to(other: Foot) -> bool:
		return yielding and (man.swing<0. or man.released or man.focus!=other.id)

	func leaving_contact(other: Foot) -> bool:
		return not release_companies.is_empty() and release_companies.has(other.company) and other.giving_way_to(self)

	func steer_file(pitch: float) -> void:
		if contact or not active or job>=0 or duty>=0 or man.swing>=0. or intent>=Intent.SEAM:
			closing_file = false
			passage_for = -1
			return
		if passage_for>=0:
			# 仅替换横向速度。队伍通过后听从原军令，静止队伍按当前阵位合列。
			var side := passage_shift.normalized()
			closing_file = not screening and not foe and weight==0. and step.is_zero_approx()
			step += side*(minf(pace,passage_shift.length()*3.1)-step.dot(side))
		elif closing_file:
			var across := Vector2(-axis.y,axis.x)
			var gap := (station-p).dot(across)
			if screening or foe or pressing or absf(gap)<pitch*.1:
				closing_file = false
				return
			step += across*(clampf(gap*3.1,-pace,pace)-step.dot(across))

	func clear_order() -> void:
		intent = Intent.FREE
		screening = false
		travel = Travel.LOCAL
		penetrating = false
		axis = Vector2(dir,0.)
		weight = 0.

	func offer(priority: int,point: Vector2,face: Vector2,direct := false) -> void:
		if priority<intent and (screening or intent>=Intent.SPECIAL): return
		intent = priority
		seat = point
		axis = face.normalized() if face.length_squared()>.001 else Vector2(dir,0.)
		screening = priority<Intent.SPECIAL
		travel = Travel.COLUMN if direct else Travel.LOCAL

	func release_staging() -> void:
		if intent in [Intent.DEPTH,Intent.POST]: clear_order()

var soldiers: Array[Foot] = []
var _solver := Solver.new()
var _rebuild := true

func deploy(man: Man,team: int,group: int,pace: float) -> void:
	var b := Foot.new()
	b.id = soldiers.size()
	b.man = man
	b.team = team
	b.group = group
	b.dir = 1. if team==0 else -1.
	b.p = Vector2(man.pos.x,man.pos.z)
	b.facing = Vector2(b.dir,0.)
	b.guard_axis = b.facing
	b.axis = b.facing
	b.pace = pace
	soldiers.append(b)
	_rebuild = true

func _scan() -> void:
	clear()
	# 本轮感知和之后的每个物理步使用同一上限，保留步兵原有的碰撞让位余量。
	var longest := 0.
	for b in soldiers:
		if b.man.hp<=0. or not b.man.deployed: continue
		b.index = bodies.size()
		bodies.append(b)
		b.open_step_limit = _dt*maxf(Solver.MAX_STEP_SPEED,b.pace)
		longest = maxf(longest,b.open_step_limit)
		b.sensed_axis = b.forward()
		b.opposition.clear()
		b.load = 0.
		b.contact = false
		b.exposed = 0
		b.room = INF
		b.fighting = true
	# 用最快两人迎面接近的上界分桶。实际邻域只由这一对决定，骑兵不会扩大步兵之间的感知。
	var base := _pitch*3.1
	var cell_width := base+2.*longest*INTERVAL
	var grid := {}
	for b: Foot in bodies:
		var key := Vector2i((b.p/cell_width).floor())
		for z in range(key.y-1,key.y+2):
			for x in range(key.x-1,key.x+2):
				var cell := Vector2i(x,z)
				if not grid.has(cell): continue
				for a: Foot in grid[cell]:
					var reach := base+(a.open_step_limit+b.open_step_limit)*INTERVAL
					if a.p.distance_squared_to(b.p)>reach*reach: continue
					a.near.append(b)
					b.near.append(a)
					if b.team==a.team: continue
					b.opposition.append(a.id)
					a.opposition.append(b.id)
		if not grid.has(key): grid[key] = []
		grid[key].append(b)
	for b: Foot in bodies:
		_observe(b,true)
		# 原敌在退，也可能有另一名敌人在近处断后。先处理仍可交手的人。
		if b.contact and b.leaving_contact(b.foe):
			var distance := b.man.melee_reach()**2
			for index in b.opposition:
				var opponent := soldiers[index]
				if b.leaving_contact(opponent): continue
				var gap := b.p.distance_squared_to(opponent.p)
				if gap<=distance:
					distance = gap
					b.foe = opponent
		# 已贴身时只在实际武器范围内优先受命目标，远处的指定队不能压过眼前的自卫。
		if b.preferred_company>=0 and b.contact and b.foe.company!=b.preferred_company and not _threatening(b.foe,b):
			var reach_sq: float = b.man.melee_reach()**2
			for index in b.opposition:
				var other := soldiers[index]
				if other.company!=b.preferred_company: continue
				var gap: float = b.p.distance_squared_to(other.p)
				if gap<=reach_sq:
					b.foe = other
					reach_sq = gap
		if b.contact:
			b.reserve = false
			(b.foe as Foot).exposed += 1
			b.active = true
		if b.foe or b.p.x*b.dir>_pitch*3.: b.committed = true
	for b in bodies: _strength(b,true)
	_sample_front()
	_targets.clear()
	for b: Foot in bodies:
		if b.foe: _targets[b.man] = b.foe.man
		_seek(b)
		if b.stance==Stance.WALL: _dress(b)
		if b.passage_for>=0 or b.closing_file: b.steer_file(_pitch)
		if not b.active or b.yielding and b.duty>=0: continue
		var correction := Vector2.ZERO
		if b.weight>0. and b.passage_for<0 and not b.screening and b.job<0 and b.duty<0 and not b.pressing and b.hook<0 and b.man.swing<0.:
			var err := b.station-b.p
			correction = (err-b.axis*err.dot(b.axis)*.7).limit_length(_pitch*1.45)*b.weight
		b.step = _resolve(b,b.step,b.pace,INTERVAL*_dt,correction)
	_rebuild = false

static func _threatening(foe: Foot, b: Foot) -> bool:
	return foe.man.swing>=0. and not foe.man.released and foe.man.focus==b.id

# 多余的进攻者可绕过被牵制的近敌。若横截面被重新占住，立刻停下拦截。
# 以被绕过的敌人作为参考点，深入四个肩宽后合击，避免侧身可达就掉头。
func _pass(b: Foot,enemy: Foot) -> bool:
	if not b.committed: return false
	# 肩侧已能交战时，优先协攻。只有从接触圈外实际穿入的兵能继续利用通路。
	if b.contact and (not b.pressing or enemy.foe==b or b.man.swing>=0.): return false
	if not b.pressing:
		if not enemy or not enemy.contact or enemy.foe==b or b.ahead: return false
		var dz := absf((enemy.p-b.p).cross(b.forward()))
		if dz<_pitch*.95 or dz>_pitch*2.: return false
		if (enemy.p-b.p).dot(b.forward())<-.75*_pitch: return false
	elif (b.p-b.shoulder).dot(b.forward())>_pitch*4.:
		return false
	for a in b.near:
		if a.dir==b.dir: continue
		var d := a.p-b.p
		var x := d.dot(b.forward())
		if x<.05: continue
		var dx := maxf(0.,x-_pitch*1.28)
		if d.cross(b.forward())**2+dx*dx<.98*_pitch*_pitch: return false
	if not b.pressing: b.shoulder = enemy.p
	return true

# 软阵位只给期望速度。拦截敌人优先，合围中的外侧兵可以沿接触圆向空肩绕行。
func _steer_order(b: Foot) -> void:
	var delta := b.seat-b.p
	var speed := minf(b.pace,delta.length()*3.1)
	var relief := b.travel==Travel.RELIEF
	var move := (delta*3.1).limit_length(b.pace) if relief else delta.normalized()*speed
	var closest := INF
	var blocker: Body
	var direction := move.normalized()
	for a in b.near:
		# 接防不超越本队前排，也不绕开拦截者。近战与脚点碰撞按原逻辑处理。
		if relief and (not a is Foot or a.team!=b.team or a.company==b.company): continue
		# 让路者已经在横移，接替兵继续朝空出的阵位靠近。实体间距仍由 _resolve 保证。
		if a is Foot and b.company>=0 and a.passage_for==b.company and a.team==b.team and not a.contact: continue
		var d := a.p-b.p
		var depth := d.dot(direction)
		if depth<.1 or depth>1.7*_pitch or absf(d.cross(direction))>.86*_pitch: continue
		if a.dir==b.dir and Vector2(a.man.velocity.x,a.man.velocity.z).dot(direction)>speed*.65: continue
		if d.length_squared()<closest:
			closest = d.length_squared()
			blocker = a
	if blocker and delta.length()>_pitch*.75:
		var normal := b.p.direction_to(blocker.p)
		var tangent := normal.orthogonal()
		if tangent.dot(move)<0.: tangent = -tangent
		var share := smoothstep(.94,1.7,sqrt(closest)/_pitch)
		move = move*share+tangent*(1.-share)*speed*.95
	b.step = move
	if not relief: b.facing = b.axis if speed<.5 else move.normalized()

func _seek(b: Foot) -> void:
	var m := b.man
	var facing := b.axis
	b.facing = facing
	if not b.active:
		b.step = Vector2.ZERO
		return
	var dt := INTERVAL*_dt
	var v := Vector2(m.velocity.x,m.velocity.z)
	var stride := b.pace
	var lateral := 0.
	var enemy := b.foe as Foot
	if b.duty>=0:
		b.pressing = false
		if b.yielding:
			_steer_order(b)
			if b.duty in [Duty.FALL,Duty.FORM]:
				b.facing = b.p.direction_to(enemy.p) if enemy and b.contact else b.axis
			return
		if not b.contact:
			if enemy and b.p.distance_to(enemy.p)<2.1*_pitch and not b.ahead:
				b.step = b.p.direction_to(enemy.p)*b.pace
				b.facing = b.step.normalized()
			else: _steer_order(b)
			return
	if enemy and enemy.duty==Duty.EXIT and not b.contact:
		b.pressing = false
		if b.screening or b.job>=0: _steer_order(b)
		else:
			b.step = b.p.direction_to(b.support)*b.pace if b.has_support else Vector2.ZERO
			if b.step.length_squared()>0.: b.facing = b.step.normalized()
		return
	# 穿插时，被同伴牵制的侧敌不能吸住整排。正面拦截者、已经出手者仍按近战求解。
	if b.penetrating and b.column_move and b.screening and b.contact and enemy and enemy.foe!=b and m.swing<0. and b.job<0:
		var to := b.seat-b.p
		if to.dot(b.axis)>.45*_pitch and absf((enemy.p-b.p).cross(b.axis))>.92*_pitch and enemy.contact:
			b.pressing = true
			_steer_order(b)
			return
	if b.screening and b.job<0 and b.contact and b.leaving_contact(enemy) and m.swing<0.:
		# 旧敌虽在攻击半径内，仍要沿其身体外缘绕开。保留碰撞和队列间距。
		b.pressing = false
		_steer_order(b)
		return
	if b.screening and b.job<0 and not b.contact:
		b.pressing = false
		if b.travel==Travel.COLUMN:
			b.step = ((b.seat-b.p)*3.1).limit_length(b.pace)
		else:
			_steer_order(b)
		return
	b.pressing = b.stance!=Stance.WALL and b.duty<0 and b.job<0 and _pass(b,enemy)
	if b.hook>=0 and _round_shoulder(b,enemy): return
	if b.job==Rule.Kind.WRAP or b.job==Rule.Kind.SEAL:
		# 已有同伴迎面牵制时，从接触圆外切过，先到达分给自己的空肩再出手。
		# 单兵遇到无人牵制的对手仍须立即正面接敌。
		if not b.contact and (b.job==Rule.Kind.SEAL or b.seat.distance_to(b.p)>_pitch):
			_steer_order(b)
			return
		if not b.contact and enemy and b.p.distance_to(enemy.p)<2.25*_pitch and enemy.exposed<2 and not b.ahead:
			b.step = b.p.direction_to(enemy.p)*b.pace
			b.facing = b.step.normalized()
			return
		if b.contact and enemy.exposed>=2 and b.seat.distance_to(b.p)>_pitch*.68 and enemy.foe!=b:
			b.pressing = b.p.distance_to(enemy.p)>m.melee_reach()
			var radial := enemy.p.direction_to(b.p)
			var side := radial.orthogonal()
			if side.dot(b.seat-b.p)<0.: side = -side
			if (b.seat-b.p).dot(radial)>.2:
				b.step = b.p.direction_to(b.seat)*b.pace
			else:
				b.step = (side*b.pace+radial*clampf((_pitch*1.13-b.p.distance_to(enemy.p))*5.,-1.2,1.2)).limit_length(b.pace)
			b.facing = -radial
			return
	if b.job>=0 and not b.contact:
		_steer_order(b)
		return
	if b.pressing:
		if b.ahead:
			stride = m.response.follow(b.room,Vector2(b.ahead.man.velocity.x,b.ahead.man.velocity.z).dot(facing),v.dot(facing),b.pace,_pitch,dt,false)
			stride /= dt
		b.step = facing*stride
		return
	if b.contact:
		var d := enemy.p-b.p
		var normal := d.normalized()
		b.facing = normal
		var margin := b.force-enemy.force+.38*(enemy.exposed-b.exposed)
		# 短兵已接触时再靠近半步，长兵保留手上的距离。实际位移仍由前后支撑与碰撞决定。
		var extra := clampf(m.melee_reach()-enemy.man.melee_reach(),-.22,.22)
		var room := (d.length()-_pitch-.23-extra)*.42+clampf(margin*.53,-.54,.54)
		stride = m.response.front(room,v.dot(normal),b.pace,m.swing>=0.,dt)/dt
		# 横向错肩保留切向动作；两侧同伴拥挤时由脚点求解截停。
		var tangent := normal.orthogonal()
		var slip := clampf(facing.dot(tangent)*.88,-.75,.75)
		if normal.dot(facing)<0.: slip = 0.
		if b.job==Rule.Kind.SEAL or b.job==Rule.Kind.WRAP:
			slip = clampf((b.seat-b.p).dot(tangent)*3.,-3.1,3.1)
		b.step = normal*stride+tangent*slip
		return
	if b.ahead:
		var ahead := b.ahead
		var lead := Vector2(ahead.man.velocity.x,ahead.man.velocity.z).dot(facing)
		stride = m.response.follow(b.room,lead,v.dot(facing),b.pace,_pitch,dt,ahead.contact,.07)/dt
		if b.room<.68 and lead<1.3 and m.swing<0.:
			lateral = clampf(_opening(b)*2.4,-2.1,2.1)
		if enemy and (enemy.p-b.p).dot(b.axis)<.5 and b.p.distance_to(enemy.p)<_pitch*2.45:
			b.step = b.p.direction_to(enemy.p)*2.2
			b.facing = b.step.normalized()
			return
	elif enemy:
		var d := enemy.p-b.p
		var along := d.dot(facing)
		var across := d.dot(b.side())
		if along<.2 or absf(across)>_pitch*.96:
			# 空肩前方是空地时，先越过交战点，再转向敌侧背。
			if b.stance!=Stance.WALL and enemy.contact and absf(across)>=_pitch and along>-.65*_pitch:
				b.step = facing*b.pace
				return
			b.facing = d.normalized()
			b.step = b.facing*minf(b.pace,maxf(.0,(d.length()-_pitch-.1)*3.6))
			return
		var desired := sqrt(maxf(0.,(_pitch+.21)**2-across*across))
		stride = m.response.front(along-desired,v.dot(facing),b.pace,m.swing>=0.,dt)/dt
		lateral = clampf(across*1.2,-1.45,1.45)
	elif b.committed:
		# 落单者回援本段目标，避免每人各自越过全场追击。
		b.step = b.p.direction_to(b.support)*b.pace if b.has_support else Vector2.ZERO
		if b.step.length_squared()>0.: b.facing = b.step.normalized()
		return
	if not b.committed:
		lateral += clampf((b.order-b.p).dot(b.side())*.93,-1.52,1.52)
	b.step = (facing*stride+b.side()*lateral).limit_length(b.pace)

# 有同伴牵制才走外弧。防线重新站住或被拦截，立即恢复普通近战。
func _round_shoulder(b: Foot, enemy: Foot) -> bool:
	var pivot := soldiers[b.hook]
	if pivot.man.hp<=0. or not pivot.man.deployed or not pivot.contact or (b.contact and enemy!=pivot and enemy.foe==b):
		b.hook = -1
		b.pressing = false
		return false
	var radial := pivot.p.direction_to(b.p)
	b.pressing = false
	if b.turned or (pivot.foe==b and b.contact):
		b.facing = -radial
		b.step = (-radial*maxf(0.,b.p.distance_to(pivot.p)-_pitch)*3.).limit_length(b.pace)
		return true
	var move := b.hook_point-b.p
	if b.contact and move.dot(radial)<0.: move -= radial*move.dot(radial)
	b.step = move.limit_length(_pitch*.5)*(b.pace/(_pitch*.5))
	b.facing = -radial if b.contact else b.step.normalized()
	b.pressing = true
	return true

# 两肩的当前接触线只约束相对位移。近身压到短兵距离，收招回到同伴身侧。
func _dress(b: Foot) -> void:
	if not b.shoulder_line.is_finite() or b.screening: return
	if b.foe and (b.foe.p-b.p).dot(b.axis)<.1*_pitch: return
	var offset := b.project(b.shoulder_line-b.p)/_pitch
	var reach := .28 if b.man.swing>=0. and not b.man.released else (.045 if b.man.swing>=0. else .16)
	var forward := b.step.dot(b.axis)
	if b.contact and b.rear and b.load>.2 and b.foe.contact:
		forward += clampf((b.p.distance_to(b.foe.p)-_pitch)*2.,0.,1.05)
	var limit := (offset.x+reach)*_pitch*4.
	if offset.x>0. and b.contact: forward += minf(.8,offset.x*2.)
	b.step = b.side()*(b.step.dot(b.side())*.42+clampf(offset.y*_pitch*2.6,-1.2,1.2))+b.axis*minf(forward,maxf(-1.4,limit))
	b.step = b.step.limit_length(b.pace)

func march(tick: int) -> void:
	for b: Foot in bodies:
		if b.man.hp<=0. or not b.man.deployed:
			_rebuild = true
			break
	if _rebuild or tick%INTERVAL==0: _scan()
	for b: Foot in bodies:
		var v := Vector2(b.man.velocity.x,b.man.velocity.z)
		var speed := v.move_toward(b.step,14.*_dt)
		if b.man.swing>=0.: speed = speed.limit_length(1.15)
		b.goal = b.p+speed*_dt
	_solver.solve_open(self)
	for b: Foot in bodies:
		var m := b.man
		var at := Vector3(b.goal.x,0.,b.goal.y)
		if b.duty in [Duty.FALL,Duty.FORM] or b.contact or b.step.dot(b.facing)<0. or (b.foe and b.step.length()<2.5):
			m.footwork(at,Vector3(b.facing.x,0.,b.facing.y),_dt)
		else:
			m.walk(at)
		b.p = b.goal
		m.finish_motion(_dt)

func dispose() -> void:
	clear()
	_targets.clear()
	soldiers.clear()
