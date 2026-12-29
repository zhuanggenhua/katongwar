extends RefCounted
## 一支机动分队绕过被牵制的外肩。在外线被拦住时转为普通近战，目标脱离则撤销任务。
const Sector := preload("res://scripts/field_line/sector.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Kind := Plan.Branch.Kind
const Leg := Sector.Order.Leg
var _next := 0.
var candidate: Sector
var band := 0
## scan 只给出候选，直到军团批准 assign 才占用该队。eta 以秒计，不含接敌后的交战时间。
var mark_id := -1
var goal := Vector2.INF
var eta := INF
var opportunity := 0.

func scan(side: int, pool: Array[Sector], troops: Array[Sector], f: Front, plan: Plan, now: float, occupied_band := -1, occupied: Array[Vector2] = [], primary := true) -> void:
	candidate = null
	mark_id = -1
	goal = Vector2.INF
	eta = INF
	opportunity = 0.
	if now<_next or f.joined<8 or plan.weights[3]<=0. or f.loss>.55: return
	var threshold := INF
	for branch in plan.branches:
		if branch.kind==Kind.WHEEL and branch.enabled: threshold = branch.threshold
	var best := -INF
	for index in [0,4]:
		if index==occupied_band: continue
		var z := -1. if index==0 else 1.
		if f.contact[index]<2 or f.hostiles[index]<5: continue
		var mark := _shoulder(side,troops,z,f)
		if mark<0: continue
		var anchor := troops[mark]
		var edge := outside(anchor,z,f.width)
		if (edge.y-anchor.centre.y)*z>11.*f.width: continue
		if occupied.any(func(at: Vector2)->bool: return at.distance_to(edge)<4.*f.width): continue
		# 敌军外肩多人正被牵制时，即使双方总人数相当，机动队也有侧击机会。
		var pinned := clampf(float(anchor.engaged)/anchor.members.size()*3.,0.,1.)
		var opening := 1.+f.advantage[index]+pinned*.6
		if _contested(side,troops,edge,z,f): continue
		if opening<threshold: continue
		for s in pool:
			if s.rejected==Kind.WHEEL or s.nerve.cohesion<80. or s.members.size()<8: continue
			var delta := (edge-s.centre)/f.width
			if delta.x*f.dir<2. or absf(delta.y)>21. or s.centre.y*z<=0.: continue
			var cost := delta.length()
			# 队心到转弯点的路程过长时，外肩往往已经撤下。优先选本翼前出的队伍。
			if cost>30. or not _available(s,f,index,primary): continue
			var arrival := _travel_time(s,edge,anchor,f)
			var score := opening*3.-arrival*Sector.Field.SPEED/f.width+(6. if s.wing else 0.)
			if score>best:
				best = score
				candidate = s
				band = index
				mark_id = mark
				goal = edge
				eta = arrival
				opportunity = opening

static func _travel_time(s: Sector, edge: Vector2, enemy: Sector, f: Front) -> float:
	# 与 waypoint 共用三个路段。直达目标的距离没有计入外移和越肩。
	var entry := _entry(s.centre,edge,s.formation.depth,f)
	var turn := edge+Vector2(f.dir*1.9*f.width,0.)
	var contact := maxf(0.,turn.distance_to(enemy.centre)-s.formation.depth*.5-f.width)
	var pace := s.members[0].pace
	var path := s.centre.distance_to(entry)+entry.distance_to(turn)+contact
	return path/(pace if pace>0. else Sector.Field.SPEED)

static func _entry(origin: Vector2, edge: Vector2, depth: float, f: Front) -> Vector2:
	var approach := depth*.5+3.*f.width
	return Vector2(origin.x+f.dir*maxf(0.,(edge.x-origin.x)*f.dir-approach),edge.y)

func can_assign(pool: Array[Sector], f: Front, primary: bool) -> bool:
	return candidate!=null and pool.has(candidate) and _available(candidate,f,band,primary)

static func _available(chosen: Sector, f: Front, index: int, primary: bool) -> bool:
	if chosen.standby or chosen.controlled() or chosen.request>=0: return false
	if primary: return true
	# 兼顾侧攻时须留足本翼正面，不能在势均力敌时先抽空第二梯队。
	if f.pressure[index]>.5: return false
	var committed := 0.
	for b in chosen.members:
		if f.band(b.p.y)==index: committed += f.effective(b,index)
	return f.friends[index]-committed>=f.enemies[index]*.9

func assign(pool: Array[Sector], troops: Array[Sector], f: Front, plan: Plan, now: float, primary: bool) -> bool:
	if not can_assign(pool,f,primary): return false
	var chosen := candidate
	pool.erase(chosen)
	chosen.revision += 1
	chosen.request = Kind.WHEEL
	chosen.mandate = opportunity
	chosen.flank_mark = mark_id
	chosen.mission.original_mark = mark_id
	chosen.flank_lost = now
	chosen.flank_point = troops[mark_id].centre
	chosen.target = goal
	var path := absf(goal.x-chosen.centre.x)+absf(goal.y-chosen.centre.y)+12.*f.width
	chosen.expiry = now+path/2.8
	_next = now+plan.commitment
	return true

# 外侧走廊出现另一支成建制的迎面纵队时，优先评估另一翼。只看实际位置、速度。
static func _contested(side: int,troops: Array[Sector],at: Vector2,z: float,f: Front) -> bool:
	for s in troops:
		if s.team==side or s.members.size()<5 or s.nerve.phase!=Sector.Resolve.Phase.LINE or s.engaged>=2: continue
		var delta := (s.centre-at)/f.width
		if (delta.y*z< -12. or delta.y*z>4.) or absf(delta.x)>16.: continue
		var n := 0
		for b in s.members:
			if b.active and (b.man.velocity.z*z>b.pace*.25 or (delta.y*z> -3. and b.man.velocity.x*f.dir< -b.pace*.35)): n += 1
		if n*2>=s.members.size(): return true
	return false

static func _shoulder(side: int, troops: Array[Sector], sign_z: float, f: Front) -> int:
	var mark := -1
	var outer := 0.
	for i in troops.size():
		var s := troops[i]
		if s.team==side or s.members.size()<6 or s.engaged<2 or s.nerve.phase!=Sector.Resolve.Phase.LINE: continue
		var span := s.centre.y*sign_z
		if span<=outer or span<9.*f.width: continue
		outer = span
		mark = i
	return mark

static func _pinned(enemy: Sector, ignore: int) -> bool:
	if enemy.engaged<2: return false
	var n := 0
	for foot in enemy.members:
		if not foot.contact or not foot.foe or foot.foe.company==ignore: continue
		if not foot.foe.active or not foot.foe.man.deployed or foot.foe.man.hp<=0.: continue
		n += 1
		if n>=2: return true
	return false

static func _within_wing(s: Sector, enemy: Sector, p: float) -> bool:
	# 外移时看外侧通道，回切后用本队当前阵位。旧转弯点可能已在二十个肩距之外。
	var line: float = s.target.y if s.flank_stage<Leg.TURN else s.centre.y
	return enemy.centre.y*s.target.y>0. and absf(enemy.centre.y-line)<=20.*p

static func _replacement(s: Sector,troops: Array[Sector],p: float,own: int) -> int:
	# 先筛本翼可接续的局部目标。整条阵线上最靠外的队伍未必在这个战段内。
	var z := signf(s.target.y)
	var next := -1
	var outer := -INF
	for i in troops.size():
		var enemy := troops[i]
		if i==s.flank_mark or enemy.team==s.team or enemy.nerve.phase!=Sector.Resolve.Phase.LINE: continue
		if enemy.members.size()<6 or enemy.centre.y*z<9.*p: continue
		if enemy.centre.distance_to(s.flank_point)>7.*p or not _within_wing(s,enemy,p): continue
		if not _pinned(enemy,own): continue
		if enemy.centre.y*z<=outer: continue
		outer = enemy.centre.y*z
		next = i
	return next

static func track(s: Sector,troops: Array[Sector],f: Front,now: float) -> bool:
	if s.controlled(): return false
	var task := s.mission
	task.loss_reason = ""
	if now>=s.expiry:
		task.loss_reason = "军令期满"
		return false
	if s.flank_mark<0 or s.flank_mark>=troops.size() or troops[s.flank_mark].team==s.team:
		task.loss_reason = "无有效侧翼目标"
		return false
	var mark := troops[s.flank_mark]
	var own := s.members[0].company if not s.members.is_empty() else -1
	if mark.nerve.phase!=Sector.Resolve.Phase.LINE:
		task.loss_reason = "侧翼目标已撤离"
	elif mark.members.size()<4:
		task.loss_reason = "侧翼目标失去建制"
	elif task.engaged():
		# 侧压已经建立，原先的正面牵制解除也不改派。
		if task.pivot.is_finite() and task.pivot.y*s.target.y>0.: s.target = task.pivot
		return true
	elif not _within_wing(s,mark,f.width):
		task.loss_reason = "侧翼目标越出该翼"
	elif _pinned(mark,own) or (s.flank_stage>=Leg.TURN and task.close_mark==s.flank_mark):
		# 回切时本队已经够得到指定队，允许继续贴住。它没有给别的机动队制造牵制证据。
		s.flank_lost = now
	elif now-s.flank_lost>1.5:
		task.loss_reason = "侧翼目标脱离牵制"
	if not task.loss_reason.is_empty():
		if task.engaged(): return false
		# 老目标已经撤离但前排还在近战，解除原令交回自卫。禁止从交战中直接改派邻队。
		var locked := 0
		for b in s.members:
			if b.contact and b.foe and b.foe.company==s.flank_mark and b.foe.man.hp>0. and b.foe.man.deployed: locked += 1
		if locked>=2:
			task.loss_reason += "，原地自卫"
			return false
		if task.intercepted(s.members.size()):
			task.loss_reason = "被邻队截住，转入自卫"
			return false
		var adjacent := _replacement(s,troops,f.width,own)
		if adjacent<0:
			task.loss_reason += "，无可接续邻队"
			return false
		s.flank_mark = adjacent
		s.flank_lost = now
		task.loss_reason = ""
		mark = troops[adjacent]
	# 转弯当拍便要朝向侧肩。下一次军团决策可能在半秒后，不能在这段时间直奔敌队中心。
	var z: float = signf(s.target.y)
	task.turn_point = _shoulder_contact(mark,z,f,own)
	if s.flank_stage>=Leg.TURN:
		_turn(s)
		return true
	_approach(s,mark,z,f,own)
	return true

static func _approach(s: Sector, mark: Sector, z: float, f: Front, own: int) -> void:
	# 路径净空取实际被牵制的外肩，远处其它列和后撤散兵不能把转弯点无限推远。
	var edge: Vector2 = outside(mark,z,f.width,own)
	var rim: float = mark.centre.y*z
	for b: Sector.Field.Foot in mark.members:
		if b.active and absf(b.p.x-edge.x)<3.*f.width and b.p.distance_squared_to(mark.centre)<25.*f.width*f.width:
			rim = maxf(rim,b.p.y*z)
	edge.y = z*maxf(edge.y*z,rim+s.formation.width*.5+f.width)
	if s.flank_stage==Leg.PASS and (s.centre.x-mark.centre.x)*f.dir<0.:
		edge.y = z*maxf(edge.y*z,s.centre.y*z)
	s.target = s.target.move_toward(edge,f.width*1.2)
	s.flank_point = Vector2(s.target.x,mark.centre.y)

static func _turn(s: Sector) -> void:
	var aim: Vector2 = s.mission.turn_point
	if s.mission.close_mark>=0 and s.mission.close_mark==s.flank_mark and s.mission.close_point.y*s.target.y>0.:
		aim = s.mission.close_point
	if not aim.is_finite() or aim.y*s.target.y<=0.: return
	s.flank_point = aim
	s.target = aim

static func _shoulder_contact(mark: Sector, z: float, f: Front, own: int) -> Vector2:
	var edge := -INF
	var at := mark.centre
	for b in mark.members:
		if not b.active or not b.contact or not b.foe or b.foe.company==own: continue
		if not b.foe.active or not b.foe.man.deployed or b.foe.man.hp<=0.: continue
		if b.p.distance_squared_to(mark.centre)>16.*f.width*f.width: continue
		if b.p.y*z<=edge: continue
		edge = b.p.y*z
		at = b.p+Vector2(f.dir*f.width,0.)
	return at

static func outside(mark: Sector, sign_z: float, p: float, ignore := -1) -> Vector2:
	var far := 0.
	var front := 0.
	var count := 0
	for b in mark.members:
		if not b.contact: continue
		if ignore>=0 and b.foe and b.foe.company==ignore: continue
		var r := (b.p-mark.centre)/p
		if r.length_squared()>25.: continue
		far = maxf(far,r.y*sign_z)
		front += r.x
		count += 1
	var outside := clampf(far,1.5,2.6)+3.05
	return mark.centre+Vector2(front/maxi(1,count),sign_z*outside)*p

static func waypoint(s: Sector,f: Front) -> Vector2:
	var at := s.target
	var p := f.width
	var z := signf(at.y)
	if s.flank_stage==0:
		# 路标给队心。按队首到队心的距离在敌线前留出转弯空间，避免把后排纵深再算一次。
		at = _entry(s.start,s.target,0. if s.controlled() else s.formation.depth,f)
		var outside := 0
		for b in s.members:
			if (at.y-b.p.y)*z<2.75*p: outside += 1
		if outside*3<s.members.size()*2 or absf(s.centre.y-at.y)>=1.4*p: return at
		s.flank_stage = 1
	if s.flank_stage==1:
		at.x = s.flank_point.x+f.dir*1.9*p
		var advance := (s.centre.x-s.flank_point.x)*f.dir/p
		var passed := 0
		for b in s.members:
			if (b.p.x-s.flank_point.x)*f.dir>0. and (b.p.y-s.flank_point.y)*z>2.*p: passed += 1
		# 自动迂回用实际越肩人数决定内切进度。少数先头兵不能把后排带回正面。
		var progress := float(passed)/maxi(1,s.members.size())
		var bend := smoothstep(-3.,.2,advance) if s.controlled() else smoothstep(1./3.,2./3.,progress)
		at.y = lerpf(at.y,s.flank_point.y+z*3.3*p,bend)
		if passed*3<s.members.size()*2: return at
		s.flank_stage = 2
		if not s.controlled(): _turn(s)
	return s.flank_point
