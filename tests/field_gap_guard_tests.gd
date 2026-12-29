extends SceneTree
## 对称布置两处接战。只有一支完整的敌队真的从中间压来时，才有接防任务。
const Guard := preload("res://scripts/field_line/gap_guard.gd")
const Director := preload("res://scripts/field_line/army_director.gd")
const Command := preload("res://scripts/field_line/command.gd")
const Sector := Guard.Sector
const Field := Sector.Field
const Book := preload("res://data/field_orders.tres")
const Profile := preload("res://data/smm_reference/shield_guard.tres")
const NOW := 20.
var checks: int = 0
var failures: int = 0
var army: Director
var plan: Guard.Plan
var side: int
var dir: float
var units: Array[Sector] = []
var pool: Array[Sector] = []
var own: Array[Field.Foot] = []
var foes: Array[Field.Foot] = []
var column: Sector
var helper: Sector

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*team
		_permissions()
		_threat()
		_covered()
		_command(false)
		_command(true)
	print("field_gap_guard ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(0 if failures==0 else 1)

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("%d 方，%s"%[side,message])

func _group(team: int, centre: Vector2, width: int, rows: int, contact: bool = false) -> Sector:
	var s: Sector = Sector.new()
	s.team = team
	s.centre = centre
	s.strength = width*rows
	s.distance = 6.
	var advance: float = 1.-2.*team
	for row: int in rows:
		for col: int in width:
			var b: Field.Foot = Field.Foot.new()
			b.id = 100*units.size()+s.members.size()
			b.company = units.size()
			b.team = team
			b.dir = advance
			b.active = true
			b.pace = Field.SPEED
			b.contact = contact
			b.p = centre+Vector2(row-(rows-1)*.5,col-(width-1)*.5)
			b.man = Field.Man.new(Vector3(b.p.x,0.,b.p.y),Profile,Vector3.RIGHT*advance)
			s.members.append(b)
			if b.contact: s.engaged += 1
	s.nerve.sense(s,1.,{},.25)
	units.append(s)
	if team==side: own.append_array(s.members)
	else: foes.append_array(s.members)
	return s

func _setup(span: float = 6.4) -> void:
	units.clear()
	own.clear()
	foes.clear()
	pool.clear()
	army = Director.new(side,1.)
	plan = Book.plans[side].duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Guard.Plan
	for sign_y: float in [-1.,1.]:
		_group(side,Vector2(0.,sign_y*(span+.5)),2,1,true)
		_group(1-side,Vector2(dir,sign_y*(span+.5)),2,1,true)
	column = _group(1-side,Vector2(3.*dir,0.),5,3)
	for b: Field.Foot in column.members: b.man.velocity.x = -dir*b.pace
	helper = _mobile(-7.5)
	army.front.read(own,foes,dir,1.,units,side)

func _mobile(z: float) -> Sector:
	var squad: Sector = _group(side,Vector2(-5.*dir,z),2,4)
	squad.mobile = true
	pool.append(squad)
	return squad

func _assign() -> Sector:
	var offer := Guard.propose(side,pool,units,army.front,plan,NOW,Book.minimum_column)
	return Guard.commit(offer,NOW) if offer else null

func _permissions() -> void:
	_setup()
	helper.standby = true
	plan.keep = 1
	_expect(not _assign(),"动用了最后一支预备队")
	var spare: Sector = _mobile(7.5)
	spare.standby = true
	spare.mission.issue(Sector.Order.Mode.HOLD,1,NOW,spare.centre,Vector2.RIGHT*dir,-1)
	_expect(not _assign() and spare.controlled(),"把已受命的队算作留守名额")
	spare.mission.finish("交回军团")
	_expect(_assign()==helper and spare.request<0,"有多余预备队时未能整队接防")
	_setup()
	helper.request = Guard.Kind.MASS
	_expect(not _assign() and helper.request==Guard.Kind.MASS,"接防覆盖有效突击任务")
	helper.request = -1
	helper.assigned = 2
	_expect(not _assign(),"接防借用已指派拦截的队")
	helper.assigned = -1
	helper.nerve.covering = 0
	_expect(not _assign(),"接防借用掩护队")
	helper.nerve.covering = -1
	for branch: Guard.Plan.Branch in plan.branches:
		if branch.kind!=Guard.Kind.RELIEF: continue
		branch.enabled = false
		_expect(not _assign(),"接防绕开关闭的行为树分支")
		branch.enabled = true
		branch.threshold = army.front.pressure[2]+.1
		army.front.pressure[0] = 5.
		army.front.danger = 0
		_expect(not _assign(),"用别处的压力越过本地阈值")

func _threat() -> void:
	_setup(15.)
	_expect(not _assign(),"把相距过远的独立战场强拉成线")
	_setup()
	for b: Field.Foot in column.members: b.man.velocity = Vector3.ZERO
	_expect(not _assign(),"空隙对面驻足也派了接防")
	for b: Field.Foot in column.members: b.man.velocity = Vector3(dir*b.pace,0.,0.)
	_expect(not _assign(),"敌军背离缺口也派了接防")
	for b: Field.Foot in column.members: b.man.velocity = Vector3(-dir*2.,0.,5.)
	_expect(not _assign(),"斜向穿过外肩被误判为冲击纵深")
	_setup()
	for i: int in range(Book.minimum_column-1,column.members.size()): column.members[i].man.velocity = Vector3.ZERO
	_expect(not _assign(),"少数离队士兵触发了接防")
	_setup()
	# 10 人的主体仅有 3 人向前，另 5 人脱离主群。全队向前人数达到 8，主体没有。
	for i in column.members.size():
		var member := column.members[i]
		if i<7: member.man.velocity = Vector3.ZERO
		if i>=10: member.p.x += 3.
	column.nerve.sense(column,1.,{},.25)
	_expect(column.nerve.main==10 and Guard._approach(column,dir,8,1.)==Vector2.ZERO,"把离群散兵的前冲计入了主群")
	_setup()
	column.nerve.phase = Sector.Resolve.Phase.ROUT
	_expect(not _assign(),"把溃兵当成突击队")
	_setup()
	units[0].engaged = 0
	for b: Field.Foot in units[0].members: b.contact = false
	_expect(not _assign(),"没有两处接战仍然发令")

func _covered() -> void:
	_setup()
	_group(side,Vector2(-dir,0.),2,1)
	_expect(not _assign(),"通路已有守兵仍派人")
	_setup()
	var other: Sector = _mobile(7.5)
	other.assigned = column.members[0].company
	_expect(not _assign(),"已有预备队拦截同一队仍重复指派")
	other.assigned = -1
	_expect(_assign()==helper,"同一压力下没有选择可用队伍")
	pool.erase(helper)
	_expect(not _assign() and other.request<0,"上一支接防队尚未抵达就又派出一支")

func _command(enabled: bool) -> void:
	_setup()
	for i in [0,2]:
		for j in 2:
			var a := units[i].members[j]
			var b := units[i+1].members[j]
			a.foe = b
			b.foe = a
	var command: Command = Command.new()
	command.setup(Book,1.)
	command.doctrine.plans[side].guard_lane = enabled
	for s: Sector in units:
		var id: int = command.add_section(s.team)
		command.sections[id] = s
	army = command.directors[side]
	command.step(own+foes,NOW)
	if not enabled:
		_expect(helper.mission.purpose!=Sector.Order.Purpose.GAP,"关闭接防仍产生缺口接防任务")
		_release(command)
		return
	_expect(helper.mission.purpose==Sector.Order.Purpose.GAP and helper.mission.owns(Guard.Kind.RELIEF,helper.revision),"军团未发布正式缺口接防令")
	_expect(helper.mission.lead_id==column.members[0].company,"未标明接防所拦截的敌队")
	_expect(helper.action==Guard.Kind.RELIEF and helper.expiry>NOW,"行为树未执行接防")
	_expect(is_equal_approx(helper.mandate,army.front.pressure[2]) and helper.target.is_equal_approx(Vector2(-1.5*dir,0.)),"未使用交叉点后方和当前防段评分")
	_expect(helper.members.all(func(b: Field.Foot)->bool: return b.intent==Field.Intent.FORM and b.seat.x*dir>b.p.x*dir),"接防没有落实到全队脚点")
	var revision: int = helper.revision
	command.doctrine.plans[side].guard_lane = false
	command.step(own+foes,NOW+.5)
	_expect(helper.revision==revision and helper.action==Guard.Kind.RELIEF,"关闭接防时抢占或重发在途任务")
	_release(command)

func _release(command: Command) -> void:
	for b: Field.Foot in own+foes: b.foe = null
	command.dispose()
