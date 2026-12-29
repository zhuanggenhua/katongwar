extends "res://tests/field_allocation_tests.gd"
## 两军镜像检查各类机动的挡路、改选、解除阻挡和应急例外。
const Rotation := Command.Relief.Rotation

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_line_access(true)
		_line_access(false)
		_inbound_access()
		_reassign_post(Mode.HOLD)
		_reassign_post(Mode.REPAIR)
		_hold_reserve()
		_engaged_post()
		_support_access()
		_gap_access()
		_rotation_access()
		_rear_access()
	_clear()
	print("field_dispatch_access ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _assign_line(defend: bool, urgent := false) -> void:
	_observe()
	var d := command.directors[side]
	var frame := _frame(NOW)
	frame.front.pressure[2] = Pool.threshold(plan,Kind.RELIEF)+1. if defend else 0.
	frame.front.advantage[2] = Pool.threshold(plan,Kind.MASS)+1.
	var mode := Mode.REPAIR if defend else Mode.ATTACK
	frame.resolve(mode,2,Vector2.ZERO if urgent else Vector2.INF,false,null,d.march,d.other_wing)

func _line_access(defend: bool) -> void:
	_setup()
	plan.support_push = false
	_contact(0.,0.,2,4)
	help = _group(side,-11.,0.,3,true)
	var wall := _group(1-side,-7.,0.,2)
	var kind := Kind.RELIEF if defend else Kind.MASS
	_assign_line(defend)
	_expect(help.request<0,"普通%s令穿越拦路敌阵"%Kind.keys()[kind])
	_fall(wall)
	_assign_line(defend)
	_expect(help.request==kind,"拦路敌退开后仍拒绝接触目标阵段")
	_setup()
	plan.support_push = false
	_contact(0.,0.,2,4)
	help = _group(side,-11.,0.,3,true)
	_group(1-side,-7.,0.,2)
	var alternate := _group(side,-11.,11.,3,true)
	_assign_line(defend)
	_expect(help.request<0 and alternate.request==kind,"未选通路畅通的另一支机动队")
	if defend:
		_setup()
		_contact(0.,0.,2,4)
		help = _group(side,-11.,0.,3,true)
		_group(1-side,-7.,0.,2)
		_assign_line(true,true)
		_expect(help.request==Kind.RELIEF,"紧急处理突破时仍套用普通调兵限制")

func _inbound_access() -> void:
	_setup()
	_contact(0.,0.,2,4)
	help = _group(side,-11.,0.,3,true)
	var wall := _group(1-side,-7.,0.,2)
	_observe()
	_assign(help,Kind.RELIEF,Vector2(-dir*1.5,0.))
	help.expiry = NOW+25.
	var front := command.directors[side].front
	var dispatch := Allocation.ReliefDispatch.new(front,Vector2.ZERO)
	_expect(dispatch.inbound(command.sections,side,front,NOW)==0,"无法抵达的在途接防队仍抵扣本段需求")
	_fall(wall)
	_expect(dispatch.inbound(command.sections,side,front,NOW)>0,"通路恢复后未重新计入在途接防队")
	_expect(help.request==Kind.RELIEF and help.revision==1,"检查在途通路时擅自撤销已生效军令")

func _support_access() -> void:
	_push()
	var wall := _group(1-side,-2.,0.,2)
	_observe()
	plan.keep = 0
	lead.thrust = lead.centre
	var front := command.directors[side].front
	front.advantage[2] = Pool.threshold(plan,Kind.MASS)+1.
	var pool: Array[Sector] = [help]
	var minimum := command.doctrine.minimum_column
	var bid := Allocation.Push.propose(side,pool,command.sections,front,plan,NOW,minimum,[])
	_expect(not bid,"接应队直穿拦截队去找先锋")
	for b in wall.members: b.p.y -= 3.
	_observe()
	front.advantage[2] = Pool.threshold(plan,Kind.MASS)+1.
	bid = Allocation.Push.propose(side,pool,command.sections,front,plan,NOW,minimum,[])
	_expect(bid and bid.goal.y>0.,"一侧入口被封后没有改走另一肩")
	var occupied: Array[Vector2] = []
	if bid: occupied.append(bid.goal)
	_fall(wall)
	bid = Allocation.Push.propose(side,pool,command.sections,front,plan,NOW,minimum,occupied)
	_expect(bid and bid.goal.y<0. and bid.lead_id==_number(lead),"拦路队撤离后原肩仍被封死")

func _short_post() -> void:
	_setup()
	plan.weights[Mode.FLANK] = 0.
	_contact(0.,0.,2,4)
	help = _group(side,-11.,0.,3,true)
	_assign(help,Kind.RELIEF,Vector2(-dir*1.5,0.))
	help.expiry = NOW+25.
	_group(1-side,-7.,0.,2)

func _resolve_post(mode: int, now := NOW) -> Allocation:
	_observe()
	var d := command.directors[side]
	var frame := _frame(now)
	frame.front.pressure[2] = Pool.threshold(plan,Kind.RELIEF)+1.
	frame.resolve(mode,2,Vector2.INF,false,null,d.march,d.other_wing)
	return frame

func _reassign_post(mode: int) -> void:
	_short_post()
	var a := _group(side,-6.,7.,3,true)
	var b := _group(side,-6.,-7.,3,true)
	var frame := _resolve_post(mode)
	_expect(frame.awarded.size()==1 and (a.request==Kind.RELIEF)!=(b.request==Kind.RELIEF),"被截断的旧接防队占住名额或引发重复派令")
	_expect(frame.defenders==1 and frame.occupied.count(help.target)==1,"入口未被可到达的替补单独占用")
	_expect(not frame.available.has(help) and help.request==Kind.RELIEF and help.revision==1 and help.target==Vector2(-dir*1.5,0.),"解除入口占用时抢回原军令")
	frame = _resolve_post(mode,NOW+.5)
	_expect(frame.awarded.is_empty() and frame.defenders==1 and frame.occupied.count(help.target)==1,"替补在途仍向同一入口增派队伍")

func _hold_reserve() -> void:
	_short_post()
	for i in plan.keep: _group(side,-6.,7.+i*5.,3,true,true)
	var frame := _resolve_post(Mode.REPAIR)
	_expect(frame.defenders==0 and not frame.occupied.has(help.target),"受阻的旧令仍虚报覆盖")
	_expect(frame.awarded.is_empty() and Pool.count(side,command.sections,NOW)==plan.keep,"为接替受阻队透支最低留守")

func _engaged_post() -> void:
	for arrived in [false,true]:
		_setup()
		plan.weights[Mode.FLANK] = 0.
		if not arrived: _contact(0.,0.,2,4)
		var sent := _contact(0.,0.,2,4) if arrived else _contact(-8.,-6.,3,2)
		sent.mobile = true
		_assign(sent,Kind.RELIEF,Vector2(-dir*1.5,0.))
		sent.expiry = NOW+25.
		help = _group(side,-6.,7.,3,true)
		_observe()
		sent.formation.update(sent,1.,NOW,Vector2(dir,0.))
		sent.mission.observe(sent,NOW,1.,command.sections)
		_expect(sent.engaged>0 and sent.mission.engaged()==arrived,"交锋样本未区分途中自卫与本段交战")
		var frame := _resolve_post(Mode.HOLD)
		_expect((help.request==Kind.RELIEF)!=arrived and frame.defenders==1,"把途中自卫算作到位，或向正在接防的入口重复派兵")

func _gap_access() -> void:
	_setup()
	plan.guard_lane = true
	_contact(0.,-7.,2,2)
	_contact(0.,7.,2,2)
	var column := _group(1-side,3.,0.,3)
	for b in column.members: b.man.velocity.x = -dir*b.pace
	var wall := _group(1-side,-7.,0.,2)
	help = _group(side,-10.,0.,3,true)
	_observe()
	column.nerve.sense(column,1.,{},.25)
	var frame := _frame(NOW)
	_expect(not frame._gap(),"接防通路受阻仍派队填缺口")
	_fall(wall)
	var bid := frame._gap()
	_expect(bid and bid.helper==help and bid.lead==_number(column),"漏掉可达的缺口拦截")

func _rotation_access() -> void:
	_setup()
	lead = _contact(0.,0.,3,2)
	lead.strength = 20
	lead.nerve.front_time = 5.
	help = _group(side,-7.,0.,3,true,true)
	var wall := _group(1-side,-5.,0.,1)
	_observe()
	_expect(not Rotation.propose(command.sections,side,plan,NOW,1.,0),"两侧入口都被截断时仍调换防队")
	for sign_z: float in [-1.,1.]:
		for b in wall.members: b.p.y += sign_z*3.
		_observe()
		var entry := Rotation.propose(command.sections,side,plan,NOW,1.,0)
		_expect(entry and entry.helper==help and entry.entry_side==-sign_z,"只封住一侧时没有改走另一侧交接")
		for b in wall.members: b.p.y -= sign_z*3.
	var other := _group(side,-7.,5.,3,true,true)
	_observe()
	var bid := Rotation.propose(command.sections,side,plan,NOW,1.,0)
	_expect(bid and bid.helper==other and bid.enemy==_number(enemy),"交班未绕开挡路敌阵选用另一支预备队")
	_fall(wall)
	bid = Rotation.propose(command.sections,side,plan,NOW,1.,0)
	_expect(bid and bid.helper==help,"敌阵撤离后仍无法选用最近的轮换队")
	_expect(help.standby and other.standby and lead.nerve.escort<0,"比较交班路径时提前占用分队")

func _rear_access() -> void:
	_setup()
	lead = _group(side,4.,0.,3)
	help = _group(side,-5.,0.,3,true)
	var other := _group(side,-4.,4.5,3,true)
	var wall := _group(1-side,-4.,-1.,1)
	_observe()
	var attack := command.attacks[side]
	attack.company = lead
	lead.thrust = Vector2.ZERO
	var pool: Array[Sector] = [help]
	_expect(not attack.propose(command.sections,pool,1.),"通向后跟点的路被敌军截住时仍派兵")
	pool.append(other)
	_expect(attack.propose(command.sections,pool,1.)==other,"未在估价前排除被挡住的后跟候选")
	_fall(wall)
	_expect(attack.propose(command.sections,pool,1.)==help,"后路恢复后仍无法选用最近的帮手")
	_expect(not attack.support and not help.thrust.is_finite(),"评估后跟人选时提前绑定先锋")
