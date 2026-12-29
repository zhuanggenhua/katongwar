extends RefCounted
## 分队的明确任务只产生阵位和朝向。沿用原有身体碰撞、近战自卫和退却运动。
const Sector := preload("res://scripts/field_line/sector.gd")
const Mode := Sector.Order.Mode
const Field := Sector.Field
const March := preload("res://scripts/field_line/flank_march.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Withdrawal := preload("res://scripts/field_line/withdraw_motion.gd")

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
		return
	if task.mark>=0:
		var target := groups[task.mark]
		if target.members.is_empty() or target.nerve.phase==Sector.Resolve.Phase.LOST:
			task.secure(s.centre,axis,"目标已离场")
			return
	elif s.prey<0:
		task.secure(s.centre,axis,"无可攻击目标")
		return
	var count: int = 0
	var side: int = 0
	for b in s.members:
		if not b.contact or not b.foe or b.foe.man.hp<=0.: continue
		if task.mark>=0 and b.foe.company!=task.mark: continue
		count += 1
		if b.foe.observed_face().dot(b.foe.p.direction_to(b.p))<.5: side += 1
	var fighting: bool = count>=mini(2,s.members.size())
	if task.mode==Mode.FLANK and task.leg<task.Leg.TURN: fighting = fighting and side>=2
	task.phase = task.Phase.CONTACT if fighting else task.Phase.MOVE
	if fighting:
		task.last_touch = now
		task.peak = maxi(task.peak,count)
		task.side_peak = maxi(task.side_peak,side)

static func execute(s: Sector, groups: Array[Sector], f: Front, now: float) -> void:
	var task := s.mission
	var pitch := f.width
	for b in s.members:
		b.release_staging()
		b.reserve = false
		b.hook = -1
		b.preferred_company = task.mark
	if task.phase==task.Phase.HOLD:
		s.formation.update(s,pitch,now,task.facing)
		s.formation.order(s,task.destination,true)
		return
	if task.mode==Mode.WITHDRAW:
		Withdrawal.ordered(s,pitch,now)
		return
	var enemy := groups[task.mark if task.mark>=0 else s.prey]
	var goal := enemy.centre
	var axis := s.centre.direction_to(goal)
	if task.mode==Mode.CHARGE:
		s.movement_goal = goal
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
			var edge := March.outside(enemy,sign_z,pitch)
			s.target.x = edge.x
			s.target.y = sign_z*maxf(absf(s.target.y),sign_z*edge.y)
			goal = March.waypoint(s,f)
			axis = s.centre.direction_to(goal)
	s.formation.update(s,pitch,now,axis)
	# 由接战排控制前后间距，避免后排全冲向敌方队心。
	if task.phase==task.Phase.CONTACT:
		var lead := 0.
		var touching: int = 0
		# 迂回转身期间阵型仍在转动，支点必须沿目标方向算，避免按旧朝向反向投影。
		var face := axis if task.mode==Mode.FLANK else s.formation.forward
		for b in s.members:
			if not b.contact or not b.foe or (task.mark>=0 and b.foe.company!=task.mark): continue
			touching += 1
			lead += (b.p-s.centre).dot(face)
		goal = s.centre+face*(lead/maxi(touching,1)-s.formation.depth*.5)
	s.formation.order(s,goal,true)
