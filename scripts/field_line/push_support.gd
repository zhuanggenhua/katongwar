extends RefCounted
## 预备队增援一个已接敌的突击方向。没有接管先锋，也不让接应者变成下一个呼叫源。
const Sector := preload("res://scripts/field_line/sector.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Kind := Plan.Branch.Kind
const Purpose := Sector.Order.Purpose
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const ContactFront := preload("res://scripts/field_line/engagement_front.gd")

class Proposal:
	var helper: Sector
	var lead_id := -1
	var goal := Vector2.INF
	var score := 0.
	var eta := 0.

static func _leading(s: Sector, side: int, minimum: int, f: Front) -> bool:
	if s.team!=side or s.members.size()<minimum or s.controlled() or s.nerve.unavailable(): return false
	if s.assigned>=0 or s.nerve.escort>=0 or s.engaged<2 or not s.members[0].active: return false
	if s.thrust.is_finite(): return true
	if s.request>=0:
		return s.request==Kind.MASS and s.mission.purpose==Purpose.ORDINARY and s.mission.engaged()
	# 主阵也能先于第二梯队推进。只识别已经顶到邻段前方、主群还在交锋的队伍。
	var band := f.band(s.centre.y)
	if s.mobile and s.mission.purpose==Purpose.FOLLOW: return false
	if s.standby or s.nerve.main<minimum or s.dispersion>4. or s.engaged*4<s.members.size(): return false
	# 主攻方向的先头排已钉住对手，未必整段都比相邻阵线靠前。仍须通过局部优势与空肩检查。
	if band==f.opening and f.advantage[band]>0. and f.hostiles[band]>=minimum:
		var ahead := 0
		for b in s.members:
			if b.contact and (b.p.x-f.line[band])*f.dir>=0.: ahead+=1
		if ahead>=2: return true
	for neighbor in [band-1,band+1]:
		if neighbor<0 or neighbor>=Front.BANDS or f.contact[neighbor]<2: continue
		if (f.line[band]-f.line[neighbor])*f.dir>=2.*f.width and (s.centre.x-f.line[neighbor])*f.dir>=f.width:
			return true
	return false

static func _covered(lead: Sector, units: Array[Sector], f: Front) -> bool:
	for s in units:
		if s==lead or s.team!=lead.team or s.members.size()<5 or s.nerve.unavailable(): continue
		if lead.thrust.is_finite() and s.thrust==lead.thrust: return true
		if s.request in [Kind.MASS,Kind.RELIEF] and s.target.distance_to(lead.centre)<4.*f.width: return true
		if s.standby or not s.members[0].active: continue
		var delta := (lead.centre-s.centre)/f.width
		if absf(delta.y)<2.5 and delta.x*f.dir>1. and delta.length()<5.: return true
	return false

# 用先锋实际交锋点找相邻接战位置。中心已经被先锋占据，优先距离近、友军占用少的一侧。
static func _shoulder(lead: Sector, helper: Sector, units: Array[Sector], f: Front, occupied: Array[Vector2]) -> Vector2:
	var front := Vector2.ZERO
	var count := 0
	var low := INF
	var high := -INF
	for foot in lead.members:
		if not foot.contact or foot.p.distance_to(lead.centre)>5.*f.width: continue
		var other := ContactFront.opponent(foot)
		if not other: continue
		var foe := units[other.company]
		if not ContactFront.standing(foe) or not lead.body.contains(foot) or not foe.body.contains(other): continue
		front += foot.p
		low = minf(low,foot.p.y)
		high = maxf(high,foot.p.y)
		count += 1
	if count<2: return Vector2.INF
	front /= count
	var best := INF
	var place := Vector2.INF
	for direction: float in [-1.,1.]:
		var edge := high if direction>0. else low
		var at := front-Vector2(f.dir*maxf(helper.formation.depth*.5,f.width),0.)
		at.y = edge+direction*maxf(helper.formation.width*.5,f.width)
		var travel := (at-helper.centre)/f.width
		if travel.x*f.dir<1. or not Pool.local_reach(travel): continue
		if occupied.any(func(goal: Vector2)->bool: return goal.distance_to(at)<4.*f.width): continue
		if not Pool.can_reach_post(helper,at,units,f.width): continue
		var cost := at.distance_to(helper.centre)/f.width
		cost += Pool.lane_cost(helper,at,units,f.width)*helper.members[0].pace/f.width
		var crowd := 0
		for squad in units:
			if squad==lead or squad==helper or squad.team!=lead.team or squad.members.is_empty(): continue
			if squad.centre.distance_to(at)>8.*f.width: continue
			for b in squad.members:
				if b.active and b.p.distance_squared_to(at)<4.*f.width*f.width: crowd+=1
		if crowd>=5 or cost+crowd>=best: continue
		best = cost+crowd
		place = at
	return place

static func propose(side: int, pool: Array[Sector], units: Array[Sector], f: Front, plan: Plan, now: float, minimum: int, occupied: Array[Vector2]) -> Proposal:
	var reserves: Array[Sector] = []
	for s in pool:
		if s.standby and s.team==side and Pool.available(s,now):
			reserves.append(s)
	if reserves.size()<=Pool.floor_size(plan,f): return null
	var threshold := Pool.threshold(plan,Kind.MASS)
	var best := INF
	var proposal := Proposal.new()
	for i in units.size():
		var lead := units[i]
		if not _leading(lead,side,minimum,f) or _covered(lead,units,f): continue
		var band := f.band(lead.centre.y)
		var opportunity := f.advantage[band]+f.enemy_loss
		if opportunity<threshold or absf(lead.centre.x-f.line[band])>f.width*plan.leash: continue
		for s in reserves:
			if s.rejected==Kind.MASS or s.nerve.cohesion<65. or s.members.size()<minimum: continue
			# 量到队伍实际要走的空肩。绕向远肩、横穿另一队的路线不能被队心距离掩盖。
			var at := _shoulder(lead,s,units,f,occupied)
			if not at.is_finite(): continue
			var delta := (at-s.centre)/f.width
			var eta := Pool.arrival(s,at)+Pool.lane_cost(s,at,units,f.width)
			var cost := (eta+absf(delta.y)*f.width/maxf(.1,s.members[0].pace))/maxf(.01,opportunity)
			if cost<best:
				proposal.goal = at
				best = cost
				proposal.helper = s
				proposal.lead_id = i
				proposal.score = opportunity
				proposal.eta = eta
	return proposal if proposal.helper else null

static func commit(proposal: Proposal, plan: Plan, now: float) -> void:
	var chosen := proposal.helper
	chosen.revision += 1
	chosen.request = Kind.MASS
	chosen.mission.purpose = Purpose.FOLLOW
	chosen.mission.lead_id = proposal.lead_id
	chosen.mandate = proposal.score
	chosen.target = proposal.goal
	chosen.expiry = now+proposal.eta+plan.commitment

static func released(s: Sector, units: Array[Sector], f: Front) -> bool:
	var i := s.mission.lead_id
	s.mission.loss_reason = "接应对象已退出该阵段"
	if i<0 or i>=units.size(): return true
	var lead := units[i]
	if lead.members.is_empty() or lead.controlled() or lead.nerve.unavailable(): return true
	# 先锋的侧端仍在原入口打，不因其余人向前展开、拉远队心就撤掉接应。
	if not s.mission.engaged() and lead.engaged==0 and f.contact[f.band(s.target.y)]==0: return true
	if not s.mission.engaged() and lead.centre.distance_to(s.target)>f.width*6.:
		var near := false
		for foot in lead.members:
			if foot.active and foot.contact and foot.p.distance_to(s.target)<=4.*f.width:
				near = true
				break
		if not near: return true
	_track(s,lead,units,f)
	s.mission.loss_reason = ""
	return false

# 调兵时选定的空肩决定进场方向。实际交锋点随先锋移动，不能把抵达旧坐标当成交战。
# 只调整阵位的行军落点，不改原目标、命令期限、分队归属或接敌判据。
static func _track(s: Sector, lead: Sector, units: Array[Sector], f: Front) -> void:
	var p := f.width
	var axis := Vector2(f.dir,0.)
	var best := INF
	var point := Vector2.INF
	var seen := {}
	var present := false
	var at_entry := false
	s.mission.supported_edge = Vector2.INF
	s.mission.support_mark = -1
	var common := Sector.Order.Engagement.supporting(lead,units)
	for ally in lead.members:
		var other := ContactFront.opponent(ally)
		if not other: continue
		if ally.p.distance_squared_to(lead.centre)>25.*p*p: continue
		var id: int = other.company
		if seen.has(id) or id<0 or id>=units.size(): continue
		seen[id] = true
		var enemy := units[id]
		if enemy.team==s.team or not common.has(id): continue
		present = true
		# 沿先锋当前对手的实际前沿寻找入口，优先同一翼、没有被己方站住的接触点。
		for foot in enemy.members:
			if not ContactFront.live(foot) or not enemy.body.contains(foot): continue
			var delta := (foot.p-s.target)/p
			if delta.length_squared()>16.: continue
			if (foot.p.y-lead.centre.y)*(s.target.y-lead.centre.y)<0.: continue
			at_entry = true
			if delta.x*f.dir<0.: continue
			var approach := foot.p-axis*p
			var congestion := 0
			for neighbor in foot.near:
				if neighbor.dir!=f.dir or neighbor.company==s.members[0].company: continue
				if neighbor.p.distance_squared_to(approach)<p*p: congestion += 1
			var score := delta.length_squared()+congestion*4.
			if score>=best: continue
			best = score
			s.mission.support_mark = id
			s.mission.supported_edge = foot.p
			# 让内侧士兵接触对手，不把整队队心带进先锋背后。外侧仍走派令时选中的入口。
			point = foot.p-axis*(s.formation.depth*.5)
			var inside := signf(s.target.y-lead.centre.y)*maxf(0.,s.formation.width*.5-p)
			point.y = clampf(point.y+inside,s.target.y-p,s.target.y+p)
	# 先锋另一肩仍有交锋，不代表接应入口仍有敌军。未接触过本肩时不凭空记作撤离。
	var previous := s.mission.rendezvous
	var tracked := previous.is_finite() or s.mission.threat_left
	s.mission.threat_left = not at_entry and (tracked or (not present and not seen.is_empty()))
	if not point.is_finite():
		# 近敌越过原路标时仍守原点，不掉头追赶。保留本肩已有接触的事实。
		s.mission.rendezvous = s.target if at_entry else Vector2.INF
		# 敌队明确撤退立即取消前移。若接触点刚越出本肩，按原步长退回受命区域，
		# 防止边界附近的轻微位移把同一队的行军点瞬间拉回数个肩距。
		if present and not at_entry and previous.is_finite() and previous.distance_to(s.target)>p:
			s.mission.rendezvous = previous.move_toward(s.target,p)
		return
	if not previous.is_finite(): previous = s.target
	s.mission.rendezvous = previous.move_toward(point,p)
