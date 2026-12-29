extends "res://tests/field_flank_contract_tests.gd"
## 在军团扫描前独立检验抽身与路线，不请求、续签或终止任何军令。
const Access := preload("res://scripts/field_line/maneuver_access.gd")

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*team
		_leave_contact()
		_line_limits()
		for z: float in [-1.,1.]:
			_passage(z)
			_bend(z)
			_scattered(z)
	_clear()
	print("field_maneuver_access ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _leave_contact() -> void:
	_setup()
	lead = _contact(1.,0.,3,3)
	var other := _group(1-side,1.,4.,2)
	_front()
	var mark := _number(enemy)
	_expect(not Access.can_leave(lead,command.sections),"无目标时忽略近战牵制")
	_expect(Access.can_leave(lead,command.sections,mark),"与指定队交锋被当成旁敌阻拦")
	var foot := lead.members[4]
	var guard := other.members[0]
	foot.near.append(guard)
	_expect(Access.can_leave(lead,command.sections,mark),"只有侧面邻兵却误判受袭")
	guard.man.swing = 0.
	guard.man.focus = foot.id
	_expect(not Access.can_leave(lead,command.sections,mark),"挥向原目标时漏掉旁敌已经锁定的近身攻击")
	guard.man.released = true
	_expect(Access.can_leave(lead,command.sections,mark),"已结算的旁敌攻击仍然锁队")
	guard.man.swing = -1.
	guard.man.released = false
	foot.near.clear()
	foot.foe = guard
	_expect(not Access.can_leave(lead,command.sections,mark),"指向原目标时忽略旁敌")
	guard.yielding = true
	_expect(Access.can_leave(lead,command.sections,mark),"正在退让的旁敌妨碍改令")
	guard.man.swing = 0.
	guard.man.focus = foot.id
	_expect(not Access.can_leave(lead,command.sections,mark),"尚在出手的旁敌被当成完全退让")
	guard.man.swing = -1.
	guard.yielding = false
	guard.p.x += 20.*dir
	_front()
	_expect(Access.can_leave(lead,command.sections,mark),"敌方散兵牵制整队")
	guard.p.x -= 20.*dir
	foot.p.x -= 20.*dir
	_front()
	_expect(Access.can_leave(lead,command.sections,mark),"本队掉队者牵制整队")
	foot.p.x += 20.*dir
	_front()
	_fall(other)
	_expect(Access.can_leave(lead,command.sections,mark),"撤退分队被当成在列旁敌")
	_expect(lead.revision==0 and lead.request<0 and foot.foe==guard,"抽身查询改写了军令或近身对象")

func _passage(z: float) -> void:
	_setup()
	lead = _group(side,1.,0.,3,true)
	_group(side,4.,0.,3)
	enemy = _group(1-side,6.,0.,3)
	_front()
	var goal := Vector2(14.*dir,0.)
	var route := PackedVector2Array([goal])
	_expect(not Access.clear_path(lead,command.sections,route,1.),"贯穿在列敌队的路线未被挡住")
	_expect(Access.clear_path(lead,command.sections,route,1.,_number(enemy)),"攻击目标或友军误阻挡")
	_expect(Access.clear_path(lead,command.sections,PackedVector2Array([enemy.centre,enemy.centre]),1.),"无目标编号的接防点无法接近")
	_expect(not Access.clear_path(lead,command.sections,PackedVector2Array([enemy.centre,goal]),1.),"把途中拐点当成可接战的终点")
	for foot in enemy.members: foot.p.y += 3.5*z
	_front()
	_expect(Access.clear_path(lead,command.sections,route,1.),"仅擦过路边一两列却被拒绝")
	for foot in enemy.members: foot.p.y -= 2.*z
	_front()
	_expect(not Access.clear_path(lead,command.sections,route,1.),"剩余净宽不够仍调队穿越")
	_fall(enemy)
	_expect(Access.clear_path(lead,command.sections,route,1.),"已撤离的队伍仍按整排封路")

func _line_limits() -> void:
	_setup()
	lead = _group(side,1.,0.,3,true)
	enemy = _group(1-side,6.,0.,3)
	_front()
	var edge := Vector2((6.+lead.formation.depth*.5+1.)*dir,0.)
	var route := PackedVector2Array([edge])
	_expect(Access.clear_path(lead,command.sections,route,1.),"恰好能接敌的前沿被误判为穿越敌阵")
	route[0].x += dir
	_expect(not Access.clear_path(lead,command.sections,route,1.),"越过可接战前沿后未拦截")
	for b in enemy.members: b.active = false
	enemy.members[2].active = true
	enemy.members[7].active = true
	route[0].x += 2.*dir
	_expect(Access.clear_path(lead,command.sections,route,1.),"纵列首尾相接的两名散兵构成一道假横阵")
	enemy.members[1].active = true
	_expect(not Access.clear_path(lead,command.sections,route,1.),"横向相邻的两名在列敌人未阻拦")
	for b in enemy.members: b.active = true
	for b in soldiers: b.p *= .5
	route[0] *= .5
	_front()
	_expect(not Access.clear_path(lead,command.sections,route,.5),"缩放肩距与脚点后丢失封堵")
	_expect(not Access.clear_path(lead,command.sections,PackedVector2Array([Vector2.INF]),1.),"接受了无效目的地")

func _bend(z: float) -> void:
	_setup()
	lead = _group(side,1.,0.,3,true)
	enemy = _group(1-side,6.,7.*z,3)
	_front()
	var goal := Vector2(14.*dir,7.*z)
	var bend := PackedVector2Array([Vector2.ZERO,Vector2(0.,7.*z),goal])
	_expect(not Access.clear_path(lead,command.sections,bend,1.),"遗漏折线第二段的阻挡")
	var detour := PackedVector2Array([Vector2(14.*dir,0.),goal])
	_expect(Access.clear_path(lead,command.sections,detour,1.),"明明绕开敌人却按直线穿越判断")
	_group(1-side,0.,3.*z,2)
	_front()
	_expect(not Access.clear_path(lead,command.sections,bend,1.,_number(enemy)),"指定第二段目标后漏查第一段")

func _scattered(z: float) -> void:
	_setup()
	lead = _group(side,1.,0.,3,true)
	enemy = _group(1-side,6.,0.,3)
	_front()
	var route := PackedVector2Array([Vector2(14.*dir,0.)])
	for foot in enemy.members: foot.yielding = true
	enemy.members[2].yielding = false
	_expect(Access.clear_path(lead,command.sections,route,1.),"一名断后兵阻断整条通路")
	enemy.members[12].yielding = false
	_expect(Access.clear_path(lead,command.sections,route,1.),"不同纵深的散兵拼出虚假战线")
	for i in 5: enemy.members[i].yielding = false
	_expect(not Access.clear_path(lead,command.sections,route,1.),"真实断后排未阻挡")
	for i in range(5,enemy.members.size()): enemy.members[i].p.y += 12.*z
	_front()
	_expect(Access.clear_path(lead,command.sections,route,1.),"已脱离敌方主体的脚点错误阻挡")
