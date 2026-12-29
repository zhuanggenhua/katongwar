extends "res://tests/field_coordination_tests.gd"
## 双方在相同交锋几何上验证选派和交接，不靠自然战例碰巧出现近邻干扰。
const Rotation := Command.Relief.Rotation
const Phase := Sector.Resolve.Phase

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_allocation()
		_entry_lane()
		_same_front()
		_swing_focus()
		_split_approach()
		_vacated()
		_fallback()
		_control()
	_clear()
	print("field_handoff ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _prepare() -> void:
	_setup()
	lead = _contact(0.,0.,3,2)
	lead.centre = lead.home
	lead.engaged = 5
	lead.strength = 20
	lead.nerve.front_time = 5.
	lead.nerve.morale = 60.
	help = _group(side,-5.,0.,3,true,true)
	help.centre = help.home
	help.formation.update(help,1.,NOW,Vector2(dir,0.))

func _propose() -> Rotation.Proposal:
	return Rotation.propose(command.sections,side,plan,NOW,1.,0)

func _advance(t: float) -> void:
	Command.Relief.assign(command.sections,command.threats,command.doctrine,t,1.,[0,0],false)

func _allocation() -> void:
	_prepare()
	_advance(NOW)
	_expect(lead.nerve.escort==-1 and help.standby,"正常救援抢在军团评估前消耗轮换队")
	_expect(Rotation.propose(command.sections,side,plan,NOW,1.,1)==null,"轮换突破留守底线")
	var a := _propose()
	_expect(a!=null and a.ward==lead and a.helper==help and a.eta>0. and a.score>0.,"未提取可比较的接班候选")
	if not a: return
	_expect(Rotation.propose(command.sections,side,plan,NOW,1.,0,[a.goal])==null,"占用了在途军令的入口")
	_expect(help.standby and not help.nerve.replacing and lead.nerve.escort<0,"提名时已占用分队")
	_hold(help)
	_expect(not Rotation.commit(a,NOW) and lead.nerve.escort<0,"接管后仍执行失效的轮换提案")

func _entry_lane() -> void:
	for sign_z: float in [-1.,1.]:
		_prepare()
		var crowd := _group(side,-3.,2.5*sign_z,2)
		crowd.centre = crowd.home
		var a := _propose()
		_expect(a!=null and a.entry_side==-sign_z,"未从较空一侧交班")
		if not a: continue
		var slow := Rotation.Pool.lane_cost(help,Vector2(-dir,1.6*sign_z),command.sections,1.)
		for b in crowd.members: b.man.velocity = Vector3(dir*b.pace,0.,0.)
		var clear := Rotation.Pool.lane_cost(help,Vector2(-dir,1.6*sign_z),command.sections,1.)
		_expect(clear<slow,"同向让开的友军仍计为阻塞")

func _send() -> bool:
	_prepare()
	var selected := Rotation.commit(_propose(),NOW)
	_expect(selected and help.nerve.covering==_number(lead) and lead.nerve.escort==_number(help),"军团提交后缺少双向交班关系")
	return selected

func _same_front() -> void:
	if not _send(): return
	var neighbor := _group(1-side,0.,1.5,1)
	for i in [1,2,3]:
		var b := help.members[i]
		b.p = Vector2(-dir,i-2.)
		b.contact = true
		b.foe = neighbor.members[i]
	help.centre = Vector2(-dir*2.,0.)
	_advance(NOW+.25)
	_expect(help.nerve.replacing and not lead.nerve.planned,"与邻段交战被误作接管本段")
	_expect(help.members[2].preferred_company==_number(enemy),"接替队没有延续本段近战对象")
	for i in [1,2]: help.members[i].foe = enemy.members[i]
	_advance(NOW+.5)
	_expect(not help.nerve.replacing and lead.nerve.planned and lead.nerve.phase==Phase.FALL,"接住本段敌兵后未完成交班")
	var post := help.nerve.intercept
	lead.centre.x -= dir*4.
	_advance(NOW+.75)
	_expect(help.nerve.intercept==post and help.nerve.covering==_number(lead),"接替队随旧守队后移")
	_advance(NOW+7.)
	_expect(help.nerve.covering<0 and lead.nerve.escort<0,"掩护结束后残留交班关系")

func _swing_focus() -> void:
	_prepare()
	var neighbor := _group(1-side,1.,.5,1)
	for i in 3:
		var b := lead.members[i]
		b.man.swing = .1
		b.man.focus = neighbor.members[i].id
		b.near.append(neighbor.members[i])
	var a := _propose()
	_expect(a!=null and a.enemy==_number(neighbor),"交班候选未按旧守队实际挥击的敌队选择")
	_expect(a!=null and a.line.is_equal_approx(Vector2(0.,-1.)),"交班线未取实际交手的三名守兵脚点")

	if not _send(): return
	neighbor = _group(1-side,1.,.5,1)
	help.centre = Vector2(-dir*2.,0.)
	for i in [1,2]:
		var b := help.members[i]
		b.p = Vector2(0.,i-2.)
		b.contact = true
		b.foe = enemy.members[i]
		b.near.append(neighbor.members[i])
		b.near.append(enemy.members[i])
		b.man.swing = .1
		b.man.focus = neighbor.members[i].id
	_advance(NOW+.25)
	_expect(help.nerve.replacing and not lead.nerve.planned,"仍在挥击邻段敌兵却提前交班")
	for i in [1,2]:
		help.members[i].foe = neighbor.members[i]
		help.members[i].man.focus = enemy.members[i].id
	_advance(NOW+.5)
	_expect(not help.nerve.replacing and lead.nerve.planned,"实际挥击本段敌兵却受感知偏好阻止交班")

func _split_approach() -> void:
	if not _send(): return
	for i in [1,2,3]: help.members[i].p = Vector2(-dir,i-2.)
	_advance(NOW+.25)
	_expect(help.nerve.replacing,"主群未跟上就由脱节的先头兵接班")
	help.centre = Vector2(-dir*2.,1.75)
	for i in [1,2,3]: help.members[i].p = Vector2(-dir*(i-2.),1.75)
	_advance(NOW+.5)
	_expect(help.nerve.replacing,"三名士兵在侧方掠过就让旧防线撤退")
	help.members[1].p = Vector2(-dir,0.)
	_advance(NOW+.75)
	_expect(lead.nerve.planned,"新守队正面就位后仍要求和旧队挤在同一处交手")

func _vacated() -> void:
	if not _send(): return
	enemy.nerve.phase = Phase.FALL
	for b in lead.members:
		b.contact = false
		b.foe = null
	lead.engaged = 0
	lead.nerve.safe = 1.25
	lead.centre.x += dir*3.
	_advance(NOW+1.25)
	_expect(help.nerve.replacing and not lead.nerve.planned,"无人冲击时在接替队到位前撤出")
	for i in [1,2,3]: help.members[i].p = Vector2(-dir,i-2.)
	help.centre = Vector2(-dir*2.,0.)
	_advance(NOW+1.5)
	_expect(lead.nerve.planned and help.nerve.handoff_line.is_equal_approx(Vector2.ZERO),"敌人离开后未接管原阵地")
	_expect(help.members[2].preferred_company<0,"仍优先追击已后撤的敌队")

func _fallback() -> void:
	if not _send(): return
	lead.nerve.phase = Phase.ROUT
	lead.nerve.onset = NOW+5.75
	_advance(NOW+5.75)
	_expect(not lead.nerve.planned and not help.nerve.replacing and help.nerve.covering==_number(lead),"原队溃退未转掩护或误记交班")
	_advance(NOW+6.25)
	_expect(help.nerve.covering==_number(lead) and not help.nerve.rescue,"撤离掩护沿用临近失效的交班时限或错误领取突围任务")

func _control() -> void:
	if not _send(): return
	_hold(lead)
	_advance(NOW+.25)
	_expect(lead.controlled() and lead.nerve.escort<0 and help.nerve.covering<0,"主动轮换与玩家调令重叠")
	_prepare()
	plan.resolve.rotate = false
	_expect(_propose()==null,"关闭主动轮换后仍产生调派候选")
