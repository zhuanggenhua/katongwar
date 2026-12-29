extends RefCounted
## 每军一份。撤离记忆以原编制去重，按相邻交锋位置合并。
const Sector := preload("res://scripts/field_line/sector.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Phase := Sector.Resolve.Phase
const MEMORY := 5.
var _losses := {}
var _seen := {}
var _expires := 0.
var _centre := Vector2.ZERO
var _half := 0.
var _pivot := 0.
var _guards := [-1,-1]
var _posts := [Vector2.ZERO,Vector2.ZERO]
var _ready := [0.,0.]
var contracting := false

func _observe(side: int, groups: Array[Sector], now: float, pitch: float) -> void:
	for id: int in _losses.keys():
		if now-_losses[id].time>MEMORY: _losses.erase(id)
	for i in groups.size():
		var s := groups[i]
		if s.team!=side or s.members.is_empty(): continue
		if s.nerve.phase==Phase.LINE:
			_seen.erase(i)
			continue
		if _seen.has(i) or not s.fought or s.nerve.phase==Phase.FORM: continue
		_seen[i] = true
		if s.nerve.planned: continue
		_losses.erase(i)
		for recent in _losses.values():
			if s.centre.distance_to(recent.pos)<11.*pitch:
				_expires = now+5.
				_pivot = (s.centre.y+recent.pos.y)*.5
				break
		_losses[i] = {"pos":s.centre,"time":now}

func apply(side: int, groups: Array[Sector], f: Front, plan: Plan, now: float, scattered: bool, dispatch: bool) -> void:
	var p := f.width
	_observe(side,groups,now,p)
	contracting = false
	var active: Array[Sector] = []
	var pool: Array[int] = []
	var centre := Vector2.ZERO
	var weight := 0.
	var stock := 0
	for i in groups.size():
		var s := groups[i]
		if s.team!=side or s.controlled() or s.members.is_empty(): continue
		s.normal = Vector2(f.dir,0.)
		if s.nerve.phase!=Phase.LINE or not s.members[0].active: continue
		if s.engaged>0 and not s.column and s.members.size()>=4:
			active.append(s)
			var w := minf(6.,s.engaged+1.)
			centre += s.centre*w
			weight += w
		if s.nerve.unavailable() or s.nerve.escort>=0 or not s.breach_order.is_empty() or s.thrust.is_finite() or s.assigned>=0 or s.column or s.request>=0: continue
		if s.standby:
			if not Pool.available(s,now): continue
			stock += 1
		if s.engaged>0 or s.members.size()<5 or s.distance<2.2 or s.nerve.morale<plan.resolve.withdraw: continue
		if (not s.fought and not s.mobile) or (s.standby and not dispatch): continue
		pool.append(i)
	if scattered or active.size()<2 or f.joined<4:
		_guards = [-1,-1]
		return
	centre /= weight
	var width := clampf(float(f.own_count)/11.,6.,30.)*p
	if _half==0.:
		_centre = centre
		_half = width
	_centre = _centre.move_toward(centre,.65*p)
	_half = move_toward(_half,width,.55*p)
	# 连续溃退是短期触发。实际可用兵力已撑不起原正面时，继续收拢外肩。
	var depleted := f.loss>=.30
	contracting = plan.resolve.contract and (now<_expires or depleted)
	var keep := Pool.floor_size(plan,f)
	for k in 2:
		var sign_z := -1. if k==0 else 1.
		var end := active[0].centre
		for s in active:
			if s.centre.y*sign_z>end.y*sign_z: end = s.centre
		var outside := _outside(side,groups,end,sign_z,f)
		if contracting and absf(end.y-_centre.y)>_half+4.*p:
			_guards[k] = -1
			continue
		if plan.resolve.flank_guard and outside!=Vector2.INF:
			var target := end+Vector2(-f.dir*2.4,sign_z*3.2)*p
			var guard := _pick(pool,groups,target,p,stock>keep,_guards[k])
			if guard>=0:
				var s := groups[guard]
				if s.standby: stock -= 1
				pool.erase(guard)
				_guards[k] = guard
				_posts[k] = target
				_ready[k] = now+1.5
				s.discipline = "护翼"
				s.bearing = target
				s.normal = Vector2(f.dir*.64,sign_z*.77).normalized()
		elif plan.resolve.flank_guard and now<_ready[k] and _guards[k] in pool and (not groups[_guards[k]].standby or stock>keep):
			var s := groups[_guards[k]]
			s.bearing = _posts[k]
			if s.standby: stock -= 1
			pool.erase(_guards[k])
			s.discipline = "护翼"
			s.normal = Vector2(f.dir*.64,sign_z*.77).normalized()
		else: _guards[k] = -1
	var occupied: Array[Vector2] = []
	for guard in groups:
		if guard.team!=side: continue
		if guard.nerve.covering>=0: occupied.append(guard.nerve.intercept)
		if guard.mission.owns(guard.request,guard.revision) and (guard.request==Pool.Kind.RELIEF or guard.mission.purpose==Sector.Order.Purpose.FOLLOW):
			occupied.append(guard.target)
	if plan.resolve.contract:
		_handover(pool,groups,f,occupied,now,stock-keep)
	if not contracting: return
	# 两肩向仍有接战部队的中心折回，前列继续自卫。队心先退到邻段背后，再接入缩短的阵线。
	for s in groups:
		if s.team!=side or s.controlled() or s.members.is_empty() or s.nerve.phase!=Phase.FALL or s.nerve.planned: continue
		if now-s.nerve.onset>.26: continue
		var offset := clampf((_centre.y-s.centre.y)*.4,-5.*p,5.*p)
		s.nerve.anchor.y = s.centre.y+offset
	# 按横向顺序折回，每队占一个互不重叠的补线位置。保留仍在接战的队伍。
	var anchors: Array[Vector2] = []
	for front in active: anchors.append(front.centre)
	pool.sort_custom(func(a: int,b: int)->bool: return absf(groups[a].centre.y-_centre.y)<absf(groups[b].centre.y-_centre.y))
	for i in pool:
		var s := groups[i]
		if s.standby or not s.fought: continue
		var delta := s.centre.y-_centre.y
		if absf(delta)<_half and (now>=_expires or absf(s.centre.y-_pivot)>9.*p or f.contact[f.band(s.centre.y)]>=5): continue
		var at := _post(s,f,occupied,anchors)
		if not at.is_finite() or at.distance_to(s.centre)<p*1.5: continue
		if absf(at.y-s.centre.y)>4.*p and (s.centre.x-at.x)*f.dir>1.5*p:
			at.y = move_toward(s.centre.y,at.y,1.5*p)
			at = _vacant(at,occupied,f)
			if not at.is_finite(): continue
		occupied.append(at)
		s.discipline = "缩线"
		s.bearing = at

# 已经撤下但无人接替的分队，在最后的交锋位置留下短时空位。优先让脱战友队接替。
# 当前线整体已经离开时不再向原地逆行，不能与掩护队重复占位。
func _handover(pool: Array[int],groups: Array[Sector],f: Front,occupied: Array[Vector2],now: float,spare: int) -> void:
	var used := 0
	var p := f.width
	for id: int in _losses:
		var loss: Dictionary = _losses[id]
		if now-loss.time>3.5 or groups[id].nerve.escort>=0 or pool.is_empty(): continue
		var at: Vector2 = loss.pos
		var band := f.band(at.y)
		if f.contact[band]<2 or absf(at.x-f.line[band])>4.*p: continue
		at.x = f.line[band]-f.dir*1.7*p
		var covered := false
		for s in groups:
			if s.team!=groups[id].team or s.members.is_empty() or s.nerve.phase!=Phase.LINE: continue
			if s.engaged>0 and s.centre.distance_to(at)<3.6*p: covered = true
		for other in occupied:
			if other.distance_to(at)<4.*p: covered = true
		if covered: continue
		var pick := _pick(pool,groups,at,p,used<spare,loss.get("helper",-1))
		if pick<0: continue
		loss.helper = pick
		var next := groups[pick]
		if next.standby:
			next.standby = false
			next.clear_since = now
			used += 1
		next.discipline = "补线"
		next.bearing = at
		next.normal = Vector2(f.dir,0.)
		occupied.append(at)
		pool.erase(pick)

func _vacant(at: Vector2,occupied: Array[Vector2],f: Front) -> Vector2:
	for row in 3:
		var blocked := false
		for goal in occupied:
			if at.distance_to(goal)<3.4*f.width:
				blocked = true
				break
		if not blocked: return at
		at.x -= 3.5*f.width*f.dir
	return Vector2.INF

func _post(s: Sector,f: Front,occupied: Array[Vector2],anchors: Array[Vector2]) -> Vector2:
	var p := f.width
	var z := clampf((s.centre.y-_centre.y)*.78,-_half,_half)
	var best := INF
	var post := Vector2.INF
	for j in range(-5,6):
		var y := _centre.y+clampf(z+j*2.*p,-_half,_half)
		var x := minf(f.line[f.band(y)]*f.dir,_centre.x*f.dir+2.*p)
		var at := Vector2((x-1.6*p)*f.dir,y)
		var slot := _vacant(at,occupied,f)
		if not slot.is_finite(): continue
		var cost := (absf(y-_centre.y-z)+absf(slot.x-at.x)*1.25)/p
		at = slot
		for other in anchors:
			cost += maxf(0.,4.5-at.distance_to(other)/p)*2.5
		if cost<best:
			post = at
			best = cost
	return post

# 只响应越过侧端、可能切入侧后的在列敌群。孤兵与逃兵不牵动整队。
func _outside(side: int,groups: Array[Sector],end: Vector2,sign_z: float,f: Front) -> Vector2:
	for s in groups:
		if s.team==side or s.members.size()<5 or not s.members[0].active or s.nerve.phase!=Phase.LINE: continue
		var d := (s.centre-end)/f.width
		if d.y*sign_z>2.4 and d.x*f.dir<6. and d.length()<11.: return s.centre
	return Vector2.INF

func _pick(pool: Array[int],groups: Array[Sector],at: Vector2,p: float,spare: bool,current: int) -> int:
	var best := INF
	var choice := -1
	for i in pool:
		var s := groups[i]
		if s.standby and not spare or s.nerve.cohesion<55.: continue
		var distance := s.centre.distance_to(at)/p
		if distance>12.: continue
		var cost := distance-(3. if i==current else 0.)
		if cost<best:
			best = cost
			choice = i
	return choice
