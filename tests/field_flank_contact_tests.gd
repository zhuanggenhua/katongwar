extends "res://tests/field_flank_contract_tests.gd"
## 复核 7356 出现过的侧击接缝。双方、上下两翼对称，使用分队正式接敌和目标跟踪。
const Leg := Sector.Order.Leg

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*team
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
		_expect(task.outcome=="拦截" and not task.owns(Kind.WHEEL,1) and task.side_peak==0,"仅一名指定接触掩盖主力被邻队截停")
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
