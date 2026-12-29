extends RefCounted
## 仅下发期望位置。保留原始队列内的相对顺序，近敌、挥击和身体碰撞拥有最终决定权。
const Director := preload("res://scripts/field_line/army_director.gd")
const Sector := Director.Sector
const Kind := Director.Kind
const Field := preload("res://scripts/field_line/open_contact.gd")

# 军令只定义目标。一个分队每拍只更新一次持久阵型，包括没有军令的普通近战。
static func execute(s: Sector, army: Director, time: float) -> void:
	var f := army.front
	var pitch := f.width
	var dir := f.dir
	var i := f.band(s.centre.y)
	var goal := Vector2.INF
	var face := Vector2(dir,0.)
	var direct := false
	if s.request>=0 or not s.discipline.is_empty():
		# 军令已采纳。近敌时不领阵位的人也必须解除旧待命点，回归局部自卫。
		for b in s.members: b.release_staging()
	if s.mission.local_control() and s.mission.owns(s.action,s.revision):
		for b in s.members: b.release_companies = s.mission.departed
		s.mission.local.defend(s,pitch,time)
		return
	if s.action==Kind.MASS and s.mission.purpose==s.mission.Purpose.FOLLOW and s.mission.owns(s.action,s.revision):
		for b in s.members: b.preferred_company = s.mission.support_mark
	if s.action==Kind.WHEEL and s.mission.owns(Kind.WHEEL,s.revision):
		if s.mission.reviewing():
			# 保持当前阵位，贴身者仍按近战求解。此刻没有有效追击目标。
			for b in s.members: b.release_companies = s.mission.departed
			s.formation.update(s,pitch,time,s.formation.forward)
			s.formation.order(s,s.centre,true)
			return
		# 侧击令和手动指定攻击共用近身选敌，只有实际够得着的目标才会被优先选择。
		for b in s.members:
			b.preferred_company = s.flank_mark
			b.release_companies = s.mission.departed
	if not s.discipline.is_empty() and s.action<0:
		face = s.normal
		goal = s.bearing
		direct = true
	elif s.mission.owns(s.action,s.revision) and s.mission.engaged():
		face = s.mission.facing
		direct = true
	else:
		match s.action:
			Kind.BRACE:
				direct = true
				goal = s.start if s.assemble_here else Vector2(-dir*pitch*4.4,s.start.y)
			Kind.RELIEF,Kind.MASS:
				goal = s.mission.approach(s.target,dir,pitch)
				# 侧肩在偏前方时朝同一交锋端点转向。阵位仍从原入口进入，不能穿越先锋。
				if s.mission.purpose==s.mission.Purpose.FOLLOW and s.mission.supported_edge.is_finite():
					var toward := s.mission.supported_edge-s.centre
					if toward.x*dir>0.: face = toward.normalized()
				# 接应和接防都可能先看见邻段敌人。已贴身、正在挥击者仍由近战接管。
				direct = s.action==Kind.RELIEF or s.mission.purpose==s.mission.Purpose.FOLLOW or s.distance>2.1
			Kind.WHEEL:
				goal = Director.March.waypoint(s,f)
				if s.flank_stage>=2:
					face = s.centre.direction_to(s.flank_point)
				elif s.flank_stage==1:
					var depth := (s.centre.x-s.flank_point.x)*dir/pitch
					var turn := smoothstep(-1.5,1.,depth)
					face = face.slerp(Vector2(0.,-signf(s.target.y)),turn*.72)
				direct = true
			Kind.SUPPORT:
				var at := Vector2(f.line[i]-dir*pitch*1.9,s.start.y)
				if s.distance>=3.5 and (at.x-s.centre.x)*dir>=pitch:
					goal = at
					direct = true
			Kind.PURSUE:
				goal = s.pursuit_target
				face = s.centre.direction_to(goal)
			_:
				if s.fought and s.engaged>0:
					var toward := Vector2.ZERO
					for b in s.members:
						if b.contact and b.foe: toward += b.p.direction_to(b.foe.p)
					if toward.length_squared()>.1:
						face = (face*.6+toward.normalized()*.4).normalized()
						if s.mission.leg>=s.mission.Leg.TURN and time-s.mission.last_touch<4.:
							face = toward.normalized()
	s.formation.update(s,pitch,time,face)
	if s.mission.owns(s.action,s.revision) and s.mission.engaged():
		goal = s.mission.contact_goal(s.centre,s.formation.depth,pitch)
	var collecting := s.nerve.cohesion<55. and s.engaged*4<s.members.size() and s.members.size()>=6 and s.action!=Kind.PURSUE
	# 追击按当前距离逐拍派位，不写入其他军令的到达记录。
	if collecting:
		if not goal.is_finite(): goal = s.centre+s.formation.forward*(.3*pitch)
		direct = true
	if not goal.is_finite() and s.fought and s.engaged>0 and army.recovery.contracting and s.action<0:
		# 敌人后撤时留下队尾接应两肩，避免近敌消失后整队朝同一个游兵涌去。
		for b in s.free:
			if b.reserve or not s.formation.slots.has(b.id): continue
			if b.foe and b.foe.duty<0: continue
			b.offer(Field.Intent.DRESS,s.formation.station(b.id,s.centre+face*.5*pitch),face)
	if not goal.is_finite(): return
	# 接防和补线按目标横移。进攻整队时沿转动中的队列轴碎步推进，保持排面。
	var face_step := collecting and s.discipline.is_empty() and not s.mission.owns(s.action,s.revision)
	s.formation.order(s,goal,direct,.3*pitch if collecting else INF,face_step)
	if s.action==Kind.RELIEF and s.mission.owns(s.action,s.revision) and s.mission.purpose==s.mission.Purpose.ORDINARY and not s.mission.engaged():
		for b in s.members:
			if b.intent==Field.Intent.FORM and b.column_move:
				b.travel = Field.Travel.RELIEF
