extends RefCounted
## 两肩尚在交战时，从实际空出的正面选一队穿插。记录首次观察到的肩线，避免把目标推着走。
const Sector := preload("res://scripts/field_line/sector.gd")
const Doctrine := preload("res://scripts/field_line/doctrine.gd")
const Field := Sector.Field
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const PROGRESS_TIMEOUT := 2.75
var company: Sector
var support: Sector
var peak := 0.
var progress := 0.
var ready := 0.

func cancel(s: Sector) -> void:
	if company==s:
		company.thrust = Vector2.INF
		company = null
		_release()
	elif support==s:
		_release()

func plan(side: int, units: Array[Sector], guards: Array, enemies: Array, book: Doctrine, p: float, now: float) -> void:
	var policy := book.plans[side]
	var enabled := book.dispatch and policy.penetrate and policy.weights[1]>0.
	var dir := 1.-2.*side
	if company and (company.controlled() or company.request>=0): cancel(company)
	if company:
		var depth := (company.centre.x-company.thrust.x)*dir/p
		var limit := policy.leash*.75
		# 越过限深后只履行已经批准的交接。挤出上限或退回后再探头都不计新进展。
		if depth>=limit:
			peak = maxf(peak,limit)
		elif depth>peak+.25:
			peak = depth
			progress = now
		var linked := peak<limit or _support_valid()
		if enabled and linked and not company.nerve.unavailable() and company.members.size()>=book.minimum_column and now-progress<PROGRESS_TIMEOUT and company.dispersion<4.:
			return
		cancel(company)
		ready = now+1.5
	if not enabled or now<ready or guards.size()<4: return
	var edge := guards.duplicate()
	edge.sort_custom(func(a: Field.Foot,b: Field.Foot)->bool: return a.p.y<b.p.y)
	var best := 1.
	var throat := Vector2.INF
	for i in range(1,edge.size()):
		var a: Vector2 = edge[i-1].p
		var b: Vector2 = edge[i].p
		var width := (b.y-a.y)/p
		if width<4. or width>2.*book.shoulder_span or absf(a.x-b.x)>p*minf(width,6.): continue
		var at := (a+b)*.5
		var resistance := 0
		for e: Field.Foot in enemies:
			if absf(e.p.y-at.y)>1.8*p or absf(e.p.x-at.x)>2.*p: continue
			if units[e.company].nerve.phase==Sector.Resolve.Phase.LINE: resistance += 1
		if resistance>2: continue
		for s in units:
			if s.team!=side or s.members.size()<book.minimum_column or not s.members[0].active: continue
			if s.nerve.unavailable() or s.nerve.escort>=0 or s.assigned>=0 or s.column or s.request>=0 or s.controlled(): continue
			if s.standby: continue
			if s.dispersion>3. or s.engaged*3>s.members.size() or s.nerve.morale<policy.resolve.rally: continue
			var delta := (at-s.centre)/p
			if delta.x*dir<0. or delta.x*dir>book.response_radius or absf(delta.y)>minf(4.,width*.55): continue
			if not s.fought and not s.mobile: continue
			if units[edge[i-1].company].nerve.unavailable() and units[edge[i].company].nerve.unavailable(): continue
			if s.nerve.main<book.minimum_column or delta.length()>9.: continue
			if s.fought and s.members.size()*2<=s.strength: continue
			var score := minf(width,9.)-resistance+float(s.nerve.main)*1.2-delta.length()-absf(delta.y)+s.nerve.morale*.08
			if score>best:
				best = score
				company = s
				throat = at
	if not company: return
	company.thrust = throat
	company.discipline = ""
	peak = (company.centre.x-throat.x)*dir/p
	progress = now

func _release() -> void:
	if support: support.thrust = Vector2.INF
	support = null

func _support_valid() -> bool:
	if not support or support.controlled() or support.request>=0 or support.nerve.unavailable(): return false
	return support.members.size()>=5 and support.engaged*2<support.members.size()

# 先释放不再有效的在途关系。新后跟队和普通接应需要竞争同一批机动队。
func maintain() -> void:
	if support and (not company or not _support_valid()):
		_release()

# 只在刚穿插或确实刷新推进里程的这一拍允许远援。倒退后小幅回弹不能续期。
func can_arrive(now: float, eta: float) -> bool:
	return now==progress or now+eta<progress+PROGRESS_TIMEOUT

# 旁队贴着先锋并不等于有人守后路。检查接应位置、朝向和是否已受命离开。
# 正在评估的队伍不能先把自己算成支援，再被派去别处。
func guarded_by_others(units: Array[Sector], helper: Sector, p: float) -> bool:
	var at := rear_anchor(p)
	var dir := company.members[0].dir
	for ally in units:
		if ally==company or ally==helper or not ally.in_support_range(company.centre,company.team,p): continue
		if (company.centre.x-ally.centre.x)*dir<=0. or ally.centre.distance_to(at)>=4.*p: continue
		if ally.nerve.unavailable() or ally.nerve.escort>=0 or ally.assigned>=0 or ally.column: continue
		if ally.controlled() or (ally.request>=0 and ally.target.distance_to(at)>=4.*p): continue
		if ally.engaged*2>=ally.members.size(): continue
		return true
	return false

func propose(units: Array[Sector], pool: Array[Sector], p: float, allow_standby := false) -> Sector:
	if not company or support or company.members.is_empty(): return null
	var axis := Vector2(company.members[0].dir,0.)
	var lead := (company.centre-company.thrust).dot(axis)/p
	if lead< -1.5: return null
	for other in units:
		if other.team==company.team and other.mission.purpose==Sector.Order.Purpose.FOLLOW and other.mission.owns(other.request,other.revision) and other.mission.lead_id==company.members[0].company:
			return null
	var best := INF
	var post := rear_anchor(p)
	var picked: Sector
	for s in pool:
		if s==company or s.team!=company.team or s.members.size()<6 or not s.members[0].active: continue
		if s.nerve.unavailable() or s.assigned>=0 or s.column or s.nerve.escort>=0 or s.request>=0 or s.controlled(): continue
		if (s.standby and not allow_standby) or not s.mobile or s.engaged>0 or s.nerve.cohesion<65.: continue
		var offset := (s.centre-company.thrust)/p
		if offset.dot(axis)>lead-1. or absf(offset.y)>5.: continue
		# 原来的同段范围只管入围，派哪队按真实接应点和沿路友军判断。
		if offset.length()+absf(offset.y)*.6>=10.: continue
		if not Pool.can_reach_post(s,post,units,p): continue
		var eta := Pool.travel_time(s,post,units,p)
		if eta<best:
			best = eta
			picked = s
	return picked

func commit(chosen: Sector) -> void:
	support = chosen
	support.standby = false
	support.post = Vector2.INF
	support.thrust = company.thrust
	support.discipline = ""

func rear_anchor(p: float) -> Vector2:
	var axis := Vector2(company.members[0].dir,0.)
	var lead := (company.centre-company.thrust).dot(axis)/p
	return company.thrust+axis*minf(.5,lead-3.5)*p

# 限深看本地支撑，派后跟则看入口值守。仍在并肩接战的友队可以托住侧肩，
# 即便已受命远调。脱离交手后按该队有效目标判断，沿用原支援半径。
func _local_support(units: Array[Sector], p: float) -> Array:
	for ally in units:
		if ally==company or not ally.in_support_range(company.centre,company.team,p): continue
		if ally.engaged>=2: return [ally]
		var goal := ally.centre
		if ally.controlled():
			var task := ally.mission
			if task.phase==task.Phase.HOLD: goal = task.destination
			elif task.mode==task.Mode.WITHDRAW: continue
			elif task.mode==task.Mode.FLANK and task.leg<task.Leg.TURN: goal = ally.target
			else:
				var id := task.mark if task.mark>=0 else ally.prey
				if id<0 or id>=units.size(): continue
				goal = units[id].centre
		elif ally.nerve.covering>=0: goal = ally.nerve.intercept
		elif ally.request>=0: goal = ally.target
		elif ally.assigned>=0: goal = ally.movement_goal
		elif not ally.discipline.is_empty(): goal = ally.bearing
		elif ally.pursuit_target.is_finite(): goal = ally.pursuit_target
		if company.in_support_range(goal,company.team,p): return [ally]
	return []

func advance(p: float,units: Array[Sector],book: Doctrine,now: float) -> void:
	var s := company
	if not s or s.controlled() or s.nerve.unavailable(): return
	var axis := Vector2(s.members[0].dir,0.)
	var lead := (s.centre-s.thrust).dot(axis)/p
	# 脱离两肩、正面被拖住时收拢队尾，避免把一队拉成细长的追击链。
	if support:
		support.breach_order = "接应突击"
		var anchor := rear_anchor(p)
		support.movement_goal = anchor
		support.formation.update(support,p,now,axis)
		support.formation.order(support,anchor,true)
	var stalled := lead>3. and s.engaged*2>=s.members.size()
	var leash := book.plans[s.team].leash
	var stride := s.supported_step(_local_support(units,p),p,lead,leash*.5,.18 if stalled else 1.75)
	if support:
		var limit := leash*.75
		stride = minf(0. if peak>=limit else stride,limit-lead)
	var point := s.thrust+axis*(lead+stride)*p
	s.breach_order = "收拢待援" if stalled else "穿插突击"
	if stride<=0.: s.breach_order = "稳住缺口"
	s.movement_goal = point
	var file := s.members.duplicate()
	file.sort_custom(func(a: Field.Foot,b: Field.Foot)->bool: return a.p.dot(axis)>b.p.dot(axis))
	var width := clampi(roundi(sqrt(file.size())),3,5)
	for j in range(0,file.size(),width):
		var row := file.slice(j,j+width)
		row.sort_custom(func(a: Field.Foot,b: Field.Foot)->bool: return a.p.y<b.p.y)
		var depth := ((file.size()-1)*.5-j-(row.size()-1)*.5)/width
		for k in row.size():
			var u: Field.Foot = row[k]
			u.reserve = false
			var offset := Vector2(depth*axis.x,k-(row.size()-1)*.5)
			u.penetrating = stride>.2
			u.offer(Field.Intent.FORM,point+offset*p,axis,true)
