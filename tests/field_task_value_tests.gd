extends "res://tests/field_allocation_tests.gd"
## 同一份设定左右镜像。每次只变现场兵力、通道或时间，权重从正式军团资源读取。
const Thrust := Command.Thrust

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*side
		_relief_or_rear()
		_rear_or_far_attack()
		_guard_presence()
		_reach_before_stall()
		_approach_cost()
		_empty_attack()
		_enemy_behind()
		_blocked_route()
	_clear()
	print("field_task_value ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _ready_attack() -> Thrust:
	_observe()
	var attack := command.attacks[side]
	attack.company = lead
	lead.thrust = lead.centre-Vector2(dir,0.)
	attack.peak = 1.
	attack.progress = NOW
	return attack

func _send(attack: Thrust) -> Allocation:
	var d := command.directors[side]
	var frame := _frame(NOW)
	frame.resolve(Mode.HOLD,2,Vector2.INF,false,attack,d.march,d.other_wing)
	return frame

# 后方已有一支苦战的整队，可以轮换这支队。不能给同一支预备队同时布置两份任务。
func _relief_or_rear() -> void:
	_setup()
	lead = _group(side,1.,0.,3)
	var guard := _contact(-2.,0.,3,2)
	guard.strength = 20
	guard.nerve.front_time = 5.
	guard.nerve.morale = 60.
	help = _group(side,-7.,0.,3,true,true)
	for i in plan.keep: _group(side,-15.,20.+i*6.,3,true,true)
	var attack := _ready_attack()
	_expect(attack.guarded_by_others(command.sections,help,1.),"未识别正在保护后路的守队")
	var frame := _send(attack)
	_expect(not attack.guarded_by_others(command.sections,help,1.),"已经交接撤出的守队仍被算作后路支援")
	_expect(not attack.support and help.nerve.replacing and help.nerve.covering==_number(guard),"最后可用队没有接替守队 %s"%[frame.awarded])
	_expect(Pool.count(side,command.sections,NOW)==plan.keep and frame.awarded.size()==1,"重复派队或挤占留守")
	_expect(not Pool.available(help,NOW),"换防在途兵力再次可调")

# 同一支机动队可就近保卫突破口，也可远援有敌的阵段。只改变后路是否有人留守。
func _rear_or_far_attack() -> void:
	for guarded in [false,true]:
		_setup()
		lead = _group(side,1.,0.,3)
		help = _group(side,-6.,0.,3,true)
		if guarded: _group(side,-2.5,0.,2)
		_contact(0.,Front.SPAN,3,3)
		var attack := _ready_attack()
		var d := command.directors[side]
		var frame := _frame(NOW)
		frame.front.advantage[3] = Pool.threshold(plan,Kind.MASS)
		frame.front.pressure.fill(0.)
		_expect(frame.front.local_need(frame.front.point(3),false)>0.,"远援样本没有交战需求")
		frame.resolve(Mode.ATTACK,3,Vector2.INF,false,attack,d.march,d.other_wing)
		_expect(frame.awarded.size()==1,"同一队被多次征用或无故闲置 %s"%[frame.awarded])
		if guarded:
			_expect(not attack.support and help.request==Kind.MASS and frame.front.band(help.target.y)==3,"后方有守队时未投入远处交锋 %s"%[frame.awarded])
		else:
			_expect(attack.support==help and help.request<0,"孤立先锋与远援同时需求时未选择近处后跟 %s"%[frame.awarded])

func _guard_presence() -> void:
	_setup()
	lead = _group(side,1.,0.,3)
	help = _group(side,-5.,0.,3,true)
	var other := _group(side,-2.5,0.,2)
	var attack := _ready_attack()
	var units := command.sections
	_expect(attack.guarded_by_others(units,help,1.),"实有后路支援未被识别")
	other.centre = Vector2(dir,0.)
	_expect(not attack.guarded_by_others(units,help,1.),"在先锋前方的友队被算作守住后路")
	other.centre = other.home
	other.standby = true
	_expect(not attack.guarded_by_others(units,help,1.),"把待命队或候选自己当成后跟")
	other.standby = false
	_assign(other,Kind.MASS,Vector2(dir*12.,0.))
	_expect(not attack.guarded_by_others(units,help,1.),"把已获远攻令的近邻当成守队")
	var frame := _send(attack)
	_expect(attack.support==help and other.request==Kind.MASS and other.revision==1,"未补孤立先锋或改写在途军令")
	_expect(frame.occupied.has(lead.thrust) and frame.occupied.has(attack.rear_anchor(1.)),"未同时保留入口和实际站位")
	_expect(_frame(NOW+.5).occupied.has(attack.rear_anchor(1.)),"下一拍丢失实际站位")

func _reach_before_stall() -> void:
	_setup()
	lead = _group(side,1.,0.,3)
	help = _group(side,-7.,0.,3,true)
	var attack := _ready_attack()
	var units := command.sections
	attack.progress = NOW-2.5
	lead.centre.x = lead.thrust.x+.8*dir
	attack.plan(side,units,[],[],command.doctrine,1.,NOW-.25)
	lead.centre.x = lead.thrust.x+.81*dir
	attack.plan(side,units,[],[],command.doctrine,1.,NOW)
	_expect(attack.company==lead and not attack.can_arrive(NOW,1.),"倒退后小幅回弹仍来不及续期，却允许派远队")
	_expect(attack.can_arrive(NOW,.1),"仍来得及到位的近队被停滞误拦")
	_send(attack)
	_expect(not attack.support,"即将结束的穿插仍借调远处队伍")
	lead.centre.x += dir
	attack.plan(side,units,[],[],command.doctrine,1.,NOW+.1)
	_expect(attack.can_arrive(NOW+.1,1.),"先锋恢复推进后仍沿用过期判断")
	_send(attack)
	_expect(attack.support==help,"恢复推进后未重新评估")

func _approach_cost() -> void:
	_setup()
	lead = _group(side,1.,0.,3)
	var mouth := _group(side,-.5,0.,3,true)
	help = _group(side,-3.,0.,3,true)
	var attack := _ready_attack()
	var pool: Array[Sector] = [mouth,help]
	_expect(attack.propose(command.sections,pool,1.)==help,"按缺口距离选队，忽略真正接应点")
	_setup()
	lead = _group(side,1.,0.,3)
	var blocked := _group(side,-6.,0.,3,true)
	var clear := _group(side,-2.5,3.5,3,true)
	_group(side,-4.5,0.,2)
	attack = _ready_attack()
	pool = [blocked,clear]
	var at := attack.rear_anchor(1.)
	_expect(is_equal_approx(Pool.arrival(blocked,at),Pool.arrival(clear,at)),"两队几何耗时不等")
	_expect(Pool.travel_time(blocked,at,command.sections,1.)>Pool.travel_time(clear,at,command.sections,1.),"阻塞样本无效")
	_expect(attack.propose(command.sections,pool,1.)==clear,"同距离路线未避开友军纵深")

# 全段有敌，但他们仍在远处。不能把中路空地当作已有局部交锋要求增援。
func _empty_attack() -> void:
	_setup()
	_contact(0.,-Front.SPAN,3,3)
	_group(1-side,15.,0.,1)
	help = _group(side,-7.,0.,3,true)
	_observe()
	var frame := _frame(NOW)
	var d := command.directors[side]
	d.front.advantage[2] = Pool.threshold(plan,Kind.MASS)+1.
	d.front.pressure.fill(0.)
	_expect(d.front.hostiles[2]>0 and d.front.local_need(d.front.point(2),false)==0.,"样本缺少远处敌队")
	frame.resolve(Mode.ATTACK,2,Vector2.INF,false,null,d.march,d.other_wing)
	_expect(help.request<0 and frame.awarded.is_empty(),"仅凭全段信号向空地派队")

func _enemy_behind() -> void:
	_setup()
	_contact(0.,-Front.SPAN,3,3)
	_group(1-side,-5.,0.,1)
	help = _group(side,-7.,0.,3,true)
	_observe()
	var frame := _frame(NOW)
	var d := command.directors[side]
	var post := frame.front.point(2)
	frame.front.advantage[2] = Pool.threshold(plan,Kind.MASS)+1.
	frame.front.pressure.fill(0.)
	_expect(frame.front.local_need(post,true)>0.,"己方纵深的敌人未产生接防需求")
	_expect(frame.front.local_need(post,false)==0.,"背后敌人被算作向前进攻的依据")
	frame.resolve(Mode.ATTACK,2,Vector2.INF,false,null,d.march,d.other_wing)
	_expect(help.request!=Kind.MASS,"为背后的敌人向空处前推")

func _blocked_route() -> void:
	_setup()
	help = _group(side,-7.,0.,3,true)
	_observe()
	var post := Vector2.ZERO
	var goal := Vector2(dir*2.5,0.)
	_assign(help,Kind.MASS,post)
	help.expiry = NOW+8.
	help.mission.observe(help,NOW,1.,command.sections)
	help.mission.observe(help,NOW+4.,1.,command.sections)
	help.request = -1
	_expect(help.mission.blocked_from==help.centre,"没有保存实际受阻的位置")
	_expect(not Pool.requires_move(help,goal,post,Kind.MASS,1.,NOW+4.,false),"刚受阻的同一路线原地重发")
	_expect(Pool.requires_move(help,goal,post,Kind.MASS,1.,NOW+4.,true),"紧急调令没有重新评估")
	_expect(Pool.requires_move(help,goal,post,Kind.MASS,1.,help.expiry,false),"原期限过后仍封锁路线")
	_expect(Pool.requires_move(help,goal+Vector2.UP*5.,post+Vector2.UP*5.,Kind.MASS,1.,NOW+4.,false),"不同通道受到旧任务影响")
	help.centre.y += 3.
	_expect(Pool.requires_move(help,goal,post,Kind.MASS,1.,NOW+4.,false),"已换位的部队不能再试")
	_assign(help,Kind.RELIEF,post)
	_expect(not help.mission.blocked_from.is_finite(),"新任务继承了上一条的受阻证据")
