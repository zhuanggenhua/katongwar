extends "res://tests/field_flank_contract_tests.gd"
## 复核 7356 出现过的侧击接缝。双方、上下两翼对称，使用分队正式接敌和目标跟踪。
const Leg := Sector.Order.Leg

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*team
		_pin_clock(2,2)
		_pin_clock(8,2)
		_pin_clock(8,6)
		_pin_clock(8,8)
		for z: float in [-1.,1.]:
			_stale_edge(z)
			_turn_now(z)
			_close_target(z)
			_mixed(z,1)
			_mixed(z,2)
			_departing(z)
			_retarget(z)
	_clear()
	print("field_flank_contact ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _order(mark: Sector, z: float, leg: int = Leg.TURN) -> void:
	lead.revision = 1
	lead.request = Kind.WHEEL
	lead.flank_mark = _number(mark)
	lead.mission.original_mark = lead.flank_mark
	lead.flank_point = mark.centre
	lead.target = mark.centre+Vector2.DOWN*5.*z
	lead.flank_lost = NOW
	lead.expiry = NOW+12.
	lead.flank_stage = leg

func _tie(i: int, other: Sector, z: float) -> void:
	var b: Field.Foot = lead.members[i]
	b.contact = true
	b.foe = other.members[i]
	b.foe.sensed_axis = Vector2.RIGHT*dir
	b.p = b.foe.p+Vector2.DOWN*z
	lead.engaged += 1

func _stale_edge(z: float) -> void:
	_setup()
	_contact(0.,15.91*z,3,3)
	lead = _group(side,3.38,23.88*z,3,true)
	var f: Front = _front()
	_order(enemy,z)
	lead.target = Vector2(1.29*dir,36.27*z)
	_expect(March.track(lead,command.sections,f,NOW),"回切仍以过期的外绕路标认定越翼")
	_expect(lead.target==lead.flank_point and lead.target.y*z>0. and lead.target.distance_to(enemy.centre)<4.,"回切后仍把旧路标报为占位")
	lead.centre.y = 38.*z
	_expect(not March.track(lead,command.sections,f,NOW+.5) and lead.mission.loss_reason.contains("越出该翼"),"实际已远离却因目标贴近旧落点而继续追赶")

func _turn_now(z: float) -> void:
	_setup()
	_contact(0.,24.*z,3,3)
	lead = _group(side,5.,29.*z,3,true)
	var f: Front = _front()
	_order(enemy,z,Leg.PASS)
	_expect(March.track(lead,command.sections,f,NOW),"外肩仍被牵制却失去目标")
	var hit: Vector2 = March.waypoint(lead,f)
	_expect(lead.flank_stage==Leg.TURN and (hit.y-enemy.centre.y)*z>0. and hit==lead.target,"整队越肩当拍直奔阵心或尚未释放外绕路标")

func _close_target(z: float) -> void:
	_setup()
	enemy = _group(1-side,0.,19.*z,3)
	lead = _group(side,0.,20.*z,3,true)
	var f: Front = _front()
	_order(enemy,z)
	_tie(2,enemy,z)
	lead.mission.observe(lead,NOW+2.,1.,command.sections)
	_expect(March.track(lead,command.sections,f,NOW+2.) and lead.flank_point==enemy.members[2].p,"回切后本队已贴住目标，撤走正面牵制仍中断攻击")
	_expect(not lead.mission.engaged() and lead.mission.target_side_peak==1 and lead.mission.side_peak==0,"单兵贴近被确认为整队侧击")
	lead.members[2].contact = false
	lead.engaged = 0
	lead.mission.observe(lead,NOW+2.25,1.,command.sections)
	_expect(not March.track(lead,command.sections,f,NOW+4.) and lead.mission.loss_reason.contains("脱离牵制"),"近战双方分离后沿用旧贴身记录")

func _mixed(z: float, locked: int) -> void:
	_setup()
	enemy = _group(1-side,0.,19.*z,3)
	var opposing: Sector = _group(1-side,0.,20.*z,3)
	lead = _group(side,0.,20.*z,3,true)
	_front()
	_order(enemy,z)
	for i: int in locked+5: _tie(i,enemy if i<locked else opposing,z)
	var task: Sector.Order = lead.mission
	task.observe(lead,NOW,1.,command.sections)
	_expect(task.interceptor_id==_number(opposing) and task.target_side_peak==locked and task.actual_side_peak==5,"异队与指定队的物理接触相混")
	if locked==1:
		_expect(task.local_control() and task.owns(Kind.WHEEL,1) and task.side_peak==0,"仅一名指定接触掩盖主力被邻队截停")
	else:
		_expect(task.engaged() and task.side_peak==2 and lead.flank_mark==_number(enemy),"指定队已有接战面，仍被邻队改写攻击令")

func _departing(z: float) -> void:
	_setup()
	enemy = _group(1-side,0.,19.*z,3)
	lead = _group(side,0.,20.*z,3,true)
	var f: Front = _front()
	_order(enemy,z)
	for i: int in 3: _tie(i,enemy,z)
	enemy.members[0].sensed_axis = Vector2.DOWN*z
	_fall(enemy)
	var task: Sector.Order = lead.mission
	task.observe(lead,NOW,1.,command.sections)
	_expect(task.target_side_peak==2 and task.original_side_peak==2 and task.actual_side_peak==2,"同拍决定撤离吞掉真实侧接")
	_expect(task.side_peak==0 and not task.engaged() and not March.track(lead,command.sections,f,NOW),"撤离中的敌军被确认为接战或继续被追击")
	task.finish(task.loss_reason)
	lead.revision += 1
	lead.request = Kind.MASS
	_expect(task.previous_result.target_side_peak==2 and task.previous_result.side_peak==0 and task.target_side_peak==0,"同拍重派丢失目标物理接触或新旧记录混用")

func _retarget(z: float) -> void:
	_setup()
	_contact(0.,24.*z,3,3)
	var first: Sector = enemy
	_contact(0.,20.*z,3,3)
	lead = _group(side,4.,25.*z,3,true)
	var f: Front = _front()
	_order(first,z)
	_tie(2,first,z)
	lead.mission.observe(lead,NOW,1.,command.sections)
	_fall(first)
	_expect(March.track(lead,command.sections,f,NOW+.5) and lead.flank_mark==_number(enemy),"失效后未选同翼牵制目标")
	_expect(lead.target.distance_to(enemy.centre)<4. and lead.target!=first.members[2].p,"续接仍沿用旧敌近身落点")
	_expect(lead.revision==1 and lead.expiry==NOW+12. and not March.track(lead,command.sections,f,NOW+12.),"续接延长了原有军令或吞掉到期")

# 前排先在原阵面接敌，再由邻队接战。保持原目标期间也要记住最后一次友军牵制。
# 每拍输入真实距离内的交手关系，军令评估、降级和恢复仍经过完整指挥流程。
func _pin_clock(held_ticks: int, interruption: int) -> void:
	_setup()
	lead = _group(side,0.,25.,2,true)
	help = _group(side,0.,20.,3)
	enemy = _group(1-side,1.,22.,3)
	var blocker := _group(1-side,6.,27.,3)
	for tick in range(-held_ticks,5):
		var local := tick in [1,2]
		var guarded := tick<=2-interruption or tick>2
		_line_at(lead,0. if tick<=2 else -2.)
		_line_at(help,0. if guarded else -3.)
		_line_at(enemy,4. if local else 1.)
		_line_at(blocker,1. if local else 6.)
		if guarded and not local:
			for k in 3: _pair(help.members[2+k],enemy.members[k])
		if tick<=0:
			for k in 2: _pair(lead.members[k],enemy.members[k+3])
		elif local:
			for k in 3: _pair(lead.members[2+k],blocker.members[k])
		if tick== -held_ticks:
			_front()
			_order(enemy,1.)
			lead.mandate = 10.
		var now := NOW+(tick+held_ticks)*.25
		command.step(soldiers,now)
		var m := lead.mission
		if tick==0: _expect(m.engaged() and m.clash.formed(),"换班之前未形成原阵面接战")
		if tick==1: _expect(m.local_control(),"没有遭遇邻队阻击")
		if tick==2:
			if interruption>6:
				_expect(not m.owns(Kind.WHEEL,1) and m.reason.contains("脱离牵制"),"无牵制时因本队正面交战而无限续令")
				return
			_expect(m.owns(Kind.WHEEL,1) and m.local_control(),"短暂停顿被错误追溯到本队接战前，过早撤令")
		if tick==4:
			_expect(m.owns(Kind.WHEEL,1) and not m.local_control() and lead.flank_mark==_number(enemy) and lead.expiry==NOW+12.,"换班后没有按原目标、原期限恢复")

func _line_at(s: Sector, x: float) -> void:
	for i in s.members.size():
		var b := s.members[i]
		b.contact = false
		b.foe = null
		b.sensed_axis = Vector2(b.dir,0.)
		b.p.x = x*dir-floori(i/5.)*b.dir
		b.man.pos = Vector3(b.p.x,0.,b.p.y)

func _pair(a: Field.Foot,b: Field.Foot) -> void:
	_expect(a.p.distance_to(b.p)<=minf(a.man.melee_reach(),b.man.melee_reach()),"换班演练双方不在武器距离内")
	a.contact = true
	b.contact = true
	a.foe = b
	b.foe = a
