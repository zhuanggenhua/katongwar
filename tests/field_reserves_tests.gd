extends "res://tests/field_coordination_tests.gd"
## 两方使用相同的接战样本。改变威胁、留守量或在途位置，不指定战果。
const Pool := Command.Director.Pool
const Mode := Command.Director.Mode

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_compete(true)
		_compete(false)
		_positions()
		_follow_through()
		_replenish()
	_clear()
	print("field_reserves ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

# 让分队先完成一拍观测，随后为同一批待命队同时制造两个合格请求。
func _candidates() -> Array[Sector]:
	_push()
	command.step(soldiers,NOW)
	var d := command.directors[side]
	d.mode = Mode.ATTACK
	d.lane = d.front.band(lead.centre.y)
	d.front.danger = d.lane
	var pool: Array[Sector] = []
	for s in command.sections:
		if s.team!=side or not s.standby: continue
		s.request = -1
		if Pool.available(s,NOW): pool.append(s)
	_expect(pool.size()==plan.keep+1,"可调余额应恰好一支")
	return pool

func _compete(defend: bool) -> void:
	var pool := _candidates()
	var d := command.directors[side]
	# 同时提供真实的侧肩缺额和原有的前突先锋，两种偏好共用同一份脚点。
	var open := Vector2(4.*dir,-d.front.POST_SPAN)
	_group(1-side,4.,open.y,2)
	var ranks := [[],[]]
	for b in soldiers: ranks[b.team].append(b)
	d.front.read(ranks[side],ranks[1-side],dir,1.,command.sections,side)
	d.front.danger = d.lane
	_expect(d.front.local_need(open,true)>0.,"竞争测试中缺少需要接防的空位")
	d.front.pressure[d.lane] = 12. if defend else maxf(1.,Pool.threshold(plan,Kind.RELIEF))
	d.front.advantage[d.lane] = Pool.threshold(plan,Kind.MASS)+.5 if defend else 12.
	var occupied: Array[Vector2] = []
	var frame := Command.Director.Allocation.new(side,d.front,plan,command.sections,NOW,true,command.doctrine.minimum_column)
	frame.available = pool
	frame.occupied = occupied
	frame.resolve(d.mode,d.lane,Vector2.INF,false,null,d.march,d.other_wing)
	_expect(occupied.size()==1 and Pool.count(side,command.sections,NOW)==plan.keep,"争用一支队时透支或没有投入")
	if defend:
		_expect(help.request==Kind.RELIEF,"接防请求更急仍追随先锋")
	else:
		_expect(help.request==Kind.MASS and help.mission.purpose==Purpose.FOLLOW,"优势明显时未接应先锋")
	_expect(not Pool.available(help,NOW),"在途队重复列为可调")

func _positions() -> void:
	var pool := _candidates()
	var d := command.directors[side]
	plan.support_push = false
	var centre := d.front.point(d.lane)
	var occupied: Array[Vector2] = [centre+Vector2.UP*5.25]
	var frame := Command.Director.Allocation.new(side,d.front,plan,command.sections,NOW,true,command.doctrine.minimum_column)
	frame.available = pool
	frame.occupied = occupied
	frame.attackers = 1
	frame.resolve(d.mode,d.lane,Vector2.INF,false,null,d.march,d.other_wing)
	_expect(occupied.size()==2 and occupied.back()==centre,"侧路在途时重复派队或遗漏中路")
	d.front.loss = .6
	_expect(Pool.floor_size(plan,d.front)==0,"大幅减员后仍扣留末队")

func _follow_through() -> void:
	var pool := _candidates()
	var attack := command.attacks[side]
	attack.company = lead
	lead.thrust = lead.centre
	attack.progress = NOW
	var d := command.directors[side]
	var frame := Command.Director.Allocation.new(side,d.front,plan,command.sections,NOW,true,command.doctrine.minimum_column)
	frame.available = pool
	frame.available.erase(help)
	frame.resolve(Mode.HOLD,d.lane,Vector2.INF,false,attack,d.march,d.other_wing)
	_expect(not attack.support,"抽走了留守的最后一队去跟进")
	frame.available.append(help)
	plan.support_push = false
	plan.weights[Mode.REPAIR] = 0.
	frame.resolve(Mode.HOLD,d.lane,Vector2.INF,false,attack,d.march,d.other_wing)
	_expect(attack.support==help and not help.standby and not Pool.available(help,NOW),"后跟队未能使用多余兵力或仍属待命")
	_expect(Pool.count(side,command.sections,NOW)==plan.keep,"后跟任务透支了留守兵力")

func _replenish() -> void:
	_push(0)
	var waiting := _group(side,-5.,4.,3,true)
	var held := _group(side,-5.,-4.,3,true)
	_hold(held)
	command.step(soldiers,NOW)
	var d := command.directors[side]
	_expect(held.controlled() and not Pool.available(held,NOW),"接管后仍进入预备队")
	_expect(waiting.standby or waiting.mission.purpose==Purpose.FOLLOW,"完整且脱离接战的后队未能补充")
	waiting.nerve.escort = _number(lead)
	_expect(not Pool.available(waiting,NOW),"有掩护关系的队伍重复调用")
	waiting.nerve.escort = -1
	_fall(waiting)
	_expect(not Pool.available(waiting,NOW),"正在退却的队伍重复调用")
	plan.support_push = false
	_expect(Pool.target_size(plan,d.front)==plan.keep,"关闭接应仍额外扣留队伍")
