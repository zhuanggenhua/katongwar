extends "res://tests/field_flank_contact_tests.gd"
## 双方均用正常士兵、命令和分队朝向。把近身、分队接战、交锋保持与任务结果分开检查。
const ContactFront := March.ContactFront
const Mode := Command.Mode

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		for z: float in [-1.,1.]:
			_pin(z)
			_outliers(z)
			_blocked(z)
			_retention(z)
			_direct(z)
			_shared(z)
			_ordered_retreat(z)
			_swings(z)
			_small(z)
	_clear()
	print("field_engagement ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _pin(z: float) -> void:
	_setup()
	var one := _contact(0.,22.*z,3,3)
	var two := _group(side,0.,22.*z,3)
	lead = _group(side,-4.,26.*z,3,true)
	var f := _front()
	_order(enemy,z)
	var pin := ContactFront.new()
	pin.read(enemy,command.sections,_number(lead))
	_expect(pin.confirmed() and pin.helpers.has(_number(one)),"真实正面牵制被忽略")
	_fall(one)
	one.members[0].man.swing = .1
	one.members[0].man.focus = enemy.members[0].id
	pin.read(enemy,command.sections,_number(lead))
	_expect(not pin.holding() and not pin.shoulder(z,dir,1.).is_finite(),"撤退队断后仍能吸引新侧击")
	_expect(March.track(lead,command.sections,f,NOW+.5),"短暂换班丢令")
	for i in 5:
		enemy.members[i].foe = two.members[0]
		two.members[i].foe = enemy.members[i]
		two.members[i].contact = true
	pin.read(enemy,command.sections,_number(lead))
	_expect(not pin.confirmed(),"多名敌人盯住一个人算成有效牵制")
	for i in 5: enemy.members[i].foe = two.members[i]
	_expect(March.track(lead,command.sections,f,NOW+1.) and lead.flank_mark==_number(enemy) and lead.flank_lost==NOW+1.,"换班改变目标或未继续牵制")
	pin.read(enemy,command.sections,_number(two))
	_expect(not pin.confirmed(),"拿自己的接触证明友军牵制")
	for i in range(1,5): enemy.members[i].contact = false
	two.members[0].exchange(enemy.members[0])
	pin.read(enemy,command.sections,_number(lead))
	_expect(not pin.confirmed() and pin.holding(),"一对实际交锋不能保持旧目标或错误启动新令")
	for i in 5: enemy.members[i].contact = true
	_expect(command.issue(_number(two),Mode.WITHDRAW,-1,two.centre-Vector2.RIGHT*dir*5.),"无法向牵制队发撤退令")
	pin.read(enemy,command.sections,_number(lead))
	_expect(not pin.confirmed(),"玩家已撤回牵制队仍算在列支撑")

func _outliers(z: float) -> void:
	_setup()
	lead = _group(side,0.,20.*z,3,true)
	enemy = _group(1-side,7.,20.*z,3)
	_order(enemy,z)
	for i in 2: _tie(i,enemy,z)
	_front()
	var m := lead.mission
	m.observe(lead,NOW,1.,command.sections)
	_expect(lead.body.count==13 and m.target_side_peak==2 and not m.engaged() and not m.pivot.is_finite(),"两名远出兵拖动主力")
	for b in lead.members: b.p = b.p.rotated(z*PI*.5)
	lead.formation.forward = Vector2.RIGHT.rotated(z*PI*.5)*dir
	lead.observe([],1.,0.)
	_expect(lead.body.count==13,"转向后主体范围仍沿世界轴")

func _blocked(z: float) -> void:
	_setup()
	lead = _group(side,0.,20.*z,3,true)
	enemy = _group(1-side,0.,20.*z,3)
	var stop := _group(1-side,0.,20.*z,3)
	_front()
	_order(enemy,z)
	for i in 7: _tie(i,enemy if i<2 else stop,z)
	_fall(enemy)
	for i in 2: enemy.members[i].yielding = true
	lead.mission.observe(lead,NOW,1.,command.sections)
	_expect(lead.mission.local_control() and lead.mission.owns(Kind.WHEEL,lead.revision) and lead.mission.interceptor_id==_number(stop),"两名退兵抵消了主力拦截")

func _retention(z: float) -> void:
	_setup()
	lead = _contact(0.,21.*z,3,3)
	_front()
	_order(enemy,z)
	var m := lead.mission
	m.observe(lead,NOW,1.,command.sections)
	_expect(m.engaged() and not m.clash.side_formed(),"正面接敌被标为侧压")
	var at := m.pivot
	for b in lead.members: b.contact = false
	m.observe(lead,NOW+.25,1.,command.sections)
	_expect(m.engaged() and not m.clash.formed() and at==m.pivot,"短暂失触丢失接战面")
	lead.members[0].contact = true
	lead.members[0].exchange(enemy.members[0])
	m.observe(lead,NOW+1.,1.,command.sections)
	m.observe(lead,NOW+1.5,1.,command.sections)
	_expect(m.engaged() and m.side_duration==0.,"仍在交锋却立即脱离或把宽限时间当作持续侧压")
	m.observe(lead,NOW+3.,1.,command.sections)
	_expect(not m.engaged() and not m.pivot.is_finite() and m.leg==Leg.TURN,"单兵无限保持整队交手")

func _direct(z: float) -> void:
	_setup()
	lead = _contact(0.,21.*z,3,3)
	var other := _group(1-side,2.,22.*z,3)
	_front()
	var id := _number(lead)
	_expect(command.issue(id,Mode.ENGAGE),"未接受整队接敌")
	lead.prey = _number(enemy)
	Command.Direct.prepare(lead,command.sections,1.,NOW)
	lead.prey = _number(other)
	Command.Direct.prepare(lead,command.sections,1.,NOW+.25)
	_expect(lead.mission.clash.target==_number(enemy) and lead.mission.engaged(),"近敌变化使已投入主力丢敌")
	_expect(command.issue(id,Mode.ATTACK,_number(other)),"未接受新目标")
	Command.Direct.prepare(lead,command.sections,1.,NOW+.5)
	_expect(lead.mission.mark==_number(other) and not lead.mission.engaged() and not lead.mission.pivot.is_finite(),"新指令沿用旧支点或改回原敌")

func _shared(z: float) -> void:
	_setup()
	lead = _contact(0.,21.*z,3,3)
	help = _group(side,0.,21.*z,3)
	var other := _group(1-side,1.,21.*z,3)
	_front()
	help.revision += 1
	help.request = Kind.MASS
	var m := help.mission
	m.purpose = Purpose.FOLLOW
	m.lead_id = _number(lead)
	help.target = help.centre+Vector2.RIGHT*dir
	for i in 3:
		help.members[i].contact = true
		help.members[i].foe = other.members[i]
	m.observe(help,NOW,1.,command.sections)
	_expect(not m.engaged() and m.peak==0,"把同行区域自卫算成协攻")
	for i in 3: help.members[i].foe = enemy.members[i]
	m.observe(help,NOW+.25,1.,command.sections)
	_expect(m.engaged() and m.peak==3,"先锋、后队接上同一敌阵却未确认")

func _ordered_retreat(z: float) -> void:
	_setup()
	lead = _contact(0.,19.*z,3,3)
	_front()
	var id := _number(enemy)
	var behind := enemy.centre+Vector2.RIGHT*dir*5.
	_expect(command.issue(id,Mode.WITHDRAW,-1,behind,NOW),"撤离令未发出")
	command.step(soldiers,NOW)
	_expect(not enemy.members[0].yielding,"前排尚在断后时被当成退兵")
	command.step(soldiers,NOW+1.)
	_expect(enemy.members[0].yielding,"撤退中的兵没有开始脱离")
	Command.Relief.observe(command.sections,command.doctrine,NOW+1.25,1.)
	_expect(enemy.members[0].giving_way_to(lead.members[0]),"在列士气清掉了手动撤退旗标")
	_hold(enemy)
	command.step(soldiers,NOW+1.5)
	_expect(not enemy.members[0].yielding,"接到坚守令后仍被当成退兵")

func _swings(z: float) -> void:
	_setup()
	lead = _contact(0.,20.*z,3,3)
	var other := _group(1-side,1.,20.*z,3)
	_front()
	_order(enemy,z)
	for i in 5:
		var b := lead.members[i]
		b.man.swing = .1
		b.man.focus = enemy.members[i].id
		b.near.append(enemy.members[i])
		b.foe = enemy.members[(i+1)%5]
	lead.mission.observe(lead,NOW,1.,command.sections)
	_expect(lead.mission.clash.formed() and lead.mission.clash.fighting==5,"同队换兵中断正在挥击的接战面")
	for i in 5: lead.members[i].foe = other.members[i]
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	var foes := lead.mission.Engagement.supporting(lead,command.sections)
	_expect(lead.mission.clash.formed() and foes.has(_number(enemy)) and not foes.has(_number(other)),"先锋感知到邻队后把挥击记到错误的敌队")
	for b in lead.members:
		b.near.clear()
		b.man.released = true
	foes = lead.mission.Engagement.supporting(lead,command.sections)
	_expect(foes.has(_number(other)) and not foes.has(_number(enemy)),"旧挥击结束后仍在引导后队追击")

func _small(z: float) -> void:
	for size in [2,3,4]:
		_setup()
		lead = _contact(0.,22.*z,1,2)
		lead.members.resize(size)
		_front()
		_order(enemy,z)
		lead.mission.observe(lead,NOW,1.,command.sections)
		_expect(lead.body.count==size and lead.mission.clash.formed(),"小队主体被错误剔除")
