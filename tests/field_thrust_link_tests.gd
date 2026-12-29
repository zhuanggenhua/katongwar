extends "res://tests/field_task_value_tests.gd"
## 同一缺口沿双方进军方向镜像。军团先任用后跟队，再用真实队心检查覆盖、停步及解令。

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_rendezvous()
		_release_early()
		_departing_neighbor()
		_limit_and_manual()
	_clear()
	print("field_thrust_link ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _pair() -> Thrust:
	_setup()
	lead = _group(side,1.,0.,3)
	help = _group(side,-6.,0.,3,true)
	var attack := _ready_attack()
	_send(attack)
	_expect(attack.support==help,"样本未取得后跟队")
	return attack

func _limit_and_manual() -> void:
	var attack := _pair()
	var cap := plan.leash*.75
	lead.centre = lead.thrust+Vector2(dir*(cap-.1),0.)
	help.centre = attack.rear_anchor(1.)
	_step(attack,NOW+.5)
	_expect((lead.movement_goal.x-lead.thrust.x)*dir<=cap,"接近限深时还下发越界推进令")
	var other := _group(side,0.,0.,2,true)
	var mark := _group(1-side,22.,0.,2)
	mark.centre = mark.home
	other.centre = lead.centre-Vector2(dir,0.)
	other.revision = 1
	other.mission.issue(Sector.Order.Mode.ATTACK,1,NOW,other.centre,Vector2(dir,0.),_number(mark))
	attack.cancel(help)
	help.centre = help.home
	lead.centre = lead.thrust+Vector2(dir*plan.leash*.5,0.)
	_expect(not help.in_support_range(lead.centre,side,1.) and other.in_support_range(lead.centre,side,1.),"手令样本应只有远攻队在身旁")
	attack.advance(1.,command.sections,command.doctrine,NOW)
	_expect(lead.breach_order=="稳住缺口","手动远攻的队伍以发令点冒充近处支援")
	other.mission.secure(other.centre,Vector2(dir,0.),"坚守")
	attack.advance(1.,command.sections,command.doctrine,NOW)
	_expect(lead.breach_order=="穿插突击","手动坚守队无法就地支援")

func _step(attack: Thrust, now: float) -> void:
	attack.plan(side,command.sections,[],[],command.doctrine,1.,now)
	attack.maintain()
	attack.advance(1.,command.sections,command.doctrine,now)

func _rendezvous() -> void:
	var attack := _pair()
	var goal := lead.thrust
	var cap := plan.leash*.75
	lead.centre = goal+Vector2(dir*cap,0.)
	var at := attack.rear_anchor(1.)
	_step(attack,NOW+.5)
	_expect(attack.support==help and attack.company==lead and help.movement_goal.is_equal_approx(at),"达到纵深上限便丢掉在途后跟")
	if not attack.company: return
	_expect(lead.breach_order=="稳住缺口" and lead.movement_goal.is_equal_approx(lead.centre),"等待后跟时仍深追或倒退")
	_expect(not attack.guarded_by_others(command.sections,null,1.),"在途后跟提前算作有人守住入口")
	help.centre = at
	_step(attack,NOW+.75)
	_expect(attack.guarded_by_others(command.sections,null,1.),"到达入口的后跟未提供实际支援")
	lead.centre.x += dir*.5
	_step(attack,NOW+1.)
	_expect(not attack.guarded_by_others(command.sections,null,1.),"先锋脱离实际支援范围仍算有人托底")
	_expect(lead.movement_goal.x*dir<=goal.x*dir+cap and not Pool.available(help,NOW+1.),"越过停步线或后跟重复可调")
	_step(attack,NOW+Thrust.PROGRESS_TIMEOUT)
	_expect(not attack.company and not attack.support and not help.thrust.is_finite(),"越界挤动给交接续期")

func _release_early() -> void:
	var attack := _pair()
	help.nerve.phase = Sector.Resolve.Phase.FALL
	_step(attack,NOW+.25)
	_expect(attack.company==lead and not attack.support and not help.thrust.is_finite(),"后跟中断导致正常穿插被撤销")
	lead.centre = lead.thrust+Vector2(dir*plan.leash*.75,0.)
	_step(attack,NOW+.5)
	_expect(not attack.company,"没有后跟却在纵深上限空等")
	attack = _pair()
	lead.nerve.phase = Sector.Resolve.Phase.FALL
	_step(attack,NOW+.25)
	_expect(not attack.company and not attack.support and not help.thrust.is_finite(),"先锋撤离后后跟仍在追赶")

func _departing_neighbor() -> void:
	_setup()
	lead = _group(side,1.,0.,3)
	var other := _group(side,0.,0.,2,true)
	var attack := _ready_attack()
	var depth := plan.leash*.5
	lead.centre = lead.thrust+Vector2(dir*depth,0.)
	other.centre = attack.rear_anchor(1.)
	_assign(other,Kind.MASS,Vector2(dir*12.,0.))
	attack.advance(1.,command.sections,command.doctrine,NOW)
	_expect(lead.breach_order=="稳住缺口","正执行远攻令的友队被当作后路支援")
	other.engaged = 2
	attack.advance(1.,command.sections,command.doctrine,NOW+.25)
	_expect(lead.movement_goal.x*dir>lead.centre.x*dir and not attack.guarded_by_others(command.sections,null,1.),"远调但尚在交手的侧肩被当作离场或固定守队")
	other.engaged = 0
	other.request = -1
	attack.advance(1.,command.sections,command.doctrine,NOW+.5)
	_expect(lead.movement_goal.x*dir>lead.centre.x*dir,"入口已有真实支援仍无法推进")
	other.centre = lead.centre+Vector2(0.,3.)
	other.nerve.covering = _number(lead)
	other.nerve.intercept = other.centre
	other.engaged = 3
	attack.advance(1.,command.sections,command.doctrine,NOW+.75)
	_expect(lead.movement_goal.x*dir>lead.centre.x*dir and not attack.guarded_by_others(command.sections,null,1.),"并肩战斗的掩护队应能支撑先锋，但无人替它值守后路")
	other.nerve.phase = Sector.Resolve.Phase.FALL
	attack.advance(1.,command.sections,command.doctrine,NOW+1.)
	_expect(lead.breach_order=="稳住缺口","正在后撤的队伍不能支撑先锋深入")
