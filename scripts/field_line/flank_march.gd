extends RefCounted
## 分队绕过被牵制的外肩。目标撤离后复核同翼邻队，仍被拦截则交回近战。
const Sector := preload("res://scripts/field_line/sector.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Kind := Plan.Branch.Kind
const Leg := Sector.Order.Leg
const ContactFront := preload("res://scripts/field_line/engagement_front.gd")
const Access := preload("res://scripts/field_line/maneuver_access.gd")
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
		var pin := ContactFront.new()
		pin.read(anchor,troops,-1)
		var edge := outside(anchor,z,f.width,-1,pin)
		if (edge.y-anchor.centre.y)*z>11.*f.width: continue
		if occupied.any(func(at: Vector2)->bool: return at.distance_to(edge)<4.*f.width): continue
		# 敌军外肩多人正被牵制时，即使双方总人数相当，机动队也有侧击机会。
		var pinned := clampf(float(pin.edge.size())/maxi(1,anchor.body.count)*3.,0.,1.)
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
			var stage := Sector.Order.Mounted.staging(s,anchor,edge,f.width)
			if not _reachable(s,troops,f,mark,pin.shoulder(z,f.dir,f.width),stage,Leg.OUT): continue
			var arrival := _travel_time(s,stage,anchor,f)
			var score := opening*3.-arrival*Sector.Field.SPEED/f.width+(6. if s.wing else 0.)
			if score>best:
				best = score
				candidate = s
				band = index
				mark_id = mark
				goal = stage
				eta = arrival
				opportunity = opening

static func _reachable(s: Sector, troops: Array[Sector], f: Front, mark: int, point: Vector2, edge: Vector2, leg: int) -> bool:
	if not Access.can_leave(s,troops,mark): return false
	var origin := s.start if s.request==Kind.WHEEL else s.centre
	var target := troops[mark].centre
	if s.request==Kind.WHEEL: target.x = edge.x
	var path := _legs(s,f,edge,target,leg,origin)
	path.append(point)
	return Access.clear_path(s,troops,path,f.width,mark)

static func _travel_time(s: Sector, edge: Vector2, enemy: Sector, f: Front) -> float:
	# 与 waypoint 共用三个路段。直达目标的距离没有计入外移和越肩。
	var entry := _entry(s.centre,edge,s.formation.depth,f)
	var turn := edge+Vector2(f.dir*1.9*f.width,0.)
	if s.members[0].man.profile.stats.is_mounted(): turn = edge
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
	var pin := ContactFront.new()
	pin.read(troops[mark_id],troops,-1)
	if not pin.confirmed() or not _reachable(chosen,troops,f,mark_id,pin.shoulder(signf(goal.y),f.dir,f.width),goal,Leg.OUT): return false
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
		var contacts := ContactFront.new()
		contacts.read(s,troops,-1)
		if not contacts.confirmed(): continue
		outer = span
		mark = i
	return mark

static func _within_wing(s: Sector, enemy: Sector, p: float) -> bool:
	# 外移时看外侧通道，回切后用本队当前阵位。旧转弯点可能已在二十个肩距之外。
	var line: float = s.target.y if s.flank_stage<Leg.TURN else s.centre.y
	return enemy.centre.y*s.target.y>0. and absf(enemy.centre.y-line)<=20.*p

static func _replacement(s: Sector,troops: Array[Sector],f: Front,own: int,now: float) -> int:
	# 先筛本翼可接续的局部目标。整条阵线上最靠外的队伍未必在这个战段内。
	var z := signf(s.target.y)
	var p := f.width
	var next := -1
	var outer := -INF
	for i in troops.size():
		var enemy := troops[i]
		if i==s.flank_mark or enemy.team==s.team or enemy.nerve.phase!=Sector.Resolve.Phase.LINE: continue
		if enemy.members.size()<6 or enemy.centre.y*z<9.*p: continue
		if not _within_wing(s,enemy,p): continue
		var pin := ContactFront.new()
		pin.read(enemy,troops,own)
		if not pin.confirmed(): continue
		# 贴身后按两个实际交锋点判定相邻，外侧行军仍沿用原有路标。
		var point := pin.shoulder(z,f.dir,p)
		if s.mission.pivot.is_finite():
			if point.distance_to(s.mission.pivot)>7.*p: continue
		elif enemy.centre.distance_to(s.flank_point)>7.*p: continue
		var edge := _approach_edge(s,enemy,z,f,own,pin)
		if not _reachable(s,troops,f,i,point,edge,s.flank_stage): continue
		var travel := Pool.travel_time(s,point,troops,p)
		if s.flank_stage<Leg.TURN: travel = _travel_time(s,edge,enemy,f)
		if now+travel>=s.expiry: continue
		if enemy.centre.y*z<=outer: continue
		outer = enemy.centre.y*z
		next = i
	return next

static func track(s: Sector,troops: Array[Sector],f: Front,now: float) -> bool:
	if s.controlled(): return false
	var task := s.mission
	var resume := task.local_control() or task.reviewing()
	task.loss_reason = ""
	if now>=s.expiry:
		task.loss_reason = "军令期满"
		return false
	if s.flank_mark<0 or s.flank_mark>=troops.size() or troops[s.flank_mark].team==s.team:
		task.loss_reason = "无有效侧翼目标"
		return false
	# 冲程内目标撤走也须先拉开，不能在撤离途中另指邻队。
	if task.ride.active(): return true
	var mark := troops[s.flank_mark]
	var own := s.members[0].company if not s.members.is_empty() else -1
	var pin := ContactFront.new()
	pin.read(mark,troops,own)
	if not ContactFront.standing(mark):
		task.loss_reason = "侧翼目标已撤离"
	elif mark.members.size()<4:
		task.loss_reason = "侧翼目标失去建制"
	else:
		# 接战时也要更新本令最后一次有效牵制。普通正面交手本身不能续期。
		if pin.holding() or (s.flank_stage>=Leg.TURN and task.close_mark==s.flank_mark):
			s.flank_lost = now
		if task.engaged():
			if task.pivot.is_finite() and task.pivot.y*s.target.y>0.: s.target = task.pivot
			return true
		if not _within_wing(s,mark,f.width):
			task.loss_reason = "侧翼目标越出该翼"
		elif now-s.flank_lost>1.5:
			task.loss_reason = "侧翼目标脱离牵制"
	if task.local_control() and task.loss_reason.is_empty():
		# 原目标仍有效时只准恢复原令。仍受制于近战或回切线被封，维持局部阵面。
		# 不因拦截队号变化重新计时，沿用侧击交锋交给局部战线的上限。
		if now-task.local.since>=task.WHEEL_CONTACT_LIMIT:
			task.loss_reason = "被邻队截住，转入自卫"
			return false
		if not _recover(s,troops,f,pin,own,now): return true
	if not task.loss_reason.is_empty():
		if task.engaged(): return false
		# 老目标已经撤离但前排还在近战，解除原令交回自卫。禁止从交战中直接改派邻队。
		var locked := 0
		for b in s.members:
			var opponent := ContactFront.opponent(b)
			if not opponent or opponent.company!=s.flank_mark: continue
			if s.body.contains(b) and not opponent.giving_way_to(b): locked += 1
		if locked>=2:
			task.loss_reason += "，原地自卫"
			return false
		if task.local_control() and task.local.pinned(s.members.size(),task.clash.formed()):
			task.loss_reason += "，受阻自卫"
			return false
		var adjacent := _replacement(s,troops,f,own,now)
		if adjacent<0:
			task.loss_reason += "，无可接续邻队"
			return false
		task.leave_mark(s.flank_mark)
		var returning := task.departed.find(adjacent)
		if returning>=0: task.departed.remove_at(returning)
		task.turn_point = Vector2.INF
		resume = true
		s.flank_mark = adjacent
		s.flank_lost = now
		task.loss_reason = ""
		mark = troops[adjacent]
		pin.read(mark,troops,own)
		task.resume_flank(s,now)
	if task.reviewing(): task.resume_flank(s,now)
	# 转弯当拍便要朝向侧肩。下一次军团决策可能在半秒后，不能在这段时间直奔敌队中心。
	var z: float = signf(s.target.y)
	var point := pin.shoulder(-z if task.other_shoulder else z,f.dir,f.width)
	if not pin.holding() or not point.is_finite():
		# 正面换班时冻结原落点，不临时把迂回队拖到敌队中心。
		if s.flank_stage>=Leg.TURN: _turn(s)
		return true
	# 邻阵交换最外侧士兵时只沿这一阵段跟进，不把整队朝向甩向下一个脚点。
	if task.turn_point.is_finite() and s.flank_stage>=Leg.TURN:
		point = task.turn_point.move_toward(point,f.width)
	task.turn_point = point
	if s.flank_stage>=Leg.TURN:
		_turn(s)
		return true
	# 复核通过的折线直接替换旧路标。只有连续追踪同一阵面才对目标位移平滑。
	var edge := _approach_edge(s,mark,z,f,own,pin)
	s.target = edge if resume else s.target.move_toward(edge,f.width*1.2)
	s.flank_point = Vector2(s.target.x,mark.centre.y)
	return true

static func _recover(s: Sector, troops: Array[Sector], f: Front, pin: ContactFront, own: int, now: float) -> bool:
	var task := s.mission
	if task.local.pinned(s.members.size(),task.clash.formed()) or not Access.can_leave(s,troops,s.flank_mark): return false
	if s.flank_stage<Leg.TURN and not pin.holding(): return false
	var wing := signf(s.target.y)
	var contact := pin.shoulder(wing,f.dir,f.width) if pin.holding() else task.close_point
	if not contact.is_finite(): return false
	var edge := _approach_edge(s,troops[s.flank_mark],wing,f,own,pin)
	var alternate := not _reachable(s,troops,f,s.flank_mark,contact,edge,s.flank_stage)
	if alternate:
		# 只有回切时能改接另一端。这里连指定队本身也参与挡路检测，不能从阵中抄近道。
		if s.flank_stage<Leg.TURN or not pin.holding(): return false
		var other := pin.shoulder(-wing,f.dir,f.width)
		if other.y*wing<=0. or other==contact or not Access.clear_path(s,troops,PackedVector2Array([other]),f.width): return false
		contact = other
	task.resume_flank(s,now)
	task.other_shoulder = alternate
	task.turn_point = contact
	return true

static func _approach_edge(s: Sector, mark: Sector, z: float, f: Front, own: int, pin: ContactFront) -> Vector2:
	# 路径净空取实际被牵制的外肩，远处其它列和后撤散兵不能把转弯点无限推远。
	var edge: Vector2 = outside(mark,z,f.width,own,pin)
	var rim: float = mark.centre.y*z
	for b: Sector.Field.Foot in mark.members:
		if b.active and absf(b.p.x-edge.x)<3.*f.width and b.p.distance_squared_to(mark.centre)<25.*f.width*f.width:
			rim = maxf(rim,b.p.y*z)
	edge.y = z*maxf(edge.y*z,rim+s.formation.width*.5+f.width)
	if s.flank_stage==Leg.PASS and (s.centre.x-mark.centre.x)*f.dir<0.:
		edge.y = z*maxf(edge.y*z,s.centre.y*z)
	return Sector.Order.Mounted.staging(s,mark,edge,f.width)

static func _turn(s: Sector) -> void:
	var aim: Vector2 = s.mission.turn_point
	if s.mission.close_mark>=0 and s.mission.close_mark==s.flank_mark and s.mission.close_point.y*s.target.y>0.:
		aim = s.mission.close_point
	if not aim.is_finite() or aim.y*s.target.y<=0.: return
	s.flank_point = aim
	s.target = aim

static func outside(mark: Sector, sign_z: float, p: float, ignore := -1, pin: ContactFront = null) -> Vector2:
	var far := 0.
	var front := 0.
	var count := 0
	var members := pin.edge if pin else mark.members
	for b in members:
		if not b.contact or not mark.body.contains(b): continue
		if ignore>=0 and b.foe and b.foe.company==ignore: continue
		var r := (b.p-mark.centre)/p
		if not pin and r.length_squared()>25.: continue
		far = maxf(far,r.y*sign_z)
		front += r.x
		count += 1
	var outside := clampf(far,1.5,2.6)+3.05
	return mark.centre+Vector2(front/maxi(1,count),sign_z*outside)*p

# 外移和越肩各占一个路标。派兵、换敌、解围和实际行军共用抵达条件与弯道。
static func _legs(s: Sector, f: Front, edge: Vector2, mark: Vector2, leg: int, origin: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	if leg>=Leg.TURN: return path
	var p := f.width
	var z := signf(edge.y)
	if leg==Leg.OUT:
		var entry := _entry(origin,edge,0. if s.controlled() else s.formation.depth,f)
		var beyond := 0
		for b in s.members:
			if (entry.y-b.p.y)*z<2.75*p: beyond += 1
		if beyond*3<s.members.size()*2 or absf(s.centre.y-entry.y)>=1.4*p:
			path.append(entry)
	if not s.members.is_empty() and s.members[0].man.profile.stats.is_mounted():
		path.append(edge)
		return path
	var passed := 0
	for b in s.members:
		if (b.p.x-mark.x)*f.dir>0. and (b.p.y-mark.y)*z>2.*p: passed += 1
	if path.is_empty() and passed*3>=s.members.size()*2: return path
	var progress := float(passed)/maxi(1,s.members.size())
	var advance := (s.centre.x-mark.x)*f.dir/p
	var bend := smoothstep(-3.,.2,advance) if s.controlled() else smoothstep(1./3.,2./3.,progress)
	path.append(Vector2(mark.x+f.dir*1.9*p,lerpf(edge.y,mark.y+z*3.3*p,bend)))
	return path

static func waypoint(s: Sector,f: Front) -> Vector2:
	if s.flank_stage>=Leg.TURN: return s.flank_point
	var path := _legs(s,f,s.target,s.flank_point,s.flank_stage,s.start)
	if path.size()==2: return path[0]
	if path.size()==1:
		s.flank_stage = Leg.PASS
		return path[0]
	s.flank_stage = Leg.TURN
	if not s.controlled(): _turn(s)
	return s.flank_point
