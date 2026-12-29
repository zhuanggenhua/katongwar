extends RefCounted
## 分队的明确任务只产生阵位和朝向。沿用原有身体碰撞、近战自卫和退却运动。
const Sector := preload("res://scripts/field_line/sector.gd")
const Mode := Sector.Order.Mode
const Field := Sector.Field
const March := preload("res://scripts/field_line/flank_march.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Withdrawal := preload("res://scripts/field_line/withdraw_motion.gd")
const Access := preload("res://scripts/field_line/maneuver_access.gd")

static func prepare(s: Sector, groups: Array[Sector], pitch: float, now: float) -> void:
	var task := s.mission
	if not task.directed(): return
	if s.members.is_empty() or s.nerve.phase!=Sector.Resolve.Phase.LINE:
		task.finish("失去建制" if s.members.is_empty() else s.nerve.label())
		return
	if task.phase==task.Phase.HOLD: return
	var axis := s.formation.forward if s.formation.ready else task.facing
	if task.mode==Mode.WITHDRAW:
		if s.centre.distance_to(task.destination)<=pitch and s.engaged==0:
			task.secure(task.destination,task.facing,"撤至指定位置")
			for b in s.members: b.yielding = false
		return
	if task.mode==Mode.FLANK and task.ride.active():
		task.clash.read(s,groups,now,task.mark)
		task.mounted_flank(s,groups,task.mark,pitch,now)
		return
	if task.mark>=0:
		if task.mark>=groups.size() or groups[task.mark].team==s.team or groups[task.mark].members.is_empty() or groups[task.mark].nerve.phase==Sector.Resolve.Phase.LOST:
			task.secure(s.centre,axis,"目标已离场")
			return
		if task.mode==Mode.FLANK and s.members[0].man.profile.stats.is_mounted() and not task.Mounted.valid(groups[task.mark]):
			task.secure(s.centre,axis,"侧击目标已撤离或失去建制")
			return
	elif s.prey<0:
		task.secure(s.centre,axis,"无可攻击目标")
		return
	# 玩家指定攻击不改队号。整队接敌延续本队已打上的阵面，敌队退走才重新选敌。
	var target := task.mark
	if task.mode==Mode.ENGAGE:
		var old := task.clash.target
		target = s.prey
		if old>=0 and old<groups.size() and task.clash.retained(now) and not groups[old].members.is_empty() and task.Engagement.Front.standing(groups[old]):
			target = old
	task.clash.read(s,groups,now,target)
	if task.mode==Mode.FLANK and task.mounted_flank(s,groups,target,pitch,now): return
	if task.mode in [Mode.ATTACK,Mode.FLANK] and task.guard_contact(s,groups,target,now):
		# 玩家仍持有目标，不借军团改派。解围后回到同一版点名令。
		if task.local.pinned(s.members.size(),task.clash.formed()) or not Access.can_leave(s,groups,target): return
		task.resume_flank(s,now)
	var joined := task.clash.formed()
	if joined:
		task.phase = task.Phase.CONTACT
		task.last_touch = now
		task.peak = maxi(task.peak,task.clash.members.size())
		task.side_peak = maxi(task.side_peak,task.clash.side)
		task.pivot = task.clash.point
	elif task.phase!=task.Phase.CONTACT or not task.clash.retained(now):
		task.phase = task.Phase.MOVE
		task.pivot = Vector2.INF

static func execute(s: Sector, groups: Array[Sector], f: Front, now: float) -> void:
	var task := s.mission
	var pitch := f.width
	for b in s.members:
		b.release_staging()
		b.reserve = false
		b.hook = -1
		b.preferred_company = task.clash.target if task.mode==Mode.ENGAGE else task.mark
	if task.local_control():
		task.local.defend(s,pitch,now)
		return
	if task.phase==task.Phase.HOLD:
		s.formation.update(s,pitch,now,task.facing)
		s.formation.order(s,task.destination,true)
		return
	if task.mode==Mode.WITHDRAW:
		Withdrawal.ordered(s,pitch,now)
		return
	var target := task.clash.target if task.mode==Mode.ENGAGE else task.mark
	var enemy := groups[target if target>=0 else s.prey]
	var goal := enemy.centre
	var axis := s.centre.direction_to(goal)
	if task.mode==Mode.CHARGE:
		s.movement_goal = goal
		var heading: Vector2 = Vector2.ZERO
		# 自由冲锋时，士兵各自追向近敌，不被队形槽位拉回。
		for b in s.members:
			var nearest := INF
			var point := goal
			for foe in enemy.members:
				var cost := b.p.distance_squared_to(foe.p)
				if cost<nearest:
					nearest = cost
					point = foe.p
			if b.foe: point = b.foe.p
			b.committed = true
			b.has_support = true
			b.support = point
			b.axis = b.p.direction_to(point)
			if s.body.contains(b): heading += b.axis
		# 队轴随主体的实际进攻方向。合力不足半队时保留最近的稳定朝向，避免分散时任一散兵扭转全队。
		if heading.length()<=s.members.size()*.5: heading = Vector2.ZERO
		s.formation.track_charge(s,now,heading,pitch)
		s.body.capture(s.members,s.formation.forward,s.formation.depth,s.formation.width,pitch)
		return
	if task.mode==Mode.ATTACK and enemy.formation.ready:
		# 斜向指定目标时先对准可接战的阵面。直奔队心会在更近的邻队前挤住。
		var normal := enemy.formation.forward
		if normal.dot(-axis)>0. and task.phase==task.Phase.MOVE:
			var frontage := (enemy.formation.depth+s.formation.depth)*.5+pitch
			goal += normal*frontage
			axis = -normal
	if task.mode==Mode.FLANK:
		s.flank_point = goal
		# 指定敌队的侧面已经被先头兵接住时，路标即告失效。继续外移会甩下接敌排。
		if task.phase==task.Phase.CONTACT: task.leg = task.Leg.PRESS
		if task.leg<task.Leg.TURN:
			var sign_z := signf(s.target.y)
			var edge := task.Mounted.staging(s,enemy,March.outside(enemy,sign_z,pitch),pitch)
			s.target.x = edge.x
			s.target.y = sign_z*maxf(absf(s.target.y),sign_z*edge.y)
			goal = March.waypoint(s,f)
			axis = s.centre.direction_to(goal)
	s.formation.update(s,pitch,now,axis)
	# 由接战排控制前后间距，避免后排全冲向敌方队心。
	if task.phase==task.Phase.CONTACT:
		var face := axis if task.mode==Mode.FLANK else s.formation.forward
		var lead := (task.pivot-s.centre).dot(face)
		goal = s.centre+face*(lead-s.formation.depth*.5)
	s.formation.order(s,goal,true)
