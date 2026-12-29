extends "res://tests/field_flank_contact_tests.gd"
## 同一份阵线只改变旁敌的接触、目标状态或军令，验证版本、通路、实际执行三者一致。
const Mode := Command.Mode
var stop: Sector

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*team
		_launch()
		for z: float in [-1.,1.]:
			_recovery(z)
			_repath(z)
			_pin_gap(z)
			_post(z,Kind.MASS)
			_post(z,Kind.RELIEF)
			_invalid(z)
			_sparse(z)
			_alarm(z,true)
			_alarm(z,false)
			_formed(z)
			_player(z,Mode.ATTACK)
			_player(z,Mode.FLANK)
			_override(z)
	_clear()
	print("field_local_control ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _place(z: float) -> Front:
	_setup()
	_contact(0.,20.*z,3,3)
	lead = _group(side,1.,30.*z,3,true)
	stop = _group(1-side,2.,30.*z,3)
	var f := _front()
	_order(enemy,z)
	lead.mandate = 10.
	command.directors[side].front = f
	return f

func _block(n: int) -> void:
	for i in lead.members.size():
		var b := lead.members[i]
		b.contact = i<n
		b.foe = stop.members[i] if i<n else null
	lead.engaged = n

func _launch() -> void:
	_wings()
	var f := _front()
	var march := March.new()
	var pool: Array[Sector] = [north,south]
	march.scan(side,pool,command.sections,f,plan,NOW)
	_expect(march.candidate==north,"无阻时没有原候选")
	var wall := _group(1-side,-5.,-29.,3)
	_front()
	_expect(not march.assign(pool,command.sections,f,plan,NOW,true) and north.request<0 and pool.size()==2,"批准时敌队已封路仍占用队伍")
	march.scan(side,pool,command.sections,f,plan,NOW)
	_expect(march.candidate==south,"敌阵挡道仍未改用可行的另一翼")
	_fall(wall)
	march.scan(side,pool,command.sections,f,plan,NOW)
	_expect(march.candidate==north,"阻挡解除仍不能重新出兵")

func _recovery(z: float) -> void:
	var f := _place(z)
	var id := _number(lead)
	var task := lead.mission
	var tree := command.trees[id]
	var army := command.directors[side]
	tree.decide(lead,army,"",NOW)
	var issued := lead.orders_issued
	var destination := lead.target
	_block(4)
	task.observe(lead,NOW+.25,1.,command.sections)
	tree.decide(lead,army,"",NOW+.25)
	Command.Motion.execute(lead,army,NOW+.25)
	_expect(task.local_control() and task.interceptor_id==_number(stop) and lead.decision=="局部迎战","四名旁敌接触未接管")
	_expect(lead.movement_goal.distance_to(lead.centre)<=1.001 and lead.members[9].preferred_company==_number(stop),"自卫时后排仍追目标或冲向旁敌队心")
	_expect(lead.target==destination and task.side_peak==0 and task.peak==0 and lead.orders_issued==issued,"接管时重发命令或借用旁敌计功")
	_block(1)
	task.observe(lead,NOW+.5,1.,command.sections)
	_expect(March.track(lead,command.sections,f,NOW+.5) and task.local_control(),"近战尚未脱离就拉走全队")
	_block(0)
	var wall := _group(1-side,-2.,26.*z,6)
	task.observe(lead,NOW+.75,1.,command.sections)
	_expect(March.track(lead,command.sections,f,NOW+.75) and task.local_control(),"接触已断但回切线仍封闭时穿阵恢复")
	_fall(wall)
	task.observe(lead,NOW+1.,1.,command.sections)
	_expect(March.track(lead,command.sections,f,NOW+1.) and task.phase==task.Phase.MOVE,"接触已断且线路已开却未恢复")
	tree.decide(lead,army,"",NOW+1.)
	Command.Motion.execute(lead,army,NOW+1.)
	_expect(task.owns(Kind.WHEEL,1) and task.original_mark==lead.flank_mark and lead.expiry==NOW+12. and lead.orders_issued==issued,"解围后新建了军令、改敌或延长时限")
	_expect(lead.members[9].preferred_company==_number(enemy) and lead.movement_goal==lead.flank_point and task.interceptor_id<0,"恢复后后排仍跟随拦路者")

func _invalid(z: float) -> void:
	var f := _place(z)
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_fall(enemy)
	_expect(not March.track(lead,command.sections,f,NOW+.5) and lead.mission.loss_reason.contains("撤离"),"被截期间目标离场仍维持旧令")
	_place(z)
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_block(0)
	lead.mission.observe(lead,lead.expiry,1.,command.sections)
	_expect(lead.mission.outcome=="超时" and not lead.mission.local_control(),"解围同拍已到期却重启原令")
	_place(z)
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_fall(lead)
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(not lead.mission.owns(Kind.WHEEL,1) and not lead.mission.local_control(),"退却时仍滞留在临时控制")

func _repath(z: float) -> void:
	_setup()
	_contact(0.,20.*z,3,3)
	lead = _group(side,-8.,30.*z,3,true)
	stop = _group(1-side,-7.,30.*z,3)
	_group(1-side,-5.5,34.*z,1)
	var f := _front()
	_order(enemy,z,Leg.OUT)
	lead.start = lead.centre
	lead.target = Vector2(dir,35.05*z)
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_block(0)
	_fall(stop)
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(March.track(lead,command.sections,f,NOW+.5) and not lead.mission.local_control(),"旧路有敌，新外肩路线畅通却拒绝恢复")
	var at := March.waypoint(lead,f)
	_expect(at.y*z<lead.centre.y*z and lead.flank_stage==Leg.OUT,"验路与实际路标不一致，恢复时滑向封闭的旧路")

func _formed(z: float) -> void:
	_place(z)
	lead.flank_stage = Leg.PASS
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_block(0)
	# 指定队来到前方，原来的拦路者已经退出。
	_fall(stop)
	for b in enemy.members: b.p += Vector2(dir,10.*z)
	_front()
	for i in 2:
		var b := lead.members[i]
		b.contact = true
		b.foe = enemy.members[i]
		b.foe.sensed_axis = b.foe.p.direction_to(b.p)
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(lead.mission.engaged() and lead.mission.peak==2 and lead.mission.side_peak==0 and lead.flank_stage==Leg.PRESS,"原目标正面接战未获承认或误算为侧击")

func _pin_gap(z: float) -> void:
	var f := _place(z)
	lead.flank_stage = Leg.PASS
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_block(0)
	for b in enemy.members:
		b.contact = false
		b.p += Vector2(0.,9.*z)
	_front()
	var foot := lead.members[2]
	foot.contact = true
	foot.foe = enemy.members[2]
	foot.foe.p = foot.p-Vector2.DOWN*z
	foot.foe.sensed_axis = Vector2.RIGHT
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(lead.mission.close_mark==lead.flank_mark and March.track(lead,command.sections,f,NOW+.5) and lead.mission.local_control(),"越肩前只靠单兵贴近便沿无效路标恢复")

func _post(z: float, kind: int) -> void:
	_place(z)
	lead.revision += 1
	lead.request = kind
	lead.action = kind
	lead.target = Vector2(10.*dir,30.*z)
	var m := lead.mission
	_block(4)
	m.observe(lead,NOW,1.,command.sections)
	Command.Motion.execute(lead,command.directors[side],NOW)
	_expect(m.local_control() and not m.engaged() and m.peak==0 and lead.members[9].preferred_company==_number(stop),"途中自卫误算成目标阵段接战")
	_block(0)
	m.observe(lead,NOW+.25,1.,command.sections)
	_expect(m.review_post(lead,command.sections,1.,NOW+.5) and m.local_control(),"前路还被封住时重启阵段令")
	_fall(stop)
	m.observe(lead,NOW+.75,1.,command.sections)
	_expect(m.review_post(lead,command.sections,1.,NOW+1.) and m.phase==m.Phase.MOVE and m.owns(kind,2) and lead.expiry==NOW+12.,"解除阻挡后未按原有阵段军令行进")
	_block(4)
	m.observe(lead,NOW+1.25,1.,command.sections)
	_expect(not m.local_control(),"已撤出战列的旁敌断后兵反复截走阵段令")
	_block(8)
	m.observe(lead,NOW+1.5,1.,command.sections)
	_expect(m.local_control(),"多数人仍受断后兵牵制时强行拉走整队")

func _player(z: float, mode: int) -> void:
	var f := _place(z)
	var id := _number(lead)
	var marked := _number(enemy)
	_expect(command.issue(id,mode,marked),"点名命令被拒")
	var version := lead.revision
	_block(4)
	Command.Direct.prepare(lead,command.sections,1.,NOW)
	Command.Direct.execute(lead,command.sections,f,NOW)
	_expect(lead.controlled() and lead.mission.local_control() and lead.mission.mark==marked and lead.members[8].preferred_company==_number(stop),"玩家点名令被临时迎战覆盖")
	_block(0)
	Command.Direct.prepare(lead,command.sections,1.,NOW+.25)
	Command.Direct.execute(lead,command.sections,f,NOW+.25)
	_expect(lead.controlled() and not lead.mission.local_control() and lead.revision==version and lead.mission.mark==marked and lead.members[8].preferred_company==marked,"解围后玩家原指令未恢复")
	_block(4)
	Command.Direct.prepare(lead,command.sections,1.,NOW+.5)
	enemy.nerve.phase = Sector.Resolve.Phase.LOST
	Command.Direct.prepare(lead,command.sections,1.,NOW+.75)
	_expect(lead.mission.phase==lead.mission.Phase.HOLD and lead.mission.mark<0 and lead.mission.interceptor_id<0,"指定队离场仍追旁敌")

func _override(z: float) -> void:
	_place(z)
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_hold(lead)
	_block(0)
	command.step(soldiers,NOW+.5)
	_expect(lead.controlled() and lead.mission.mode==Mode.HOLD and not lead.mission.local_control() and lead.revision==2,"新令覆盖后复活旧令")

func _sparse(z: float) -> void:
	_place(z)
	_block(4)
	for i in 4: lead.members[i].foe = stop.members[2]
	lead.mission.observe(lead,NOW,1.,command.sections)
	_expect(not lead.mission.local_control(),"同一名敌兵被重复计为拦截阵面")
	_block(4)
	for i in 4: stop.members[i].p.y += z*12.
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(not lead.mission.local_control(),"旁敌离队散兵接管整队")

func _alarm(z: float, nearby: bool) -> void:
	_place(z)
	var first := enemy
	_contact(0.,16.*z,3,3)
	_front()
	_block(4)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_fall(first)
	_block(0)
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(lead.mission.reviewing(),"解围时原目标已离开，未交回军团复核")
	var ranks := [[],[]]
	for b in soldiers: ranks[b.team].append(b)
	var alarm := Vector2(0.,lead.centre.y if nearby else -lead.centre.y)
	command.directors[side].think(plan,NOW+.5,ranks[side],ranks[1-side],command.sections,alarm,true,command.doctrine.minimum_column)
	if nearby: _expect(lead.request!=Kind.WHEEL,"解围后抢先续接，忽略就近紧急警报")
	else: _expect(lead.request==Kind.WHEEL and lead.flank_mark==_number(enemy),"远翼警报抢占解围后同翼接续")
