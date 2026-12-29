extends RefCounted
## 一个岗位委派给一个整队。效用只用于比较合格队伍，任务保留到释放或严重减员。
const Breach := preload("res://scripts/field_line/incursion.gd")
const Sector := preload("res://scripts/field_line/sector.gd")
const Front := Sector.Order.Engagement.Front
const Rule := preload("res://scripts/field_line/order_rule.gd")
const Doctrine := preload("res://scripts/field_line/doctrine.gd")
const Field := preload("res://scripts/field_line/open_contact.gd")
enum Role { STOP, REAR }
const TITLES := ["正面拦截","截断后路"]
var book: Doctrine
var pitch: float

func setup(settings: Doctrine, width: float) -> void:
	book = settings
	pitch = width

func release(op: Breach, role: int) -> void:
	var squad: Sector = op.tasks[role]
	squad.assigned = -1
	squad.role = -1
	op.tasks.erase(role)
	op.locked.erase(role)

func disband(op: Breach) -> void:
	for role: int in op.tasks.keys(): release(op,role)
	op.close()

# 只调未领任务的整队。一般预警保留最低兵力，已经证实无人阻挡的开放通道按紧急威胁处理。
func _free(s: Sector, op: Breach, cap: int) -> bool:
	if s.team==op.source.team or s.controlled() or s.request>=0 or not s.breach_order.is_empty(): return false
	if s.thrust.is_finite() or s.column or s.assigned>=0 or s.nerve.unavailable() or s.nerve.escort>=0: return false
	return s.members.size()>=4 and s.members.size()<=cap and s.members[0].active and s.engaged==0

func _choose(op: Breach, role: int, aim: Vector2, pool: Array[Sector], cap: int) -> Sector:
	var best: float = -INF
	var chosen: Sector
	var available: int = 0
	for squad: Sector in pool:
		if not _free(squad,op,cap): continue
		var travel: float = squad.centre.distance_to(aim)/pitch
		if travel>book.response_radius+book.reserve_depth: continue
		if squad.standby:
			available += 1
		else:
			if op.open_lane or op.phase==Breach.WATCH or squad.members.size()<5: continue
			var offset: Vector2 = (squad.centre-op.throat)/pitch
			if offset.dot(op.forward)<-.5 or travel>minf(8.,book.response_radius): continue
			if role==Role.STOP and offset.dot(op.forward)<op.depth-.5: continue
		var score: float = book.strength_weight*squad.members.size()/maxi(1,squad.strength)-travel
		if score>best:
			chosen = squad
			best = score
	if not chosen: return null
	if role==Role.REAR and not op.tasks.has(Role.STOP) and available<2:
		if book.rules.any(func(r: Rule)->bool: return r.kind==Rule.Kind.WRAP and r.enabled): return null
	if op.phase==Breach.WATCH and (role!=Role.STOP or (not op.open_lane and available<=book.plans[chosen.team].keep)): return null
	return chosen

# 无法执行的队立即交还。威胁不再成队时尊重已下达命令的最短持续时间。
func reduce(op: Breach, now: float) -> void:
	for role: int in op.tasks.keys():
		var squad: Sector = op.tasks[role]
		if squad.controlled() or squad.request>=0 or squad.nerve.unavailable() or squad.members.size()<4:
			release(op,role)
		elif op.source.members.size()<book.minimum_column and now>=op.locked[role]:
			release(op,role)

# 一队守正面，一队在纵队通过后截后。两队只守自己的横阵，不沿敌方周界分派个人。
func respond(op: Breach, rule: Rule, pool: Array[Sector], send: Callable, now: float) -> void:
	var rear: bool = rule.kind==Rule.Kind.SEAL
	var role: Role = Role.REAR if rear else Role.STOP
	var squad: Sector = op.tasks.get(role)
	if squad and (squad.members.size()>rule.limit or squad.members.size()<4 or squad.controlled() or squad.request>=0 or squad.nerve.unavailable()):
		release(op,role)
		squad = null
	if not squad:
		# 玩家撤退令不改变士气阶段。撤退中保留原岗，停止增派。
		if not Front.standing(op.source): return
		if op.source.members.size()<book.minimum_column: return
		# 同一缺口已有整队奉命前往，不在预警阶段再派第二支正面队。穿透后仍可纵深拦截。
		if not rear and op.phase==Breach.WATCH:
			for defender in pool:
				if defender.team==op.source.team or defender.mission.purpose!=Sector.Order.Purpose.GAP: continue
				if defender.mission.lead_id==op.company and defender.mission.owns(defender.request,defender.revision) and not defender.nerve.unavailable(): return
		if rear:
			if op.phase==Breach.WATCH or op.depth<rule.threshold: return
			if op.fsm.blackboard.passed*2<op.source.members.size(): return
		elif op.phase!=Breach.WATCH and op.fsm.blackboard.peak<rule.threshold:
			return
	var face: Vector2 = op.forward if rear else -op.forward
	var anchor: Vector2 = op.throat
	if not rear:
		var depth: float = book.reserve_depth-2.
		if op.open_lane: depth = minf(depth,6.5)
		else: depth = clampf(op.depth+2.,minf(6.,book.reserve_depth),book.reserve_depth)
		anchor += op.forward*depth*pitch
		anchor.y += clampf(op.source.centre.y-op.throat.y,-1.8*pitch,1.8*pitch)
	if not squad:
		squad = _choose(op,role,anchor,pool,rule.limit)
		if not squad: return
		squad.discipline = ""
		squad.assigned = op.company
		squad.role = role
		op.tasks[role] = squad
		op.locked[role] = now+rule.hold
	squad.movement_goal = anchor
	_deploy(squad,anchor,face,6,op,rule,send,"%s  第%d队 · %s"%[op.phase,op.company,TITLES[role]])

# 横队以实际站位排序，后排补进阵亡留下的空位，避免每帧为所有人重新寻址。
func _deploy(squad: Sector, at: Vector2, axis: Vector2, width: int, op: Breach, rule: Rule, send: Callable, why: String) -> void:
	var line := Vector2(-axis.y,axis.x)
	var members := squad.members.duplicate()
	members.sort_custom(func(a: Field.Foot,b: Field.Foot)->bool: return a.p.dot(axis)>b.p.dot(axis))
	for first in range(0,members.size(),width):
		var row := members.slice(first,mini(first+width,members.size()))
		row.sort_custom(func(a: Field.Foot,b: Field.Foot)->bool: return a.p.dot(line)<b.p.dot(line))
		for i in row.size():
			var point := at+line*((i-(row.size()-1)*.5)*1.06*pitch)-axis*(floorf(float(first)/width)*1.07*pitch)
			send.call(row[i],rule,point,axis,op.company,why)

# 在主线开口中按分队维持方向。
func cover_advance(op: Breach, units: Array[Sector]) -> void:
	# 正常长阵出现突破时，让未接敌的同队后排跟随群体，脱离后排支撑的散兵不能拖停全队。
	var s := op.source
	if s.controlled() or s.request>=0 or s.thrust.is_finite() or s.nerve.unavailable() or s.column or s.standby or s.engaged*3>=s.members.size() or op.phase==Breach.CLOSE: return
	if s.dispersion>4. or s.members.size()<book.minimum_column: return
	if s.assigned>=0 or s.nerve.escort>=0: return
	# 能封堵敌军的远处友队不一定来得及支撑前锋。与跟进队拉开时，收住缺口，给后排留通道。
	var limit := book.plans[s.team].leash*.5
	var advance := pitch*s.supported_step(units,pitch,op.depth,limit,1.2)
	s.breach_order = "突破纵队" if advance>.2*pitch else "稳住缺口"
	s.movement_goal = s.centre+op.forward*advance
	for b in s.members:
		if b.contact: continue
		var offset := b.p-s.centre
		var side := clampf(offset.y,-2.5*pitch,2.5*pitch)
		var depth := clampf(offset.dot(op.forward),-2.*pitch,1.5*pitch)
		b.offer(Sector.Field.Intent.POST,s.centre+Vector2.DOWN*side+op.forward*(depth+advance),op.forward,true)

# 先锋沿自己的行军轴前进，少数尾兵掉队不导致全队停步。
func maintain(squad: Sector, engaged_line: bool) -> void:
	if squad.controlled() or squad.request>=0 or squad.nerve.unavailable() or squad.members.is_empty() or not squad.members[0].active: return
	var dir := squad.members[0].dir
	if squad.standby and squad.assigned<0:
		if not engaged_line or squad.members.size()<4 or squad.engaged>0:
			squad.standby = false
			return
		for b in squad.members:
			var trail := absf(b.man.origin.x-squad.home.x)
			var cover := book.reserve_depth*.8
			if squad.post!=Vector2.INF:
				var offset := b.man.origin.z-squad.home.y
				b.offer(Sector.Field.Intent.POST,squad.post+Vector2(-dir*trail,offset),b.axis)
			else:
				b.offer(Sector.Field.Intent.POST,Vector2(-dir*(cover*pitch+trail),b.order.y),b.axis)
	elif squad.column:
		if squad.engaged*3>=squad.members.size() or squad.members.size()<book.minimum_column or squad.centre.x*dir>book.reserve_depth*pitch:
			squad.column = false
			return
		var advance := PackedFloat32Array()
		for b in squad.members:
			advance.append((b.p.x-b.man.origin.x)*dir)
		advance.sort()
		var reach := advance[floori(advance.size()*.2)]
		for b in squad.members:
			b.offer(Sector.Field.Intent.POST,Vector2(b.man.origin.x+dir*(reach+pitch*1.12),b.order.y),b.axis,true)
