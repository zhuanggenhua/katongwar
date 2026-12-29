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
