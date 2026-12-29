extends "res://tests/field_handoff_tests.gd"
## 同一指挥拍内的失效、交班与结令顺序。两侧使用相同脚点，行动与复盘须给出相同结论。

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		_handoff_lost()
		_opening()
		_obsolete()
		_engaged_focus()
		_deadline()
		_termination()
		_spent_warning()
	_clear()
	print("field_order_boundary ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _handoff_lost() -> void:
	for cause in ["阵亡","离场","远离","溃退","奉命撤退","让开"]:
		if not _send(): return
		if cause=="溃退": enemy.nerve.phase = Phase.ROUT
		if cause=="奉命撤退":
			_expect(command.issue(_number(enemy),Command.Mode.WITHDRAW,-1,enemy.live_centre()+Vector2(dir*6.,0.)),"不能向对手下撤离令")
		if cause=="让开":
			for other in enemy.members: other.yielding = true
		for j in [1,2]:
			var b := help.members[j]
			b.p = Vector2(-dir,j-2.)
			b.contact = true
			b.foe = enemy.members[j]
			match cause:
				"阵亡": b.foe.man.hp = 0.
				"离场": b.foe.man.deployed = false
				"远离": b.foe.p.x += dir*10.
		help.centre = Vector2(-dir*2.,0.)
		_advance(NOW+.25)
		_expect(help.nerve.replacing and not lead.nerve.planned,"对手%s后仍将二人抵达记成交班"%cause)
		if cause in ["溃退","奉命撤退"]:
			_expect(help.members[2].preferred_company<0,"交班期间仍指定已经退出阵线的敌队")
		help.members[3].p = Vector2(-dir,1.)
		_advance(NOW+.5)
		_expect(lead.nerve.planned,"对手%s后三人覆盖岗位未能交班"%cause)

func _opening() -> void:
	_setup()
	lead = _group(side,0.,0.,2)
	enemy = _group(1-side,1.,0.,2)
	for i in 6:
		lead.members[i].contact = true
		lead.members[i].foe = enemy.members[i%5]
	command.step(soldiers,NOW)
	_expect(command._engaged and lead.engaged==6 and enemy.engaged==0,"单侧进入武器范围时双方未同时获准机动")

func _obsolete() -> void:
	_setup()
	lead = _contact(0.,0.,2,2)
	for i in 5:
		enemy.members[i].man.hp = 0.
	command.step(soldiers,NOW)
	_expect(lead.engaged==0 and not lead.fought and command._front[side].is_empty(),"已死对手残留在接敌、战线或参战记忆中")
	_expect(lead.members[0].foe==null,"旧敌仍被自由冲锋读取")

func _engaged_focus() -> void:
	for cause in ["阵亡","远离","已出手","目标也离开"]:
		_setup()
		lead = _contact(0.,0.,2,2)
		var foot := lead.members[1]
		var prior := enemy.members[1]
		var mark := enemy.members[2]
		foot.man.swing = .1
		foot.man.focus = mark.id
		foot.man.released = cause=="已出手"
		foot.near.append(mark)
		if cause=="阵亡": prior.man.hp = 0.
		else: prior.p.x += dir*12.
		if cause=="目标也离开": mark.p.x += dir*12.
		command.step(soldiers,NOW)
		if cause in ["阵亡","远离"]:
			_expect(foot.contact and foot.foe==mark and lead.engaged==5,"感知对象%s后丢失真实挥击接触"%cause)
		else:
			_expect(not foot.contact,"无有效挥击时仍记作接战 "+cause)
		foot.near.clear()

func _prepare_order(kind: int) -> void:
	_setup()
	lead = _group(side,0.,0.,3,true)
	enemy = _group(1-side,12.,0.,3)
	command.step(soldiers,NOW)
	lead.revision += 1
	lead.request = kind
	lead.mandate = 2.
	lead.target = lead.centre-Vector2(dir*.9,0.)
	lead.flank_mark = _number(enemy)
	lead.expiry = NOW+.25

func _deadline() -> void:
	for kind in [Kind.RELIEF, Kind.MASS, Kind.WHEEL]:
		for phase in [Sector.Order.Phase.MOVE,Sector.Order.Phase.LOCAL,Sector.Order.Phase.CONTACT]:
			_prepare_order(kind)
			lead.mission.phase = phase
			command.step(soldiers,NOW+.25)
			_expect(lead.request<0 and lead.mission.outcome=="超时" and not lead.arrived,"任务 %d 阶段 %d 截止拍仍行动或记到位"%[kind,phase])
	_prepare_order(Kind.RELIEF)
	lead.expiry = NOW+.251
	command.step(soldiers,NOW+.25)
	_expect(lead.mission.outcome=="到位","未到期限却提前撤令")
	_prepare_order(Kind.MASS)
	_hold(lead)
	command.step(soldiers,NOW+.25)
	_expect(lead.controlled() and lead.mission.mode==Command.Mode.HOLD,"旧令期限误撤玩家新令")

func _termination() -> void:
	for removed in [true,false]:
		_prepare_order(Kind.MASS)
		lead.target = Vector2(11.*dir,0.)
		lead.expiry = NOW+10.
		command.step(soldiers,NOW+.25)
		_expect(lead.action==Kind.MASS,"待验证任务尚未执行")
		if removed:
			for b in lead.members: b.man.hp = 0.
		else:
			lead.nerve.morale = 0.
			enemy.members[0].p = lead.members[0].p+Vector2(dir,0.)
			lead.members[0].contact = true
			lead.members[0].foe = enemy.members[0]
		command.step(soldiers,NOW+.5)
		var why := "已阵亡" if removed else "溃退"
		_expect(lead.request<0 and lead.mission.reason==why and lead.decision==why,"军令未保留%s的原因，收到 %s / %s"%[why,lead.mission.reason,lead.decision])

# 已经因超时撤销的拦截，停在原地不能重新抢占一次完整锁期。再次离开并进入后仍要响应。
func _spent_warning() -> void:
	_setup()
	plan.penetrate = false
	command.doctrine.plans[1-side].penetrate = false
	var shoulder := _contact(0.,-6.,2,2)
	_contact(0.,6.,2,2)
	var column := _group(1-side,-4.,0.,2,true)
	column.column = true
	_group(side,-12.,0.,3,true,true)
	command.step(soldiers,NOW)
	_expect(command.threats.size()==1,"初次进入未触发拦截")
	var ticks := int(command.doctrine.pursuit*4.)+3
	for j in range(1,ticks+1): command.step(soldiers,NOW+.25*j)
	_expect(command.threats.is_empty(),"撤销拦截后未产生新突破就连续重开")
	for b in shoulder.members: b.contact = false
	command.step(soldiers,NOW+.25*(ticks+1))
	for b in shoulder.members: b.contact = true
	command.step(soldiers,NOW+.25*(ticks+2))
	_expect(command.threats.is_empty(),"两肩短暂失去接触后静止纵队重新占用锁期")
	for b in column.members: b.p.x += dir*20.
	command.step(soldiers,NOW+.25*(ticks+3))
	for b in column.members: b.p.x -= dir*20.
	command.step(soldiers,NOW+.25*(ticks+4))
	_expect(command.threats.size()==1,"撤出后再次突破未响应")
