extends "res://tests/field_coordination_tests.gd"
## 单独验证观测口径。指定命令与脚点，不让军团重新选敌。
const Observer := preload("res://tests/field_observer.gd")

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*side
		_retarget()
		_late_contact()
		_local_control()
	_clear()
	print("field_observer ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _sample(obs: Observer, b: Observer.Battle, step: int) -> void:
	command._time = NOW+step*.25
	b.tick_count = step*15+1
	obs.sample(b)

func _retarget() -> void:
	_setup()
	lead = _contact(0.,12.,1,1)
	var next: Sector = _group(1-side,1.,12.,1)
	var obs: Observer = Observer.new()
	var b: Observer.Battle = Observer.Battle.new()
	b.command = command
	b.pitch = 1.
	lead.revision = 1
	lead.request = Kind.WHEEL
	lead.action = Kind.WHEEL
	lead.mission.purpose = Purpose.OTHER_WING
	lead.flank_mark = _number(enemy)
	for foot: Field.Foot in enemy.members: foot.sensed_axis = Vector2.UP
	for foot: Field.Foot in next.members: foot.sensed_axis = Vector2.UP
	# 整令已有一次成功侧触，下一拍改派，所有人仍在打旧目标。
	lead.mission.peak = 5
	lead.mission.side_peak = 5
	_sample(obs,b,0)
	_sample(obs,b,1)
	lead.flank_mark = _number(next)
	_sample(obs,b,2)
	var route: Dictionary = obs.wheels.values()[0]
	var e: Dictionary = obs.events.values()[0]
	_expect(route.target==_number(enemy) and e.target==route.target and e.current_target==_number(next),"丢失原始或改派目标")
	_expect(e.specific==0 and e.legacy_specific==5,"旧敌接触记到新敌或旧口径丢失")
	_expect(route.flank==5 and route.segments.back().physical==0 and route.segments.back().samples==0,"新目标继承了旧令成功")
	for i: int in 2: lead.members[i].foe = next.members[i]
	_sample(obs,b,3)
	_expect(e.specific==2 and route.segments.back().physical==2 and route.segments.back().side_seconds==0.,"新敌接触混入旧敌或继承侧触时长")
	_sample(obs,b,4)
	lead.members[0].contact = false
	_sample(obs,b,5)
	lead.members[0].contact = true
	_sample(obs,b,6)
	_expect(route.segments.back().samples==3 and route.segments.back().side_seconds==.25,"非连续侧触累计为持续压制")
	# 重新指向首敌，不能重新使用首段成绩。
	lead.flank_mark = _number(enemy)
	for foot: Field.Foot in lead.members: foot.foe = next.members[0]
	_sample(obs,b,7)
	_expect(route.segments.size()==3 and route.marks.size()==3 and route.segments[0].specific==5 and route.segments[1].specific==2,"改派覆盖了前段")
	_expect(e.specific==0 and route.segments.back().physical==0 and obs.events.size()==1,"换回首敌沿用了旧峰值或重复计算军令")
	lead.revision += 1
	lead.request = Kind.WHEEL
	lead.flank_mark = _number(next)
	_sample(obs,b,8)
	_expect(obs.wheels.size()==2 and obs.events.size()==1 and route.closed==NOW+2.,"新军令与旧令混记，或普通侧击多算成对翼军令")

# 7356 mirror 和 delay 的两种相反情况。首段均未接敌，改派后分别接到新敌、旧敌。
func _late_contact() -> void:
	_setup()
	lead = _contact(0.,12.,1,1)
	var next: Sector = _group(1-side,1.,12.,1)
	var obs: Observer = Observer.new()
	var b: Observer.Battle = Observer.Battle.new()
	b.command = command
	b.pitch = 1.
	lead.request = Kind.WHEEL
	lead.action = Kind.WHEEL
	lead.mission.purpose = Purpose.OTHER_WING
	lead.flank_mark = _number(enemy)
	for foot: Field.Foot in lead.members: foot.contact = false
	_sample(obs,b,0)
	lead.flank_mark = _number(next)
	for i: int in 2:
		lead.members[i].contact = true
		lead.members[i].foe = next.members[i]
	_sample(obs,b,1)
	var e: Dictionary = obs.events.values()[0]
	_expect(e.specific==2 and e.legacy_specific==0,"改派后首次接触新敌仍按首敌计数")
	lead.flank_mark = _number(_group(1-side,2.,12.,1))
	for i: int in 2: lead.members[i].foe = enemy.members[i]
	_sample(obs,b,2)
	_expect(e.specific==0 and e.legacy_specific==2,"改派后才触到旧敌，误记为当前目标")

func _watch(obs: Observer, b: Observer.Battle, step: int) -> void:
	_sample(obs,b,step)
	Observer.ContactAudit.sample(b,obs.active_wheels())

func _local_control() -> void:
	_setup()
	lead = _contact(0.,12.,1,1)
	var goal := _group(1-side,3.,12.,1)
	var obs := Observer.new()
	var b := Observer.Battle.new()
	b.command = command
	b.pitch = 1.
	lead.revision = 1
	lead.request = Kind.WHEEL
	lead.action = Kind.WHEEL
	lead.expiry = NOW+10.
	lead.flank_mark = _number(goal)
	var m := lead.mission
	_watch(obs,b,0)
	var route: Dictionary = obs.wheels.values()[0]
	var first: Dictionary = route.segments.back().control
	m.phase = m.Phase.LOCAL
	m.interceptor_id = _number(enemy)
	_watch(obs,b,1)
	_watch(obs,b,2)
	_expect(first.takes==1 and first.local and first.events.size()==1,"连续近战拍误算多次接管")
	var entry: Dictionary = first.events[0]
	_expect(entry.time==NOW+.25 and entry.target_line and entry.interceptor==_number(enemy) and entry.opponents.get(_number(enemy))==5,"主拦截队、实际交手队或在列状态丢失")
	m.interceptor_id = -1
	_watch(obs,b,3)
	m.phase = m.Phase.MOVE
	_watch(obs,b,4)
	_expect(first.resumes==1 and first.events[1].kind=="change" and first.events.back().kind=="resume" and first.events.back().time==NOW+1.,"更换主拦截队或归还原令计数错误")
	_expect(first.revision_unchanged and first.expiry_unchanged and route.launch_expiry==NOW+10.,"归还原令的版本或期限记错")
	m.phase = m.Phase.LOCAL
	_watch(obs,b,5)
	_fall(goal)
	m.phase = m.Phase.REVIEW
	_watch(obs,b,6)
	_expect(first.resumes==1 and first.events.back().kind=="release" and not first.events.back().target_line,"目标退出后的复核计作恢复")
	goal.nerve.phase = goal.Resolve.Phase.LINE
	m.phase = m.Phase.LOCAL
	_watch(obs,b,7)
	lead.flank_mark = _number(enemy)
	m.phase = m.Phase.MOVE
	_watch(obs,b,8)
	var second: Dictionary = route.segments.back().control
	_expect(first.events.back().kind=="retarget" and first.resumes==1 and second.resumes==0 and second.takes==0,"同令换敌算成恢复")
	m.phase = m.Phase.LOCAL
	lead.expiry += 1.
	_watch(obs,b,9)
	lead.expiry = route.launch_expiry
	_watch(obs,b,10)
	_expect(not second.expiry_unchanged,"临时改过的期限被漏报")
	lead.request = -1
	lead.revision += 1
	lead.request = Kind.WHEEL
	lead.expiry += 3.
	_watch(obs,b,11)
	var closed: Dictionary = second.events.back()
	var new_route: Dictionary = obs.wheels.values()[1]
	_expect(not second.local and second.resumes==0 and closed.kind=="close" and closed.revision==1 and closed.expiry==NOW+10.,"同拍撤销重发被误算为恢复或读取了新令")
	_expect(new_route.launch_expiry==NOW+13. and new_route.segments[0].control.takes==0,"新令继承旧令接管")
	m.phase = m.Phase.LOCAL
	_watch(obs,b,12)
	lead.flank_mark = _number(goal)
	_watch(obs,b,13)
	m.phase = m.Phase.MOVE
	_watch(obs,b,14)
	var carried: Dictionary = new_route.segments.back().control
	_expect(carried.events[0].kind=="carry" and carried.takes==0 and carried.resumes==0,"持续接管时换敌误记新接管和恢复")
	m.phase = m.Phase.LOCAL
	_watch(obs,b,15)
	m.phase = m.Phase.MOVE
	_watch(obs,b,16)
	_expect(carried.takes==1 and carried.resumes==1,"接续后独立的一次接管未恢复")
