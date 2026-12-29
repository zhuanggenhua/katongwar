extends RefCounted
## 两阶段采样后才分配接替。单个接替队同一时间只照顾一个目标。
const Rotation := preload("res://scripts/field_line/rotation.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Sector := preload("res://scripts/field_line/sector.gd")
const Breach := preload("res://scripts/field_line/incursion.gd")
const Phase := Sector.Resolve.Phase
const Doctrine := preload("res://scripts/field_line/doctrine.gd")

static func observe(groups: Array[Sector], book: Doctrine, now: float, pitch: float) -> void:
	var fleeing := {}
	for i in groups.size():
		var s := groups[i]
		if s.nerve.phase in [Phase.ROUT,Phase.LOST]: fleeing[i] = true
		for b in s.members: b.duty = -1
	for s in groups:
		if s.members.is_empty() or not s.members[0].active: continue
		var n := s.nerve
		n.sense(s,pitch,fleeing,.25)
		n.assess(s,book.plans[s.team].resolve,now,pitch)
		# 在读取上拍的近战关系时保留真实退让。归队后清掉上次撤离的残留状态。
		if Sector.Order.Engagement.Front.standing(s) or s.mission.ride.recovering():
			for b in s.members: b.yielding = false
		if n.phase!=Phase.LINE and not s.controlled():
			s.standby = false
			s.column = false

static func assign(groups: Array[Sector], breaches: Array[Breach], book: Doctrine, now: float, pitch: float, floors: Array = [], with_rotation: bool = true) -> void:
	if floors.is_empty(): floors = [book.plans[0].keep,book.plans[1].keep]
	var cut := {}
	for op in breaches:
		if op.phase in [Breach.BLOCK,Breach.CLOSE] and not op.tasks.is_empty():
			cut[op.company] = op.throat
	for i in groups.size():
		var helper := groups[i]
		var h := helper.nerve
		if h.covering<0: continue
		var ward := groups[h.covering]
		var plan := book.plans[helper.team].resolve
		var keep := book.dispatch and not helper.controlled() and helper.request<0 and h.phase==Phase.LINE and not helper.members.is_empty() and not ward.members.is_empty() and now<h.until
		if h.replacing:
			keep = keep and plan.cover and plan.rotate and Rotation.handoff(ward,helper,now,pitch,groups)
		elif h.rescue:
			keep = keep and plan.rescue and cut.has(h.covering)
		else:
			keep = keep and plan.cover and ward.nerve.phase in [Phase.FALL,Phase.ROUT,Phase.FORM]
			if ward.nerve.phase==Phase.FORM and now-ward.nerve.onset>=1.5: keep = false
			if keep and ward.nerve.safe>=1. and h.safe>=1.: keep = false
			if keep and not ward.nerve.planned and helper.engaged==0 and ward.nerve.safe==0.:
				var point := _contact(ward,pitch,groups)
				if point!=Vector2.INF: h.intercept = h.intercept.move_toward(point,pitch*.36)
		if not keep:
			if not helper.controlled() and helper.request<0 and helper.mobile and helper.engaged==0 and helper.nerve.phase==Phase.LINE and helper.distance>3. and helper.members.size()>=5 and helper.members.size()*2>=helper.strength:
				helper.standby = true
				helper.post = helper.centre
			if h.replacing: h.rotate_after = now+3.
			if ward.nerve.escort==i: ward.nerve.escort = -1
			h.release_cover()
		else:
			if h.handoff_enemy>=0 and Sector.Order.Engagement.Front.standing(groups[h.handoff_enemy]):
				for b in helper.members: b.preferred_company = h.handoff_enemy
			if not h.replacing:
				h.reason = ("接应受阻的 #%d" if h.rescue else "接替撤离的 #%d")%h.covering
	if not book.dispatch: return
	for i: int in cut:
		var ward := groups[i]
		if book.plans[ward.team].resolve.rescue and ward.nerve.escort<0:
			_seek(groups,i,cut[i],true,now,pitch,cut,0)
	var waiting: Array[int] = []
	for i in groups.size():
		var ward := groups[i]
		var n := ward.nerve
		if ward.members.is_empty() or n.escort>=0 or n.phase not in [Phase.FALL,Phase.ROUT]: continue
		if not book.plans[ward.team].resolve.cover or n.safe>0. or now-n.onset>2.5: continue
		waiting.append(i)
	waiting.sort_custom(func(i: int,j: int)->bool: return _urgency(groups[i])>_urgency(groups[j]))
	for i in waiting:
		var ward := groups[i]
		var at := _contact(ward,pitch,groups)
		if at==Vector2.INF:
			if ward.nerve.foes==0: continue
			at = ward.centre-Vector2(ward.members[0].dir*pitch*1.4,0.)
		_seek(groups,i,at,false,now,pitch,cut,floors[ward.team])

	if with_rotation:
		for side in 2: Rotation.offer(groups,side,book.plans[side],now,pitch,floors[side])

static func _urgency(s: Sector) -> float:
	return s.engaged*2.+s.nerve.behind+minf(s.nerve.foes,10.)-(5. if s.nerve.phase==Phase.ROUT else 0.)

# 以正在逼近的敌兵为参照。不能令接替队跟着撤兵一路倒退。
static func _contact(ward: Sector, pitch: float, groups: Array[Sector]) -> Vector2:
	var dir := ward.members[0].dir
	var sum := Vector2.ZERO
	var weight := 0.
	for b in ward.members:
		var enemy := b.foe as Sector.Field.Foot
		if not enemy or enemy.man.hp<=0. or not enemy.man.deployed: continue
		# 本拍个人职责已清空。掩护只能依据刚完成评估的敌队士气状态。
		if groups[enemy.company].nerve.phase in [Phase.ROUT,Phase.LOST]: continue
		var w := 3. if b.contact else 1.
		sum += enemy.p*w
		weight += w
	if weight==0.: return Vector2.INF
	var offset := (sum/weight-ward.centre)/pitch
	return ward.centre+Vector2(dir*clampf(offset.x*dir-1.15,-2.,1.4),clampf(offset.y,-2.,2.))*pitch

static func _seek(groups: Array[Sector], index: int, at: Vector2, rescue: bool, now: float, pitch: float, cut: Dictionary,keep: int) -> void:
	var ward := groups[index]
	var spend := rescue or Pool.count(ward.team,groups,now)>keep
	var best := INF
	var pick := -1
	for j in groups.size():
		var s := groups[j]
		if s.team!=ward.team or j==index or s.nerve.escort>=0 or cut.has(j) or s.thrust.is_finite() or s.assigned>=0 or s.nerve.unavailable(): continue
		if s.controlled() or s.request>=0: continue
		if not rescue and s.standby and (not spend or not Pool.available(s,now)): continue
		if s.members.size()<5 or not s.members[0].active or s.nerve.cohesion<60. or s.nerve.morale<58.: continue
		if s.engaged*4>s.members.size() or (not s.mobile and s.engaged>0): continue
		var gap := (s.centre-at)/pitch
		if gap.x*s.members[0].dir>2. or gap.length()>(24. if rescue else 7.5): continue
		if not rescue and absf(gap.y)>7.: continue
		var score := gap.length()+absf(gap.y)*.95+s.engaged*1.5+(0. if s.mobile else 4.)
		if not s.standby and s.nerve.foes>0: score += 2.
		if rescue and s.column: score -= 6.
		if score<best:
			best = score
			pick = j
	if pick<0: return
	var helper := groups[pick]
	var h := helper.nerve
	ward.nerve.escort = pick
	h.covering = index
	h.reason = ("接应受阻的 #%d" if rescue else "接替撤离的 #%d")%index
	h.rescue = rescue
	h.intercept = at
	h.until = now+clampf(4.+helper.centre.distance_to(at)/3.5,5.,14.)
	helper.standby = false
	helper.column = false
