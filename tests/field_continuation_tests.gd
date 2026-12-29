extends "res://tests/field_flank_contact_tests.gd"
## 已贴住外肩后目标撤离。验证换的是目标，原令、消耗掉的时间和接触记录都保留。

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		for z: float in [-1.,1.]:
			_continue(z)
			_decline(z)
			_shelter(z)
			_en_route(z)
			_emergency(z,true)
			_emergency(z,false)
	_clear()
	print("field_continuation ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _depart(z: float) -> Front:
	_setup()
	_contact(0.,24.*z,3,3)
	var first := enemy
	_contact(0.,19.*z,3,3)
	lead = _group(side,1.,25.*z,3,true)
	var f := _front()
	_order(first,z)
	lead.action = Kind.WHEEL
	for i in [1,2,3]: _tie(i,first,z)
	lead.mission.observe(lead,NOW,1.,command.sections)
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(lead.mission.engaged() and lead.mission.side_peak==3,"准备条件未形成接战")
	_fall(first)
	for i in [1,3]:
		lead.members[i].contact = false
		lead.members[i].foe = null
	lead.engaged = 1
	lead.mission.observe(lead,NOW+.5,1.,command.sections)
	return f

func _continue(z: float) -> void:
	var f := _depart(z)
	var m := lead.mission
	var first := lead.flank_mark
	var director := command.directors[side]
	director.front = f
	_expect(not m.engaged() and m.owns(Kind.WHEEL,1),"军团复核前分队自行撤销了军令")
	Command.Motion.execute(lead,director,NOW+.5)
	_expect(lead.movement_goal==lead.centre and lead.members[4].preferred_company<0,"待复核时还在追撤离者")
	_expect(March.track(lead,command.sections,f,NOW+.75) and lead.flank_mark==_number(enemy),"未续接相邻的牵制目标")
	_expect(m.owns(Kind.WHEEL,1) and m.original_mark==first and lead.expiry==NOW+12. and m.side_peak==3,"换目标延长了期限或重置原令")
	_expect(m.leg==Leg.TURN and not m.engaged() and not m.pivot.is_finite(),"仍使用旧接触点")
	Command.Motion.execute(lead,director,NOW+.75)
	_expect(lead.members[4].preferred_company==_number(enemy) and lead.movement_goal.y*z<lead.centre.y*z,"军令续接没有落实到脚点")
	for i in [1,2,3]: _tie(i,enemy,z)
	m.observe(lead,NOW+1.,1.,command.sections)
	_expect(m.engaged() and m.side_duration<=.25,"把两个目标的侧压时间连在一起")

func _decline(z: float) -> void:
	var f := _depart(z)
	lead.expiry = NOW+.8
	_expect(not March.track(lead,command.sections,f,NOW+.75),"改派至期限内够不到的阵面")
	lead.expiry = NOW+12.
	var first := command.sections[lead.flank_mark]
	_tie(1,first,z)
	_expect(not March.track(lead,command.sections,f,NOW+1.),"还在贴身自卫时强拉整队转向")
	lead.members[1].contact = false
	lead.members[1].foe = null
	_fall(enemy)
	_expect(not March.track(lead,command.sections,f,NOW+1.25),"转追也在撤退的邻队")

func _shelter(z: float) -> void:
	_setup()
	lead = _group(side,0.,23.*z,2,true)
	_group(side,-2.,23.*z,2)
	var fleeing := _group(1-side,4.,23.*z,2)
	var shelter := _group(1-side,5.,25.*z,2)
	var f := _front()
	f.enemy_loss = 1.
	lead.fought = true
	_fall(fleeing)
	Command.Director.Pursuit.assign(side,command.sections,plan,f,false,NOW)
	_expect(not lead.pursuit_target.is_finite(),"追击令把分队引进整队敌军")
	shelter.centre.y += z*12.
	Command.Director.Pursuit.assign(side,command.sections,plan,f,false,NOW+.25)
	_expect(lead.pursuit_target==fleeing.centre,"无掩护的近处目标也被禁止追击")

func _en_route(z: float) -> void:
	_setup()
	_contact(0.,24.*z,3,3)
	var first := enemy
	_contact(0.,20.*z,3,3)
	lead = _group(side,4.,25.*z,3,true)
	var f := _front()
	_order(first,z)
	lead.action = Kind.WHEEL
	_fall(first)
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	var director := command.directors[side]
	director.front = f
	Command.Motion.execute(lead,director,NOW+.25)
	_expect(lead.members[4].preferred_company<0 and lead.movement_goal==lead.centre,"移动中丢失目标后仍在前追")
	lead.expiry = NOW+.51
	_expect(not March.track(lead,command.sections,f,NOW+.5),"行军中接了期限内无法赶到的新目标")

func _emergency(z: float, nearby: bool) -> void:
	_depart(z)
	var d := command.directors[side]
	var ranks := [[],[]]
	for b in soldiers: ranks[b.team].append(b)
	var alarm := Vector2(0.,lead.centre.y if nearby else -lead.centre.y)
	d.think(plan,NOW+.75,ranks[side],ranks[1-side],command.sections,alarm,true,command.doctrine.minimum_column)
	if nearby:
		_expect(lead.request!=Kind.WHEEL,"近处突破未优先处理")
	else:
		_expect(lead.request==Kind.WHEEL and lead.flank_mark==_number(enemy),"远翼警报中断了本翼接续")
