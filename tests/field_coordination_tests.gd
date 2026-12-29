extends SceneTree
## 只构造初始脚点和接敌关系。军团决策、行为树、阵位、玩家改令都走正式指挥入口。
const Command := preload("res://scripts/field_line/command.gd")
const Sector := Command.Sector
const Field := Command.Field
const Kind := Command.Director.Kind
const Purpose := Sector.Order.Purpose
const Book := preload("res://data/field_orders.tres")
const Profiles := [preload("res://data/smm_reference/shield_guard.tres"),preload("res://data/smm_reference/raiders.tres")]
const NOW := 12.
var checks: int = 0
var failures: int = 0
var command: Command
var soldiers: Array[Field.Foot] = []
var plan: Command.Director.Plan
var side: int
var dir: float
var lead: Sector
var help: Sector
var enemy: Sector
var north: Sector
var south: Sector

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*side
		_follow()
		_reserves()
		_flanks()
		_protected()
	_clear()
	print("field_coordination ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("%d 方，%s"%[side,message])

func _clear() -> void:
	for b: Field.Foot in soldiers: b.foe = null
	soldiers.clear()
	if command: command.dispose()

func _setup() -> void:
	_clear()
	command = Command.new()
	command.setup(Book,1.)
	plan = command.doctrine.plans[side]

func _group(team: int, front: float, z: float, rows: int, mobile: bool = false, standby: bool = false) -> Sector:
	var index: int = command.add_section(team)
	var s: Sector = command.sections[index]
	s.mobile = mobile
	s.standby = standby
	var face: float = 1.-2.*team
	s.home = Vector2(front*dir-face*(rows-1)*.5,z)
	for row: int in rows:
		for file: int in 5:
			var b: Field.Foot = Field.Foot.new()
			b.company = index
			b.id = soldiers.size()
			b.team = team
			b.dir = face
			b.active = true
			b.pace = Field.SPEED
			b.p = Vector2(front*dir-face*row,z+file-2.)
			b.man = Field.Man.new(Vector3(b.p.x,0.,b.p.y),Profiles[team],Vector3.RIGHT*face)
			s.members.append(b)
			soldiers.append(b)
	return s

func _contact(front: float, z: float, rows: int, enemy_rows: int) -> Sector:
	var own: Sector = _group(side,front,z,rows)
	enemy = _group(1-side,front+1.,z,enemy_rows)
	for i: int in 5:
		var a: Field.Foot = own.members[i]
		var b: Field.Foot = enemy.members[i]
		a.contact = true
		b.contact = true
		a.foe = b
		b.foe = a
	return own

func _number(s: Sector) -> int:
	return s.members[0].company

func _assigned(s: Sector, kind: int, purpose: int) -> bool:
	return s.request==kind and s.action==kind and s.mission.owns(kind,s.revision) and s.mission.purpose==purpose

func _count(kind: int, purpose: int) -> int:
	var count: int = 0
	for s: Sector in command.sections:
		if s.team==side and _assigned(s,kind,purpose): count += 1
	return count

func _hold(s: Sector) -> void:
	_expect(command.issue(_number(s),Command.Mode.HOLD),"玩家无法接手完整分队")

func _fall(s: Sector) -> void:
	s.nerve.phase = Sector.Resolve.Phase.FALL
	s.nerve.onset = NOW
	s.nerve.anchor = s.home-Vector2(s.members[0].dir*6.,0.)

func _push(extra: int = 1) -> void:
	_setup()
	_contact(0.,12.,3,3)
	lead = _contact(4.,0.,4,2)
	help = _group(side,-5.,0.,3,true,true)
	for i: int in plan.keep+extra-1:
		_group(side,-8.,(1.+floorf(i*.5))*8.*(-1. if i%2==0 else 1.),3,true,true)

func _follow() -> void:
	_push()
	command.step(soldiers,NOW)
	_expect(_assigned(help,Kind.MASS,Purpose.FOLLOW) and help.mission.lead_id==_number(lead),"接战领先的主阵未获整队接应")
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==1 and lead.request<0,"接应重复派队或接管了先锋")
	_expect((help.movement_goal.x-help.centre.x)*dir>0. and help.movement_goal.distance_to(lead.centre)>=1.,"接应队未向前运动或挤到先锋队心")
	_expect(help.movement_goal.is_equal_approx(help.target) and absf(help.target.y-lead.centre.y)>2. and (lead.members[0].p.x-help.target.x)*dir>0.,"接应目标不在先锋交战点侧后方")
	_expect(help.members.all(func(b: Field.Foot)->bool: return b.intent==Field.Intent.FORM and (b.seat.x-b.p.x)*dir>0.),"接应命令未落实到全队")
	_expect(command.directors[side].spare>=plan.keep,"接应突破了军团留守数")
	var revision: int = help.revision
	command.step(soldiers,NOW+.5)
	_expect(help.revision==revision and _assigned(help,Kind.MASS,Purpose.FOLLOW),"下一拍撤销或重发有效接应")
	_hold(lead)
	command.step(soldiers,NOW+1.)
	_expect(lead.controlled() and lead.action==Command.OrdersTree.DIRECT and not _assigned(help,Kind.MASS,Purpose.FOLLOW),"先锋交给玩家后旧接应仍在追随")
	_push()
	command.step(soldiers,NOW)
	_hold(help)
	command.step(soldiers,NOW+.5)
	_expect(help.controlled() and help.action==Command.OrdersTree.DIRECT and help.request<0,"玩家接管接应队后军团抢回分队")
	_push()
	command.step(soldiers,NOW)
	_fall(lead)
	command.step(soldiers,NOW+.5)
	_expect(not _assigned(help,Kind.MASS,Purpose.FOLLOW),"己方先锋已经后撤仍有接应队追随")

func _reserves() -> void:
	_push(0)
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0 and command.directors[side].spare>=plan.keep,"动用最后的预备队")
	_push()
	_group(side,-1.,0.,2)
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"先锋身后已有整队接应仍调兵")
	_push()
	_group(side,4.,-5.,3)
	command.step(soldiers,NOW)
	_expect(_assigned(help,Kind.MASS,Purpose.FOLLOW) and help.movement_goal.y>lead.centre.y,"接应未避开已有友军的一侧")
	_push()
	for z: float in [-5.,5.]: _group(side,4.,z,3)
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"先锋两侧都拥挤仍派接应队挤入")
	_push()
	plan.support_push = false
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"忽略突击接应开关")
	_push()
	command.doctrine.dispatch = false
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"关闭调度后仍调用待命队")
	_push()
	_hold(help)
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0 and help.controlled(),"借用了玩家控制的接应队")
	_push()
	for branch: Command.Director.Branch in plan.branches:
		if branch.kind==Kind.MASS: branch.enabled = false
	command.rebuild(side)
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"行为树停用了集中突击仍出动接应")
	_push()
	_fall(enemy)
	# 同一统计防段的远方另有未接敌队伍，不能将它误算作当前先锋的对手。
	_group(1-side,19.,0.,1)
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"先锋仅与正在退离的敌队接触仍新派接应")
	# 上次感知留下的对手已经退场、阵亡或未动员，队列中仅剩一个有效接触。
	_push()
	enemy.members[0].man.deployed = false
	enemy.members[1].man.hp = 0.
	enemy.members[2].active = false
	enemy.members[3].active = false
	command.step(soldiers,NOW)
	_expect(_count(Kind.MASS,Purpose.FOLLOW)==0,"已离场、阵亡、未动员的敌兵仍然计入有效接战")

func _wings(other_side: bool = true, opposing_rows: int = 3, line: float = 0.) -> void:
	_setup()
	_contact(line,-25.,3,3)
	_contact(line,25.,3,opposing_rows)
	north = _group(side,line-7.,-25.,3,true)
	south = _group(side,line-8.,25. if other_side else -18.,3,true)
	north.wing = true
	south.wing = true

func _flanks() -> void:
	_wings()
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and _assigned(south,Kind.WHEEL,Purpose.OTHER_WING),"两翼有可达目标时未分别派队")
	_expect(north.flank_mark!=south.flank_mark and south.flank_mark==_number(enemy),"第二翼重复选中第一翼的敌队")
	_expect(north.members.all(func(b: Field.Foot)->bool: return b.preferred_company==north.flank_mark) and south.members.all(func(b: Field.Foot)->bool: return b.preferred_company==south.flank_mark),"两翼没有分别传递近身目标")
	_expect(north.movement_goal.y<north.centre.y and south.movement_goal.y>south.centre.y,"两翼没有分别绕向外侧")
	_expect(south.members.all(func(b: Field.Foot)->bool: return b.intent==Field.Intent.FORM and b.seat.y>b.p.y),"对翼命令未落实到整队")
	var revision: int = north.revision
	_fall(enemy)
	command.step(soldiers,NOW+.5)
	_expect(south.request!=Kind.WHEEL and south.action!=Kind.WHEEL,"原目标撤退仍在跨线追击")
	_expect(south.members.all(func(b: Field.Foot)->bool: return b.preferred_company<0),"侧击撤令后仍在指定旧敌队")
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and north.revision==revision,"撤销一翼时错误抢占另一翼")
	_wings(true,3,8.)
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and _assigned(south,Kind.WHEEL,Purpose.OTHER_WING),"前线整体平移后仍按初始中线折算本翼兵力")
	_wings()
	plan.second_flank = false
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and south.request!=Kind.WHEEL,"关闭第二翼影响主翼或仍派出两队")
	plan.second_flank = true
	revision = north.revision
	command.step(soldiers,NOW+.5)
	_expect(north.revision==revision and _assigned(south,Kind.WHEEL,Purpose.OTHER_WING),"主翼在途时无法独立批准第二翼")
	_hold(south)
	command.step(soldiers,NOW+1.)
	_expect(south.controlled() and south.action==Command.OrdersTree.DIRECT and south.request<0 and north.revision==revision,"玩家接管第二翼后仍被征用或影响主翼")

func _protected() -> void:
	_wings(false)
	command.step(soldiers,NOW)
	_expect(_count(Kind.WHEEL,Purpose.ORDINARY)==1 and _count(Kind.WHEEL,Purpose.OTHER_WING)==0,"两队都在同侧仍强派第二翼")
	_wings()
	south.standby = true
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and south.request!=Kind.WHEEL,"第二翼借用待命预备队")
	_wings()
	_hold(south)
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and south.controlled() and south.request<0,"第二翼抢用玩家指挥的队伍")
	_wings()
	var blocking: Sector = _group(1-side,5.,31.,2)
	for b: Field.Foot in blocking.members: b.man.velocity.x = -dir*b.pace
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and south.request!=Kind.WHEEL,"第二翼向被成队敌人封住的通路派兵")
	_wings()
	_fall(enemy)
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and south.request!=Kind.WHEEL,"第二翼选中了撤退的敌军")
	_wings(true,5)
	command.step(soldiers,NOW)
	_expect(_assigned(north,Kind.WHEEL,Purpose.ORDINARY) and south.request!=Kind.WHEEL,"涌上本翼的敌军过多仍抽空本翼留守兵")
