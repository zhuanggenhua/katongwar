extends RefCounted
## 只守敌队正在穿越的通路。两段接战之间的空地本身不触发命令。
const Sector := preload("res://scripts/field_line/sector.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Spans := preload("res://scripts/field_line/contact_span.gd")
const Kind := Plan.Branch.Kind
const Field := Sector.Field

static func cleared(s: Sector, units: Array[Sector], f: Front) -> bool:
	var id := s.mission.lead_id
	if id<0 or id>=units.size(): return true
	var enemy := units[id]
	if enemy.members.is_empty() or enemy.nerve.phase!=Sector.Resolve.Phase.LINE: return true
	return absf(s.target.y-enemy.centre.y)>Front.SPAN*f.width or (enemy.centre.x-s.target.x)*f.dir>Front.SPAN*f.width

class Proposal:
	var helper: Sector
	var goal: Vector2
	var lead: int
	var pressure: float

static func propose(side: int, pool: Array[Sector], units: Array[Sector], f: Front, plan: Plan, now: float, minimum: int, occupied: Array[Vector2] = []) -> Proposal:
	if pool.is_empty() or f.joined<4: return null
	var threshold: float = INF
	for branch: Plan.Branch in plan.branches:
		if branch.kind==Kind.RELIEF and branch.enabled: threshold = branch.threshold
	if not is_finite(threshold): return null
	var candidates: Array[Sector] = []
	var reserves := Pool.count(side,units,now)
	var keep := Pool.floor_size(plan,f)
	var free := false
	for s: Sector in pool:
		if s.team!=side or not Pool.available(s,now) or s.rejected==Kind.RELIEF: continue
		candidates.append(s)
		if not s.standby: free = true
	if candidates.is_empty() or (not free and reserves<=keep): return null
	var edge: Array[Field.Foot] = []
	for s: Sector in units:
		if s.team!=side or s.engaged<2 or s.nerve.phase!=Sector.Resolve.Phase.LINE: continue
		for b: Field.Foot in s.members:
			if b.active and b.contact: edge.append(b)
	# 与队内补位共用接战肩线。先确认存在逼近的敌队，再计算相邻肩点。
	var gaps: Array[Spans.ContactGap] = []
	var pick: Sector
	var target: Vector2
	var lead: int = -1
	var pressure: float = -INF
	var best: float = INF
	for enemy: Sector in units:
		if enemy.team==side or enemy.nerve.phase!=Sector.Resolve.Phase.LINE: continue
		var advance: Vector2 = _approach(enemy,f.dir,minimum,f.width)
		if advance==Vector2.ZERO: continue
		if gaps.is_empty():
			gaps = Spans.collect(edge,f.width)
			if gaps.is_empty(): return null
		for gap: Spans.ContactGap in gaps:
			if gap.a.company==gap.b.company or gap.width<4. or gap.face.x*f.dir<.55: continue
			var end: Vector2 = enemy.centre+advance.normalized()*plan.leash*f.width
			var crossing: Variant = Geometry2D.segment_intersects_segment(enemy.centre,end,gap.a.p,gap.b.p)
			if crossing==null: continue
			var at: Vector2 = crossing
			# 同一大段的两肩纵有优势，也未必能抽出人守中间。沿用阵段的兵力差单位，
			# 对已验证无人接防的通路单算实际前压主群，不用另一段的最高压力。
			var local: float = maxf(f.pressure[f.band(at.y)],advance.length()/Front.PRESSURE_UNITS)
			if local<threshold or local<pressure: continue
			if minf(at.distance_to(gap.a.p),at.distance_to(gap.b.p))<1.5*f.width: continue
			var aim: Vector2 = at-Vector2(f.dir*1.5*f.width,0.)
			if occupied.any(func(post: Vector2)->bool: return post.distance_to(aim)<4.*f.width): continue
			if _covered(side,units,enemy,gap,aim,f.width): continue
			for s: Sector in candidates:
				if s.standby and reserves<=keep: continue
				var travel: Vector2 = (aim-s.centre)/f.width
				if travel.x*f.dir<0. or absf(travel.y)>8. or travel.length()>12.: continue
				var cost: float = travel.length()+(2. if s.standby else 0.)
				if local==pressure and cost>=best: continue
				if not Pool.can_reach_post(s,aim,units,f.width,enemy.members[0].company): continue
				pick = s
				lead = enemy.members[0].company
				pressure = local
				best = cost
				target = aim
	if not pick: return null
	var bid := Proposal.new()
	bid.helper = pick
	bid.goal = target
	bid.lead = lead
	bid.pressure = pressure
	return bid

static func commit(bid: Proposal, now: float) -> Sector:
	var pick := bid.helper
	pick.revision += 1
	pick.request = Kind.RELIEF
	pick.mission.purpose = Sector.Order.Purpose.GAP
	pick.mission.lead_id = bid.lead
	pick.target = bid.goal
	pick.mandate = bid.pressure
	pick.expiry = now+clampf(Pool.arrival(pick,bid.goal)+3.,4.,32.)
	return pick

# 与突破侦测使用相同的成队人数和前进速度门槛。横穿、停驻和退离不算冲向后方。
static func _approach(s: Sector, dir: float, minimum: int, pitch: float) -> Vector2:
	if s.nerve.main<minimum or s.dispersion>4. or s.engaged*3>s.members.size(): return Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var moving: int = 0
	var main: Array = s.members
	if s.nerve.main<s.members.size():
		main = Sector.Resolve.largest_cluster(s.members,Sector.Resolve.CLUSTER_LINK*pitch)
	for b: Field.Foot in main:
		if not b.active or b.contact or -b.man.velocity.x*dir<=b.pace*.35: continue
		velocity += Vector2(b.man.velocity.x,b.man.velocity.z)
		moving += 1
	if moving<minimum or moving*2<s.members.size(): return Vector2.ZERO
	return velocity.normalized()*moving

# 已在通路上列阵、正在接防或已由突破事件指派的分队都算覆盖。
static func _covered(side: int, units: Array[Sector], enemy: Sector, gap: Spans.ContactGap, aim: Vector2, pitch: float) -> bool:
	var guards: int = 0
	for s: Sector in units:
		if s.team!=side or s.nerve.phase!=Sector.Resolve.Phase.LINE or s.members.is_empty(): continue
		if s.assigned==enemy.members[0].company: return true
		if s.request==Kind.RELIEF and s.mission.lead_id==enemy.members[0].company: return true
		if s.request==Kind.RELIEF or s.nerve.covering>=0:
			var post: Vector2 = s.target if s.request==Kind.RELIEF else s.nerve.intercept
			if post.distance_to(Geometry2D.get_closest_point_to_segment(post,gap.a.p,gap.b.p))<3.*pitch: return true
		for b: Field.Foot in s.members:
			if not b.active or b==gap.a or b==gap.b: continue
			var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(b.p,enemy.centre,aim)
			if b.p.distance_squared_to(nearest)<2.25*pitch*pitch:
				guards += 1
				if guards>=2: return true
	return false
