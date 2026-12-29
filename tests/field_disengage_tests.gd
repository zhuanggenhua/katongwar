extends "res://tests/field_continuation_tests.gd"
## 旧敌退让、断后、重返战线及第二次换敌。双向、两翼使用同一套物理接触。
const Space := preload("res://scripts/field_line/weapon_space.gd")

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		for z: float in [-1.,1.]:
			_release_files(z)
			_rearguard(z)
			_advance(z)
			_weapons(z)
	_clear()
	print("field_disengage ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _release_files(z: float) -> void:
	var front := _depart(z)
	var first := command.sections[lead.flank_mark]
	var director := command.directors[side]
	director.front = front
	for i in 5:
		_tie(i,first,z)
		first.members[i].yielding = true
	_expect(March.track(lead,command.sections,front,NOW+.75),"撤走的旧敌仍锁住变更目标的军令")
	var one := lead.members[0]
	var guard := lead.members[1]
	first.members[1].yielding = false
	lead.members[2].man.swing = .1
	Command.Motion.execute(lead,director,NOW+.75)
	_expect(one.contact and one.screening and one.seat.is_finite(),"转向时改写了物理接触或未给出新阵位")
	_expect(not guard.screening and not lead.members[2].screening,"拉走被挡士兵或打断未完成的挥击")
	_expect(one.preferred_company==_number(enemy) and one.leaving_contact(one.foe),"阵位与接敌目标没有同步转向")
	var second := _number(enemy)
	lead.mission.leave_mark(second)
	lead.mission.leave_mark(second)
	_expect(lead.mission.departed.size()==2 and lead.mission.departed.has(_number(first)),"第二次换敌遗忘第一支撤退队或重复登记")
	one.begin_order()
	_hold(lead)
	_expect(one.release_companies.is_empty() and one.preferred_company<0,"手动接管后士兵仍忽略旧敌")

func _rearguard(z: float) -> void:
	var front := _depart(z)
	var first := command.sections[lead.flank_mark]
	_expect(March.track(lead,command.sections,front,NOW+.75),"未成功切换至邻敌")
	for i in 4: _tie(i,first,z)
	lead.mission.observe(lead,NOW+1.,1.,command.sections)
	_expect(lead.mission.owns(Kind.WHEEL,1),"少数士兵受旧队断后牵制拖回整个主群")
	for i in range(4,8): _tie(i,first,z)
	lead.mission.observe(lead,NOW+1.25,1.,command.sections)
	_expect(lead.mission.local_control() and lead.mission.owns(Kind.WHEEL,lead.revision),"主群仍被格挡却继续绕行")
	front = _depart(z)
	first = command.sections[lead.flank_mark]
	March.track(lead,command.sections,front,NOW+.75)
	first.nerve.phase = Sector.Resolve.Phase.LINE
	for i in 4: _tie(i,first,z)
	lead.mission.observe(lead,NOW+1.,1.,command.sections)
	_expect(lead.mission.local_control() and lead.mission.owns(Kind.WHEEL,lead.revision),"原敌重整后仍被当成退兵")

func _advance(z: float) -> void:
	var front := _depart(z)
	for b in enemy.members:
		if b.contact: b.foe.p = b.p-Vector2(dir,z)
	var pin := March.ContactFront.new()
	pin.read(enemy,command.sections,_number(lead))
	var point := pin.shoulder(z,front.dir,front.width)
	var edge := enemy.members[4 if z>0. else 0]
	_expect((point-edge.p).is_equal_approx(Vector2(dir,z).normalized()),"转攻目标不在正面友军对侧")
	var director := command.directors[side]
	director.front = front
	lead.request = -1
	lead.revision += 1
	lead.request = Kind.MASS
	lead.action = Kind.MASS
	lead.mission.purpose = Purpose.FOLLOW
	lead.target = lead.centre+Vector2(dir*3.,0.)
	lead.mission.supported_edge = lead.target+Vector2(0.,z)
	var old := lead.target
	Command.Motion.execute(lead,director,NOW+1.)
	_expect(lead.formation.forward.y*z>0. and lead.target==old,"接应未朝邻阵转向或擅改位置")
	lead.mission.finish("结束")
	_expect(not lead.mission.supported_edge.is_finite() and lead.mission.departed.is_empty(),"新令继承旧令的交战位置或脱离许可")

func _weapons(z: float) -> void:
	_depart(z)
	var b := lead.members[2]
	var prior := b.foe as Field.Foot
	var other := enemy.members[0]
	var space := Space.new()
	prior.yielding = true
	b.guard_axis = Vector2(0.,-z)
	b.opposition = PackedInt32Array([prior.id])
	b.release_companies = lead.mission.departed
	_expect(space.select(b,soldiers,1.)<0,"行经撤退者再次主动起手")
	prior.man.swing = .1
	prior.man.focus = b.id
	_expect(space.select(b,soldiers,1.)==prior.id,"遭遇旧敌反击不能自卫")
	prior.man.released = true
	other.p = prior.p+Vector2(.4*dir,0.)
	b.opposition.append(other.id)
	_expect(space.select(b,soldiers,1.)==other.id,"退兵干扰了对新敌的出手")
