extends "res://tests/field_coordination_tests.gd"
## 双向验证。只摆初始脚点，复用正式让位、交班与侧击任务。
const Passage := Command.Passage
const Rotation := Command.Relief.Rotation
const Observer := preload("res://tests/field_observer.gd")

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_cross()
		_relief_motion()
		for entry: float in [-1.,1.]: _handoff_lane(entry)
		_exchange()
		_entry()
		_turn()
	_clear()
	print("field_passage ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _cross() -> void:
	_setup()
	lead = _group(side,0.,0.,1)
	help = _group(side,-1.,0.,2,true)
	help.centre = help.home
	help.request = Kind.RELIEF
	help.action = Kind.RELIEF
	help.movement_goal = Vector2(dir*3.,0.)
	var v := help.members[2]
	var a := lead.members[2]
	v.offer(Field.Intent.FORM,help.movement_goal,Vector2(dir,0.),true)
	v.near.append(a)
	plan.yield_files = false
	Passage.arrange(command.sections,command.doctrine,1.)
	_expect(a.passage_for<0,"停用让位仍然横移")
	plan.yield_files = true
	a.contact = true
	Passage.arrange(command.sections,command.doctrine,1.)
	_expect(a.passage_for<0,"抽走了接敌者")
	a.contact = false
	a.station = a.p
	a.step = Vector2(dir,0.)
	Passage.arrange(command.sections,command.doctrine,1.)
	a.steer_file(1.)
	_expect(a.passage_for==_number(help) and absf(a.step.y)>.1 and a.step.x==dir,"未向侧面让出通路或覆盖纵向运动")
	_expect(lead.request<0 and a.station==a.p and v.seat==help.movement_goal,"让位改动阵位或军令")
	var field := Field.new()
	field.begin(1./60.,1.,0.,0.,INF)
	field._steer_order(v)
	_expect(v.step.x*dir>0. and absf(v.step.y)<.01,"友军开列时接替兵又绕路")
	a.passage_for = 999
	field._steer_order(v)
	_expect(absf(v.step.y)>.1,"替另一支队让位时也忽略了本队面前的阻挡")
	a.passage_for = _number(help)
	field.dispose()
	a.p += a.passage_shift*.5
	a.begin_order()
	a.step = Vector2.ZERO
	Passage.arrange(command.sections,command.doctrine,1.)
	a.steer_file(1.)
	a.begin_order()
	a.steer_file(1.)
	_expect(a.passage_for<0 and (a.station-a.p).dot(a.step)>0.,"通过后静止队伍未向本列归位")
	a.contact = true
	a.steer_file(1.)
	_expect(not a.closing_file,"归位期间接敌未交回自卫")
	a.contact = false
	_expect(command.issue(_number(lead),Sector.Order.Mode.HOLD),"测试未取得手动指挥")
	Passage.arrange(command.sections,command.doctrine,1.)
	_expect(a.passage_for<0,"让位抢占了玩家命令")
	v.near.clear()

# 走接防的实际阵位下达和寻路分支。不能只调用局部绕行动作，绕过正式列进行为。
func _relief_motion() -> void:
	_setup()
	lead = _group(side,0.,0.,1)
	help = _group(side,-1.,0.,3,true)
	help.centre = help.home
	help.request = Kind.RELIEF
	help.action = Kind.RELIEF
	help.target = Vector2(dir*3.,0.)
	var army := command.directors[side]
	army.front.width = 1.
	army.front.dir = dir
	var v := help.members[2]
	var a := lead.members[2]
	v.near.append(a)
	var field := Field.new()
	field.begin(1./60.,1.,0.,0.,INF)
	Command.Motion.execute(help,army,NOW)
	var seat := v.seat
	_expect(v.column_move and v.intent==Field.Intent.FORM and is_zero_approx(seat.y),"接防兵没有获得中列阵位")
	field._seek(v)
	_expect(absf(v.step.y)>.1 and v.seat==seat,"接防兵直撞没有让开的邻队")
	a.passage_for = _number(help)
	field._seek(v)
	_expect(v.step.x*dir>0. and is_zero_approx(v.step.y),"接防兵绕开了正在为自己让行的友军")
	a.passage_for = -1
	a.man.velocity = Vector3(dir*v.pace,0.,0.)
	field._seek(v)
	_expect(v.step.x*dir>0. and is_zero_approx(v.step.y),"同向行进仍强行绕行")
	a.man.velocity = Vector3.ZERO
	v.near.clear()
	enemy = _group(1-side,0.,0.,1)
	v.foe = enemy.members[2]
	v.near.append(v.foe)
	field._seek(v)
	_expect(v.step.x*dir>0. and is_zero_approx(v.step.y),"接防兵把敌方拦截者当作友军避让")
	v.near.clear()
	v.foe = enemy.members[3]
	v.contact = true
	field._seek(v)
	_expect(v.facing.is_equal_approx(v.p.direction_to(v.foe.p)),"接防列进覆盖了贴身自卫朝向")
	v.contact = false
	v.foe = null
	var rear := help.members[7]
	rear.near.append(v)
	field._seek(rear)
	_expect(rear.step.x*dir>0. and is_zero_approx(rear.step.y),"接防后排试图绕过本队前排")
	rear.near.clear()
	v.near.append(a)
	v.offer(Field.Intent.FORM,seat,Vector2(dir,0.),true)
	field._seek(v)
	_expect(v.step.x*dir>0. and is_zero_approx(v.step.y),"其他列进任务继承了接防绕行")
	help.mission.purpose = Purpose.GAP
	Command.Motion.execute(help,army,NOW+.25)
	field._seek(v)
	_expect(v.step.x*dir>0. and is_zero_approx(v.step.y),"缺口拦截被当成普通接防绕行")
	help.mission.purpose = Purpose.ORDINARY
	help.mission.phase = Sector.Order.Phase.CONTACT
	help.mission.pivot = help.target
	help.mission.facing = Vector2(dir,0.)
	Command.Motion.execute(help,army,NOW+.5)
	field._seek(v)
	_expect(v.step.x*dir>0. and is_zero_approx(v.step.y),"已经接战仍在绕行友队")
	v.near.clear()
	field.dispose()

func _handoff_lane(entry: float) -> void:
	_setup()
	plan.yield_files = true
	lead = _group(side,0.,0.,2)
	help = _group(side,-2.,0.,2,true)
	help.centre = help.home
	help.movement_goal = Vector2.ZERO
	help.nerve.covering = _number(lead)
	help.nerve.replacing = true
	help.nerve.entry_side = entry
	help.nerve.handoff_line = Vector2.ZERO
	lead.nerve.escort = _number(help)
	var v := help.members[2]
	var a := lead.members[7]
	var first := lead.members[2]
	first.contact = true
	a.p.y = .25*entry
	v.offer(Field.Intent.SAFETY,Vector2.ZERO,Vector2(dir,0.))
	v.near.append(a)
	v.near.append(first)
	Passage.arrange(command.sections,command.doctrine,1.)
	a.step = Vector2(dir,0.)
	a.steer_file(1.)
	_expect(a.passage_for==_number(help) and a.step.y*entry<0.,"交班后排挤向接替队的入口")
	_expect(first.passage_for<0 and not lead.nerve.planned and is_equal_approx(a.step.x,dir),"交班让路提前抽走前排或覆盖纵向移动")
	# 同拍有另一队从邻段经过，同一个脚点的让位方向以当前交班为准。
	var passing := _group(side,-2.,entry,2,true)
	passing.request = Kind.RELIEF
	passing.action = Kind.RELIEF
	passing.centre = passing.home
	passing.movement_goal = Vector2(0.,entry)
	var neighbor := passing.members[2]
	neighbor.offer(Field.Intent.FORM,passing.movement_goal,Vector2(dir,0.),true)
	neighbor.near.append(a)
	a.passage_for = -1
	v.near.clear()
	Passage.arrange(command.sections,command.doctrine,1.)
	_expect(a.passage_for==_number(passing),"未挡住接替兵时也禁止正常通行")
	v.near.append(a)
	Passage.arrange(command.sections,command.doctrine,1.)
	_expect(a.passage_for==_number(help) and a.passage_shift.y*entry<0.,"相同脚点让位权被邻段抢走")
	neighbor.near.clear()
	v.near.clear()

func _exchange() -> void:
	_setup()
	lead = _contact(0.,0.,5,2)
	lead.centre = lead.home
	help = _group(side,-2.,0.,2,true)
	help.centre = help.home
	var h := help.nerve
	h.covering = _number(lead)
	h.replacing = true
	h.entry_side = 1.
	h.intercept = help.centre
	Rotation.handoff(lead,help,NOW,1.)
	_expect(h.replacing and not lead.nerve.planned,"只到队心便让前排撤退")
	help.members[2].p.x = -dir
	help.members[2].contact = true
	help.members[2].foe = enemy.members[2]
	Rotation.handoff(lead,help,NOW+.25,1.)
	_expect(h.replacing and not lead.nerve.planned,"单人接触就令整队撤退")
	help.members[3].p.x = -dir
	Rotation.handoff(lead,help,NOW+.5,1.)
	_expect(not h.replacing and lead.nerve.planned and lead.nerve.anchor.y<0.,"接替兵抵达后未从另一侧交班")
	_expect(is_zero_approx(h.intercept.y),"接替点跟着撤兵移动")

func _entry() -> void:
	_setup()
	lead = _group(side,-14.,2.,3,true)
	lead.centre = lead.home
	lead.start = lead.centre
	lead.target = Vector2(0.,14.)
	var f := command.directors[side].front
	f.width = 1.
	f.dir = dir
	lead.formation.update(lead,1.,NOW,Vector2(dir,0.))
	var at := Command.Director.March.waypoint(lead,f)
	var tip := -INF
	for a in lead.members:
		tip = maxf(tip,lead.formation.station(a.id,at).x*dir)
	_expect(is_equal_approx(tip,-3.),"侧击入弯余量没有从前排起算")

func _turn() -> void:
	_setup()
	lead = _contact(0.,0.,1,1)
	lead.centre = lead.home
	lead.formation.update(lead,1.,NOW,Vector2(dir,0.))
	lead.flank_mark = _number(enemy)
	lead.flank_point = enemy.home
	lead.request = Kind.WHEEL
	lead.action = Kind.WHEEL
	lead.movement_goal = Vector2(0.,5.)
	for i in 5:
		lead.members[i].contact = i==1
		enemy.members[i].sensed_axis = Vector2.UP
	lead.mission.observe(lead,NOW,1.,command.sections)
	_expect(not lead.mission.engaged(),"一个人擦边就转入接战")
	var obs := Observer.new()
	var battle := Observer.Battle.new()
	battle.command = command
	battle.tick_count = 1
	obs.sample(battle)
	lead.members[2].contact = true
	lead.mission.observe(lead,NOW+.25,1.,command.sections)
	_expect(lead.mission.leg==Sector.Order.Leg.PRESS and lead.mission.side_peak==2,"指定队侧面已接战仍在外移")
	for tick in range(2,8): lead.mission.observe(lead,NOW+tick*.25,1.,command.sections)
	lead.request = -1
	battle.tick_count = 106
	obs.sample(battle)
	var route: Dictionary = obs.wheels.values()[0]
	_expect(route.flank==0 and route.terminal_flank==2 and route.reason=="形成接战面","结束拍漏记侧击或覆盖在令读数")
