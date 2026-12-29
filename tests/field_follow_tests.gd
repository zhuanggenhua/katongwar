extends "res://tests/field_coordination_tests.gd"
## 双方各自沿用调兵测试的同一处接战。推进时只允许移动行军落点，原军令仍是验收依据。

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_approach()
		_arrival()
		_lost()
	_clear()
	print("field_follow ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _approach() -> void:
	_push()
	for foot in help.members:
		foot.foe = enemy.members[0]
	command.step(soldiers,NOW)
	_expect(_assigned(help,Kind.MASS,Purpose.FOLLOW),"未获接应令")
	var original := help.target
	var revision := help.revision
	var expiry := help.expiry
	_expect(help.members.all(func(b: Field.Foot)->bool: return b.column_move and b.intent==Field.Intent.FORM),"看见敌兵就抛弃接应阵位")
	for foot in enemy.members:
		foot.p.x += dir*.5
	for foot in lead.members:
		foot.p.x += dir*.5
	command.step(soldiers,NOW+.5)
	_expect(_assigned(help,Kind.MASS,Purpose.FOLLOW) and help.revision==revision and help.expiry==expiry,"调整接应位置抢占或续期")
	_expect(help.target==original and help.movement_goal==help.mission.rendezvous,"移动了原接应区域或没有执行新落点")
	_expect((help.movement_goal.x-original.x)*dir>0. and help.movement_goal.distance_to(original)<=1.001,"接应落点未向前或单次变化过大")
	_expect((help.movement_goal.y-lead.centre.y)*(original.y-lead.centre.y)>0.,"向另一翼横穿先锋")
	_expect(help.mission.peak==0 and not help.mission.engaged(),"未实际贴身就上报接敌")
	_hold(help)
	_expect(not help.mission.rendezvous.is_finite(),"接管后保留了旧落点")

func _arrival() -> void:
	_push()
	command.step(soldiers,NOW)
	var task := help.mission
	help.centre = help.target+Vector2(dir*2.,0.)
	task.rendezvous = help.centre
	task.observe(help,NOW+.25,1.,command.sections)
	_expect(task.owns(Kind.MASS,help.revision) and not help.arrived,"把移动路标误当成原接应区域")
	task.rendezvous = Vector2.INF
	help.centre = help.target
	task.observe(help,NOW+.5,1.,command.sections)
	_expect(help.arrived and task.peak==0,"无敌人时到达指定区域也被记成接战")

func _lost() -> void:
	_push()
	command.step(soldiers,NOW)
	command.step(soldiers,NOW+.5)
	_expect(help.mission.rendezvous.is_finite(),"接应期间没有找到正在交战的敌队")
	_fall(enemy)
	command.step(soldiers,NOW+1.)
	_expect(not help.mission.rendezvous.is_finite() and help.movement_goal==help.target,"跟随已后撤的敌军")
	_fall(lead)
	command.step(soldiers,NOW+1.5)
	_expect(not _assigned(help,Kind.MASS,Purpose.FOLLOW),"接应先锋撤退后仍向前追击")
