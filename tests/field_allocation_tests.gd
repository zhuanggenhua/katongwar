extends "res://tests/field_reserves_tests.gd"
## 两军镜像使用同一批接战脚点。只设置上一拍已承担的职责和当前威胁，其余由正式调度决定。
const Allocation := Command.Director.Allocation
const Front := Command.Director.Report
const SHOULDER := 5.25
enum Post { REAR, FOLLOWER, COVER }

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*side
		for sign_z: float in [-1.,1.]:
			_open_shoulder(sign_z)
			_switch_breach(sign_z)
		for role: int in Post.values(): _existing_post(role)
	_clear()
	print("field_allocation ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _observe() -> Array:
	var ranks := [[],[]]
	for b in soldiers: ranks[b.team].append(b)
	for s in command.sections: s.observe(ranks[1-s.team],1.,command.doctrine.screen_depth)
	command.directors[side].front.read(ranks[side],ranks[1-side],dir,1.,command.sections,side)
	return ranks

func _frame(now: float, breach := Vector2.INF) -> Allocation:
	var d := command.directors[side]
	var frame := Allocation.new(side,d.front,plan,command.sections,now,true,command.doctrine.minimum_column)
	frame.emergency = breach
	frame.reserve_posts(command.attacks[side])
	for s in command.sections:
		if s.team!=side: continue
		if s.request>=0: frame.register(s)
		elif Pool.available(s,now): frame.available.append(s)
	return frame

func _assign(s: Sector, kind: int, at: Vector2) -> void:
	s.revision += 1
	s.request = kind
	s.target = at
	s.ordered_at = NOW
	s.expiry = NOW+plan.commitment

# 第一队已在中路。只有一侧有敌时，剩下的一个名额在两肩都应当可用。
func _open_shoulder(sign_z: float) -> void:
	_setup()
	plan.support_push = false
	lead = _contact(0.,0.,4,2)
	help = _group(side,-5.,0.,3,true)
	var at := Vector2(0.,sign_z*SHOULDER)
	_group(1-side,1.,at.y,1)
	_observe()
	var d := command.directors[side]
	_assign(lead,Kind.MASS,Vector2.ZERO)
	var frame := _frame(NOW)
	_expect(d.front.local_need(at,false)>0. and d.front.local_need(-at,false)==0.,"接战样本未隔离单侧需求")
	frame.resolve(Mode.ATTACK,2,Vector2.INF,false,null,d.march,d.other_wing)
	_expect(help.request==Kind.MASS and help.target.is_equal_approx(at),"中路在途后未增援有敌的一肩 %s"%at)
	_expect(frame.attackers==2 and frame.awarded.size()==1,"双肩候选被误当作额外的出兵名额")

# 每次重建候选名单，只从真实在途职责恢复占位。释放后同一入口须能重新使用。
func _existing_post(role: int) -> void:
	_setup()
	plan.support_push = false
	var post := Vector2(dir*3.,Front.SPAN)
	lead = _contact(3.,post.y,3,3)
	var holder := _group(side,0.,post.y,2,true)
	help = _group(side,-3.,post.y,3,true)
	_observe()
	var d := command.directors[side]
	var attack := command.attacks[side]
	var key := str(Post.keys()[role])
	match role:
		Post.REAR:
			holder.assigned = _number(enemy)
			holder.role = Command.Reserve.Role.REAR
			holder.movement_goal = post
		Post.FOLLOWER:
			lead.thrust = post
			attack.company = lead
			attack.commit(holder)
		Post.COVER:
			holder.nerve.covering = _number(lead)
			lead.nerve.escort = _number(holder)
			holder.nerve.intercept = post
	var emergency := Vector2.INF if role==Post.FOLLOWER else post
	var mode := Mode.ATTACK if role==Post.FOLLOWER else Mode.REPAIR
	var band := d.front.band(post.y)
	var frame := _frame(NOW+.5,emergency)
	_expect(frame.available.size()==1 and frame.available.has(help),"%s 持有人或接应者调度资格错误"%key)
	_expect(frame.occupied.has(post),"%s 未登记真实入口"%key)
	frame.resolve(mode,band,emergency,false,attack,d.march,d.other_wing)
	_expect(help.request<0 and frame.awarded.is_empty(),"%s 下一拍仍往同一入口或无敌的两肩派队"%key)
	match role:
		Post.REAR:
			holder.assigned = -1
			holder.role = -1
		Post.FOLLOWER: attack.cancel(lead)
		Post.COVER:
			holder.nerve.release_cover()
			lead.nerve.escort = -1
	_hold(holder)
	frame = _frame(NOW+1.,emergency)
	frame.resolve(mode,band,emergency,false,attack,d.march,d.other_wing)
	var expected := Kind.MASS if role==Post.FOLLOWER else Kind.RELIEF
	_expect(help.request==expected and help.target.distance_to(post)<2.,"%s 释放后未恢复原位调度"%key)

# 两个真实接战段之间没有安全帧。近处未接战的突击队可改派，远处已接防的三队保留原令。
func _switch_breach(sign_z: float) -> void:
	_setup()
	var first := Vector2(0.,2.*Front.SPAN*sign_z)
	var next := -first
	_contact(0.,first.y,3,3)
	_contact(0.,next.y,3,3)
	var guards: Array[Sector] = []
	for offset: float in [-SHOULDER,0.,SHOULDER]:
		var at := first+Vector2.DOWN*offset
		if offset!=0.: _group(1-side,1.,at.y,4)
		guards.append(_group(side,-5.,at.y,3,true))
	help = _group(side,-6.,next.y,3,true)
	_assign(help,Kind.MASS,next+Vector2(dir*4.,0.))
	var ranks := _observe()
	var d := command.directors[side]
	d.think(plan,NOW,ranks[side],ranks[1-side],command.sections,first,true,command.doctrine.minimum_column)
	_expect(d.mode==Mode.REPAIR and guards.all(func(s: Sector)->bool: return s.request==Kind.RELIEF),"首个突破未覆盖实际受压的三个位置，战术 %s 分配 %s"%[d.title,d.allocations])
	_expect(help.request==Kind.MASS and help.revision==1,"首次应急误召远端突击队")
	d.think(plan,NOW+.25,ranks[side],ranks[1-side],command.sections,next,true,command.doctrine.minimum_column)
	_expect(help.request==Kind.RELIEF and help.target.distance_to(next)<2. and help.revision==2,"连续突破换段未召回近处突击队接防")
	_expect(guards.all(func(s: Sector)->bool: return s.request==Kind.RELIEF and s.revision==1),"连续突破换段干扰远处仍然有效的接防令")
