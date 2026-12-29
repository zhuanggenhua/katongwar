extends SceneTree
## 只读正式默认阵线。分开核对下令、换位接敌、脱战、归队、再战和真正离场。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Duty := Battle.Contact.Duty
const Selector := Battle.Command.OrdersTree
const Book := preload("res://data/field_orders.tres")
const LEFT := preload("res://data/smm_reference/shield_guard.tres")
const RIGHT := preload("res://data/smm_reference/raiders.tres")
var errors := {}
var engaged_cover := [{},{}]
var gathered := [{},{}]
var returned := [{},{}]
var panic := [{},{}]
var recovered := {}
var withdrawal := {}
var reformed := {}
var commanded := [{},{}]

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, reason: String) -> void:
	if value or errors.has(reason): return
	errors[reason] = true
	push_error(reason)

func _sample(b: Battle, index: int) -> void:
	var s := b.command.sections[index]
	if s.members.is_empty(): return
	var n := s.nerve
	var team := s.team
	var plan := b.command.doctrine.plans[team].resolve
	_check(n.morale>=0. and n.morale<=100. and n.main<=s.members.size(),"士气或主群计数越界")
	_check((s.action==Selector.SAFETY)==n.unavailable(),"GF 选择器与撤离状态不一致")
	if n.unavailable():
		_check(s.assigned<0 and s.request<0 and s.duty>=0,"应急分队仍接收普通军令")
		for foot in s.members:
			_check(foot.duty==s.duty and foot.job<0,"同一分队混用单兵任务")
	if n.escort>=0:
		_check(b.command.sections[n.escort].nerve.covering==index,"失效的接应关系")
	if s.duty==Duty.FLEE:
		panic[team][index] = true
	if s.duty==Duty.FALL and not withdrawal.has(index):
		withdrawal[index] = s.centre.x*s.members[0].dir
	if s.duty in [Duty.COVER,Duty.RESCUE]:
		var ward := b.command.sections[n.covering]
		_check(ward.team==team and n.covering!=index and ward.nerve.escort==index,"重复分配接应队")
		if s.duty==Duty.COVER:
			commanded[team][index] = true
			var dir := s.members[0].dir
			var passed := (s.centre.x-ward.centre.x)*dir>b.pitch
			if passed and s.engaged>0 and ward.engaged==0 and s.centre.distance_to(n.intercept)<4.*b.pitch:
				engaged_cover[team][index] = true
	if n.rallied>reformed.get(index,0):
		_check(n.safe>=2.5 and s.engaged==0 and n.cohesion>=plan.minimum and n.morale>=plan.rally,"未脱战或不满足条件就重新出动")
		reformed[index] = n.rallied
		if n.breaks>0: recovered[index] = true
		if withdrawal.has(index) and withdrawal[index]-s.centre.x*s.members[0].dir>4.*b.pitch:
			gathered[team][index] = true
		withdrawal.erase(index)
	if gathered[team].has(index) and s.engaged>0 and s.duty not in [Duty.FALL,Duty.EXIT,Duty.FLEE]:
		returned[team][index] = true

# 这些微型检查仅核对条件与策略开关。实际换防和伤亡全部取自下方连续长阵。
func _conditions() -> void:
	var test := Battle.new()
	test.deploy(LEFT,RIGHT,Book)
	test.advance()
	var cmd := test.command
	var group := cmd.sections[0]
	var policy := cmd.doctrine.plans[0].resolve
	var state := group.nerve
	state.foes = 4
	state.safe = 0.
	state.morale = 43.
	policy.withdraw = 40.
	state.assess(group,policy,1.,test.pitch)
	_check(not state.unavailable(),"未达到自定义阈值却下令撤离")
	policy.withdraw = 44.
	state.assess(group,policy,1.,test.pitch)
	cmd.trees[0].decide(group,cmd.directors[0],"冲突的既有岗位",1.)
	_check(group.duty==Duty.FALL and group.action==Selector.SAFETY,"撤离没有抢占固定岗")
	policy.cover = false
	var column := cmd.sections[1]
	column.mobile = true
	column.centre = group.centre-Vector2(test.pitch*4.,0.)
	Battle.Command.Relief.assign(cmd.sections,cmd.threats,cmd.doctrine,1.,test.pitch)
	_check(state.escort<0,"关闭掩护仍调兵")
	policy.cover = true
	Battle.Command.Relief.assign(cmd.sections,cmd.threats,cmd.doctrine,1.,test.pitch)
	_check(state.escort==1 and column.nerve.covering==0,"没有选到就近接应队")
	policy.cover = false
	Battle.Command.Relief.assign(cmd.sections,cmd.threats,cmd.doctrine,1.25,test.pitch)
	_check(state.escort<0 and column.nerve.covering<0,"关闭掩护后没有解除双向引用")
	state.morale = 12.
	state.assess(group,policy,2.,test.pitch)
	_check(state.phase==Battle.Command.Sector.Resolve.Phase.ROUT,"低士气没有触发溃退")
	state.foes = 0
	state.safe = 4.
	group.centre = state.anchor
	state.assess(group,policy,6.,test.pitch)
	state.morale = 95.
	state.cohesion = 48.
	state.assess(group,policy,9.,test.pitch)
	_check(state.phase==Battle.Command.Sector.Resolve.Phase.FORM,"队形分裂时提前归队")
	state.cohesion = 85.
	state.assess(group,policy,9.25,test.pitch)
	_check(state.rallied==1,"达到归队条件却无法接受新命令")
	state.foes = 4
	state.morale = 10.
	state.assess(group,policy,13.,test.pitch)
	_check(state.phase==Battle.Command.Sector.Resolve.Phase.LOST and Book.plans[0].resolve.cover,"二次崩溃仍可回阵或运行策略写入作者资源")
	test.close()

func _run() -> void:
	_conditions()
	var battle := Battle.new()
	battle.deploy(LEFT,RIGHT,Book)
	_check(not battle.breach_drill and battle.army.size()==792,"必须使用完整主阵")
	while not battle.finished:
		battle.advance()
		if battle.tick_count%15!=1: continue
		for i in battle.command.sections.size(): _sample(battle,i)
	var escaped := [0,0]
	var dead := [0,0]
	for foot in battle.field.soldiers:
		if not foot.man.deployed:
			_check(foot.man.hp>0. and -foot.dir*foot.p.x>=Battle.Command.Sector.Resolve.EDGE,"退场士兵未抵达边界或被计为死者")
			escaped[foot.team] += 1
		if foot.man.hp<=0.: dead[foot.team] += 1
	for side in 2:
		_check(not engaged_cover[side].is_empty(),"掩护没有实际换位接敌")
		_check(not returned[side].is_empty(),"没有后撤、重整、重返战斗的完整过程")
		_check(escaped[side]==battle.escaped[side] and dead[side]+escaped[side]+battle.alive[side]==[360,432][side],"在场、离场、阵亡数量不守恒")
		print("team=",side," cover=",commanded[side].size()," intercepted=",engaged_cover[side].size()," routed=",panic[side].size()," rallied_after_fall=",gathered[side].size()," reengaged=",returned[side].size()," dead=",dead[side]," escaped=",escaped[side])
	_check(not recovered.is_empty(),"没有从局部溃退恢复的分队")
	print("field_resolve ", "PASS" if errors.is_empty() else "FAIL"," recovered=",recovered.keys()," time=",battle.time)
	battle.close()
	quit(int(not errors.is_empty()))
