extends "res://tests/field_coordination_tests.gd"
## 同一侧翼的目标续接、实际侧压与军令终态。与上层调度使用同一套分队和兵种。
const March := Command.Director.March
const Front := March.Front

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*team
		_candidate()
		_alternatives()
		_neighbor()
		_intercept()
		_sustained()
		_handoff()
	_clear()
	print("field_flank_contract ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _front() -> Front:
	var own: Array[Field.Foot] = []
	var hostile: Array[Field.Foot] = []
	for foot in soldiers:
		if foot.team==side: own.append(foot)
		else: hostile.append(foot)
	for s in command.sections:
		s.observe(hostile if s.team==side else own,1.,0.)
		s.formation.update(s,1.,NOW,Vector2(s.members[0].dir,0.))
	var f := Front.new()
	f.read(own,hostile,dir,1.,command.sections,side)
	return f

func _candidate() -> void:
	_wings()
	var f := _front()
	var march := March.new()
	var pool: Array[Sector] = [north,south]
	march.scan(side,pool,command.sections,f,plan,NOW)
	_expect(march.candidate==north and march.mark_id==1,"没有选择本翼更早到达的机动队")
	_expect(march.eta>0. and march.eta<INF and march.opportunity>0. and march.goal.is_finite(),"未返回到达时间、有效目标和战术机会")
	_expect(pool.size()==2 and north.request<0 and north.revision==0,"比较候选时提前占队")
	_expect(march.can_assign(pool,f,false),"本翼余兵足够却拒绝了派遣")
	_expect(march.assign(pool,command.sections,f,plan,NOW,false),"获批的侧翼任务没有提交")
	_expect(not march.can_assign(pool,f,false) and pool.size()==1 and north.mission.original_mark==1,"同一军令重复占队或未记原目标")
	march.scan(side,pool,command.sections,f,plan,NOW)
	_expect(march.candidate==null and march.mark_id==-1 and not march.goal.is_finite() and march.eta==INF,"候选失效后仍沿用旧路程")

func _alternatives() -> void:
	_wings()
	var f := _front()
	var march := March.new()
	var pool: Array[Sector] = [north,south]
	march.scan(side,pool,command.sections,f,plan,NOW)
	var edge := march.goal
	var occupied: Array[Vector2] = [edge+Vector2.RIGHT*4.*f.width]
	march.scan(side,pool,command.sections,f,plan,NOW,-1,occupied)
	_expect(march.candidate==north,"间隔刚好四个身位的入口被误占")
	occupied[0] = edge+Vector2.RIGHT*3.9*f.width
	march.scan(side,pool,command.sections,f,plan,NOW,-1,occupied)
	_expect(march.candidate==south and march.band==4,"最高分入口被占时漏掉另一翼")
	occupied.append(march.goal)
	march.scan(side,pool,command.sections,f,plan,NOW,-1,occupied)
	_expect(march.candidate==null and not march.goal.is_finite(),"两翼入口都被占时仍派出侧击")
	occupied.clear()
	f.pressure[0] = .6
	march.scan(side,pool,command.sections,f,plan,NOW,-1,occupied,false)
	_expect(march.candidate==south and march.can_assign(pool,f,false),"高压一翼须留守时漏掉另一翼")
	f.pressure[0] = 0.
	f.friends[0] = f.enemies[0]
	march.scan(side,pool,command.sections,f,plan,NOW,-1,occupied,false)
	_expect(march.candidate==south,"兼顾侧击时未扣除抽走的本翼兵力")
	march.scan(side,pool,command.sections,f,plan,NOW,-1,occupied,true)
	_expect(march.candidate==north and not march.can_assign(pool,f,false),"主攻与兼顾侧击的留守限制混淆")
	_expect(pool.size()==2 and north.request<0 and south.request<0,"筛选替代入口时提前消耗队伍")

func _neighbor() -> void:
	_setup()
	_contact(0.,24.,3,3)
	var original := enemy
	_contact(0.,20.,3,3)
	var next := enemy
	_contact(0.,36.,3,3)
	_contact(0.,-24.,3,3)
	south = _group(side,-3.,28.,3,true)
	var f := _front()
	south.revision = 1
	south.request = Kind.WHEEL
	south.flank_mark = _number(original)
	south.mission.original_mark = south.flank_mark
	south.target = original.centre+Vector2.DOWN*5.
	south.flank_point = original.centre
	south.expiry = NOW+12.
	south.flank_stage = Sector.Order.Leg.PASS
	_fall(original)
	for i in 2:
		south.members[i].foe = original.members[i]
		south.members[i].contact = true
	_expect(not March.track(south,command.sections,f,NOW) and south.flank_mark==_number(original),"与撤离目标仍在交手时强行改派")
	for i in 2:
		south.members[i].contact = false
		south.members[i].foe = null
	var continued := March.track(south,command.sections,f,NOW)
	_expect(continued and south.flank_mark==_number(next),"全翼最远目标掩盖近处仍被牵制的邻队")
	_expect(south.mission.original_mark==_number(original) and south.revision==1 and south.expiry==NOW+12.,"续接丢失原目标或擅自延期")
	for i in 5: next.members[i].foe = south.members[i]
	_expect(not March.track(south,command.sections,f,NOW+2.) and south.mission.loss_reason.contains("脱离牵制"),"迂回队自己造成的接触被当成友军牵制")
	_expect(not March.track(south,command.sections,f,NOW+12.) and south.mission.loss_reason=="军令期满","到期与失去目标混淆")
	south.mission.issue(Sector.Order.Mode.FLANK,2,NOW,original.centre,Vector2.RIGHT*dir,_number(original))
	_expect(not March.track(south,command.sections,f,NOW) and south.mission.mark==_number(original) and south.controlled(),"自动迂回改写玩家目标")

func _intercept() -> void:
	_setup()
	south = _group(side,0.,22.,2,true)
	var original := _group(1-side,0.,21.,2)
	var blocked := _group(1-side,0.,22.,2)
	_contact(-1.,23.,2,2)
	var next := enemy
	var front := _front()
	south.revision = 1
	south.request = Kind.WHEEL
	south.flank_stage = Sector.Order.Leg.TURN
	south.mission.original_mark = _number(original)
	south.flank_mark = _number(next)
	south.flank_point = next.home
	for i in 4:
		var foot := south.members[i]
		foot.foe = original.members[i] if i==0 else blocked.members[i]
		foot.p = foot.foe.p+Vector2.DOWN
		foot.foe.sensed_axis = Vector2.RIGHT
		foot.contact = true
	south.engaged = 4
	var task := south.mission
	task.observe(south,NOW,1.,command.sections)
	_expect(task.local_control() and task.owns(Kind.WHEEL,1) and task.outcome.is_empty(),"已被邻队阻住却继续冲向原目标")
	_expect(task.original_side_peak==1 and task.actual_side_peak==3 and task.side_peak==0,"把原目标、非目标及实际军令的接触混在一起")
	_expect(task.interceptor_id==_number(blocked) and task.peak==0,"错误登记拦截对象或将自卫当成完成指定攻击")
	south.expiry = NOW+12.
	south.target = next.home
	_expect(not March.track(south,command.sections,front,NOW+task.WHEEL_CONTACT_LIMIT) and task.loss_reason=="被邻队截住，转入自卫","长期被截没有交回局部战线")
	task.finish(task.loss_reason)
	south.revision += 1
	south.request = Kind.MASS
	_expect(task.previous_result.revision==1 and task.previous_result.actual_side_peak==3 and task.previous_result.outcome=="拦截","同拍重派丢失终态")
	_expect(task.actual_side_peak==0 and task.original_mark<0 and task.interceptor_id<0,"新令继承了旧令的拦截结果")

func _sustained() -> void:
	_setup()
	south = _contact(0.,21.,2,2)
	_front()
	south.revision = 1
	south.request = Kind.WHEEL
	south.flank_mark = _number(enemy)
	south.flank_stage = Sector.Order.Leg.TURN
	south.flank_point = enemy.centre
	var task := south.mission
	for tick in 7:
		for foot in enemy.members:
			foot.sensed_axis = Vector2.UP if tick==0 else Vector2.LEFT*dir
		task.observe(south,NOW+tick*.25,1.,command.sections)
	_expect(task.side_peak==5 and task.side_duration==0. and task.phase==task.Phase.CONTACT,"单拍侧压转正面交锋仍被算作稳定侧击")
	for foot in enemy.members: foot.sensed_axis = Vector2.UP
	for tick in range(7,14):
		task.observe(south,NOW+tick*.25,1.,command.sections)
	_expect(task.side_duration==1.5 and task.phase==task.Phase.DONE and task.outcome=="接战","重新建立的连续侧压未按实际持续时间结令")

func _handoff() -> void:
	_setup()
	help = _group(side,0.,0.,2,true)
	help.revision = 1
	help.request = Kind.MASS
	var task := help.mission
	task.purpose = Purpose.FOLLOW
	task.threat_left = true
	help.target = help.centre
	task.observe(help,NOW,1.,command.sections)
	_expect(help.arrived and task.phase==task.Phase.DONE and task.peak==0 and task.outcome=="威胁离开","对手撤离后到位被误报为接敌")
	help.revision += 1
	help.request = Kind.MASS
	task.purpose = Purpose.FOLLOW
	_expect(not task.threat_left and task.previous_result.outcome=="威胁离开","上一版威胁状态泄漏或结论丢失")
	task.observe(help,NOW+1.,1.,command.sections)
	_expect(task.outcome=="到位" and task.phase==task.Phase.DONE,"无人交战的阵段没有正确完成接管")
