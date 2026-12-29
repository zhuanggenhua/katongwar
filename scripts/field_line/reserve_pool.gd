extends RefCounted
## 只计算此刻真能调走的整队。每次派令仍由原任务占用分队，不另存一份持久名单。
const Sector := preload("res://scripts/field_line/sector.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Access := preload("res://scripts/field_line/maneuver_access.gd")
const Kind := Plan.Branch.Kind

# 同一梯队从己方纵深横移的范围沿用局部接防，接应也按真实入口计算。
static func local_reach(delta: Vector2) -> bool:
	return delta.length()<=12. and absf(delta.y)<=8.

static func available(s: Sector, now: float) -> bool:
	if not s.mobile or s.request>=0 or s.column or s.assigned>=0 or s.nerve.escort>=0: return false
	if s.thrust.is_finite() or not s.breach_order.is_empty() or s.discipline in ["护翼","补线"]: return false
	return s.can_redeploy(now) and s.members[0].active

# 可调是一支队伍的状态。能否出发还取决于这次任务的入口，不能因一路受阻就禁用全队。
static func can_reach_post(s: Sector, goal: Vector2, groups: Array[Sector], pitch: float, intended := -1) -> bool:
	return Access.can_leave(s,groups,intended) and Access.clear_path(s,groups,PackedVector2Array([goal]),pitch,intended)

static func count(side: int, troops: Array[Sector], now: float) -> int:
	var n := 0
	for s in troops:
		if s.team==side and s.standby and available(s,now): n+=1
	return n

static func floor_size(plan: Plan, f: Front) -> int:
	return plan.keep if f.loss<.57 else 0

static func threshold(plan: Plan, kind: int) -> float:
	for branch in plan.branches:
		if branch.kind==kind and branch.enabled: return branch.threshold
	return INF

# 按实队步速和当前队心估算赶到交接点所需时间。位置使用战场世界坐标。
static func arrival(s: Sector, goal: Vector2) -> float:
	return goal.distance_to(s.centre)/maxf(.1,s.members[0].pace)

# 按实际来路估算要穿过的友军纵深，排除同向通过的队列。半径和速度与局部让位共用。
static func lane_cost(s: Sector, goal: Vector2, groups: Array[Sector], pitch: float) -> float:
	var distance := s.centre.distance_to(goal)
	if distance<pitch: return 0.
	var axis := s.centre.direction_to(goal)
	var blocked := 0.
	for squad in groups:
		if squad==s or squad.team!=s.team or squad.members.is_empty(): continue
		var near := Geometry2D.get_closest_point_to_segment(squad.centre,s.centre,goal)
		if near.distance_squared_to(squad.centre)>64.*pitch*pitch: continue
		for b in squad.members:
			if not b.active: continue
			var delta := b.p-s.centre
			var along := delta.dot(axis)
			if along<=0. or along>distance or absf(delta.cross(axis))>=1.55*pitch: continue
			if Vector2(b.man.velocity.x,b.man.velocity.z).dot(axis)>b.pace*.65: continue
			blocked += 1. if b.contact or b.man.swing>=0. else .5
	return blocked*pitch/(3.*maxf(.1,s.members[0].pace))

static func travel_time(s: Sector, goal: Vector2, groups: Array[Sector], pitch: float) -> float:
	return arrival(s,goal)+lane_cost(s,goal,groups,pitch)

# 本段已有敌人占优时，抽走相同规模的后队代价更高。
static func exposure(s: Sector, f: Front, destination: int) -> float:
	var band := f.band(s.centre.y)
	if band==destination or f.hostiles[band]==0: return 0.
	var contribution := 0.
	for b in s.members:
		if f.band(b.p.y)==band: contribution += f.effective(b,band)
	return minf(contribution,maxf(0.,f.enemies[band]-f.friends[band]+contribution))/Front.PRESSURE_UNITS

static func requires_move(s: Sector, goal: Vector2, post: Vector2, kind: int, pitch: float, now: float, urgent: bool) -> bool:
	if s.centre.distance_to(goal)<2.*pitch: return false
	if s.mission.kind!=kind or s.target.distance_to(post)>=2.*pitch: return true
	# 只沿用原令期限。队伍已换位、入口改变或突发突破时立即重新评估。
	if not urgent and now<s.expiry and s.mission.purpose==Sector.Order.Purpose.ORDINARY:
		if s.mission.blocked_from.distance_to(s.centre)<2.*pitch: return false
	# 到位后原队尚在同一阵段，由局部防守维持，不把下一拍的细微位移当作新任务。
	var settled := s.arrived or s.mission.phase==s.mission.Phase.DONE
	return not settled or s.centre.distance_to(goal)>=4.*pitch

# 每军只有一个跟进先锋的名额。为它留一支机动队，接防、轮换和救援仍能使用这支队。
static func target_size(plan: Plan, f: Front) -> int:
	var follow := plan.support_push and plan.weights[1]>0. and is_finite(threshold(plan,Kind.MASS))
	return floor_size(plan,f)+int(follow and f.loss<.57)

static func restock(side: int, troops: Array[Sector], f: Front, plan: Plan, now: float, responding: Sector = null) -> void:
	if f.joined<4: return
	var required := target_size(plan,f)-count(side,troops,now)
	if required<=0: return
	var options: Array[Sector] = []
	for s in troops:
		if s==responding: continue
		if s.team!=side or s.standby or s.wing or not available(s,now): continue
		# 只接收已动员、处在真实交锋面后方的第二梯队。已经行军但未交锋的完整队也能接替待命。
		if not s.fought and (f.contact[f.band(s.centre.y)]<2 or s.distance<3. or s.dispersion>3.8): continue
		if s.nerve.cohesion<70. or s.nerve.morale<62.: continue
		var rear := (f.line[f.band(s.centre.y)]-s.centre.x)*f.dir/f.width
		if rear>3. and rear<14.: options.append(s)
	options.sort_custom(func(a: Sector,b: Sector)->bool: return a.nerve.morale>b.nerve.morale)
	for s in options:
		s.standby = true
		s.post = s.centre
		required -= 1
		if required==0: break
