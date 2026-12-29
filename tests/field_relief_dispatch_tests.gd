extends "res://tests/field_allocation_tests.gd"
## 对称部署，用真实脚点改变阵段余缺。只对本次可调队发令，不改已有军令。

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_intact()
		_partial()
		_inbound()
		_staged()
		_shared_roster()
		_crossing()
		_triple()
		_cover_order()
	_clear()
	print("field_relief_dispatch ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _repair() -> Allocation:
	_observe()
	var d := command.directors[side]
	var frame := _frame(NOW)
	frame.front.pressure[2] = Pool.threshold(plan,Kind.RELIEF)+1.
	frame.resolve(Mode.REPAIR,2,Vector2.INF,false,null,d.march,d.other_wing)
	return frame

func _intact() -> void:
	_setup()
	_contact(0.,0.,3,3)
	for b in enemy.members: b.p.x -= .1*dir
	help = _group(side,-10.,0.,3,true)
	var frame := _repair()
	_expect(frame.front.local_need(Vector2.ZERO,true)==0.,"漏算同深度的友军后排")
	_expect(help.request<0,"阵段承压却没有实际缺额，仍往满员前排派兵")

func _partial() -> void:
	_setup()
	for z: float in [-SHOULDER,0.,SHOULDER]:
		_contact(0.,z,3,4)
		enemy.members.back().active = false
		_group(side,-11.,z,3,true)
	var frame := _repair()
	_expect(frame.defenders==1,"十二人缺额消耗多支十五人分队 %s"%[frame.awarded])

func _inbound() -> void:
	_setup()
	_contact(0.,0.,2,3)
	_contact(0.,SHOULDER,2,3)
	var sent := _group(side,-9.,0.,3,true)
	_assign(sent,Kind.RELIEF,Vector2(-dir*1.5,0.))
	sent.expiry = NOW+25.
	help = _group(side,-10.,SHOULDER,3,true)
	_repair()
	_expect(help.request<0,"在途可达队伍未计入已承诺兵力")
	sent.expiry = NOW+.1
	_repair()
	_expect(help.request==Kind.RELIEF and help.target.y>0.,"来不及补位的在途队封死邻段接防")
	_expect(sent.revision==1,"改派了上一轮已生效军令")

func _staged() -> void:
	_setup()
	_contact(0.,0.,2,3)
	_contact(0.,SHOULDER,2,3)
	# 两队都已在接战线后集结。读数时仍待命，首次军令生效后才有一队承担接防。
	_group(side,-3.,0.,3,true,true)
	_group(side,-3.,SHOULDER,3,true,true)
	for i in plan.keep: _group(side,-18.,28.+i*5.,2,true,true)
	var frame := _repair()
	_expect(frame.defenders==1,"同拍新投入的近处预备队没有抵扣缺额 %s"%[frame.awarded])
	_expect(Pool.count(side,command.sections,NOW)==plan.keep+1,"过度动员了已经到达阵后的梯队")

func _shared_roster() -> void:
	_setup()
	var waiting := _group(side,-3.,0.,2,true,true)
	var ranks := _observe()
	var roster := Front.deployed(command.sections)
	_assign(waiting,Kind.RELIEF,Vector2(-dir*1.5,0.))
	var f := Front.new()
	f.read(ranks[1-side],ranks[side],-dir,1.,command.sections,1-side,roster)
	_expect(f.cover_at(Vector2.ZERO).y==0,"后评估一方提前读到同拍新令")
	f.read(ranks[1-side],ranks[side],-dir,1.,command.sections,1-side)
	_expect(f.cover_at(Vector2.ZERO).y==10,"下一拍漏算已投入的梯队")

func _crossing() -> void:
	_setup()
	_contact(0.,0.,1,5)
	_contact(0.,-SHOULDER,1,5)
	var a := _group(side,-10.,-2.6,3,true)
	var b := _group(side,-10.,2.6,3,true)
	var frame := _repair()
	_expect(a.request==Kind.RELIEF and b.request==Kind.RELIEF and frame.awarded.size()==2,"两处真实缺额未派两队")
	_expect(a.target.y<b.target.y,"同轮新令路线交叉 %s"%[frame.awarded])
	_expect(a.revision==1 and b.revision==1,"调换新令入口多发了军令")

func _triple() -> void:
	_setup()
	var a := _group(side,-8.,-4.,3,true)
	var b := _group(side,-13.,0.,3,true)
	var c := _group(side,-15.,-12.,3,true)
	_observe()
	var f := command.directors[side].front
	var match_posts := Allocation.ReliefDispatch.new(f,Vector2.ZERO)
	var team: Array[Sector] = [a,b,c]
	var lanes := [0.,-SHOULDER,SHOULDER]
	for i in 3:
		var unit := team[i]
		_assign(unit,Kind.RELIEF,Vector2(-1.5*dir,lanes[i]))
		for z: float in lanes:
			var post := Vector2(-1.5*dir,z)
			match_posts.option(unit,post,Pool.arrival(unit,unit.mission.approach(post,dir,1.)),1.)
		match_posts.accept(unit,{})
	match_posts.pair(f,plan,NOW)
	_expect(c.target.y<a.target.y and a.target.y<b.target.y,"局部交换后产生了新的路线交叉")

func _cover_order() -> void:
	_setup()
	lead = _group(side,1.,0.,3)
	help = _group(side,-6.,0.,3,true)
	var cover := _group(side,-10.,4.,2)
	_observe()
	var d := command.directors[side]
	var attack := command.attacks[side]
	attack.company = lead
	lead.thrust = lead.centre-Vector2(dir,0.)
	attack.progress = NOW
	var anchor := attack.rear_anchor(1.)
	cover.nerve.covering = _number(lead)
	cover.nerve.intercept = anchor
	var frame := _frame(NOW)
	frame.resolve(Mode.HOLD,2,Vector2.INF,false,attack,d.march,d.other_wing)
	_expect(not attack.support,"已分配给撤退掩护的相同落点被重复使用")
	cover.nerve.intercept = anchor+Vector2(0.,3.7)
	frame = _frame(NOW)
	frame.resolve(Mode.HOLD,2,Vector2.INF,false,attack,d.march,d.other_wing)
	_expect(attack.support==help,"相邻入口的在途掩护队被当成已经到位的后跟")
	_expect(cover.nerve.covering==_number(lead) and frame.occupied.has(cover.nerve.intercept),"后跟破坏原掩护关系")
