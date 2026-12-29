extends "res://tests/field_coordination_tests.gd"
## 两军镜像，经过完整指挥拍，分别核对军团效用、分队动作和实际阵位。
const Mode := Command.Director.Mode

func _run() -> void:
	for team: int in 2:
		side = team
		dir = 1.-2.*side
		_zero_weights()
		_mobilization()
		_downgrade()
		_withdrawing_column()
		_unavailable()
	_clear()
	print("field_army_consistency ", "PASS" if failures==0 else "FAIL", " checks=",checks, " failures=",failures)
	quit(int(failures>0))

func _zero_weights() -> void:
	_setup()
	lead = _group(side,-12.,0.,4)
	_group(1-side,12.,0.,4)
	plan.weights.fill(0.)
	command.rebuild(side)
	command.step(soldiers,NOW)
	var army: Command.Director = command.directors[side]
	_expect(army.mode==Mode.HOLD and lead.action==Kind.BRACE,"权重归零后军团稳线但主阵仍推进")
	_expect(lead.members[0].screening and is_equal_approx(lead.movement_goal.x,-dir*4.4),"默认守势没有下达到实际阵位")
	_expect(Array(plan.weights).max()==0.,"默认守势改写了玩家配置")
	for branch: Command.Director.Branch in plan.branches:
		if branch.kind==Kind.BRACE: branch.enabled = false
	command.rebuild(side)
	command.step(soldiers,NOW+.25)
	_expect(lead.action!=Kind.BRACE,"默认守势绕过玩家停用的结阵分支")
	for branch: Command.Director.Branch in plan.branches:
		if branch.kind==Kind.BRACE:
			branch.enabled = true
			branch.threshold = 10.
	command.rebuild(side)
	command.step(soldiers,NOW+.5)
	_expect(lead.action!=Kind.BRACE,"默认守势绕过玩家提高的结阵阈值")
	plan.weights[Mode.ATTACK] = 1.
	command.rebuild(side)
	command.step(soldiers,NOW+.75)
	_expect(army.mode==Mode.ATTACK and army.scores[Mode.HOLD]==0.,"仅保留进攻时错误启用稳线兜底")

func _mobilization() -> void:
	_setup()
	_group(side,-12.,0.,4)
	_group(1-side,12.,0.,4)
	var ours: Sector = _group(side,-22.,0.,2,true,true)
	var theirs: Sector = _group(1-side,22.,0.,4,true)
	for b in ours.members: b.active = false
	for b in theirs.members: b.active = false
	command.step(soldiers,NOW)
	var army: Command.Director = command.directors[side]
	var f: Command.Director.Report = army.front
	_expect(f.own_count==20 and f.enemy_count==20,"尚未动员的分队改变即时兵力")
	_expect(f.own_present==30 and f.enemy_present==40 and f.own_capable==30 and f.enemy_capable==40,"未动员的在场人数或后续战力丢失")
	_expect(army.spare==0 and is_equal_approx(army.scores[Mode.HOLD],2.25*plan.weights[Mode.HOLD]),"未动员队伍影响守势效用或可调名额")
	for b in ours.members: b.active = true
	command.step(soldiers,NOW+.5)
	_expect(f.own_count==30 and f.enemy_count==20 and army.spare==1,"动员后待命队未计入即时兵力和可调储备")
	_expect(f.cover_at(ours.centre).x==0 and f.loss==0. and f.enemy_loss==0.,"未出动的待命队已在守阵，或动员改变了战损")

func _breakthrough() -> Sector:
	_setup()
	_contact(0.,-6.,2,2)
	_contact(0.,6.,2,2)
	var column: Sector = _group(1-side,-4.,0.,2,true)
	column.column = true
	for b in column.members: b.man.velocity.x = -b.pace*dir
	help = _group(side,-12.,0.,3,true,true)
	return column

func _downgrade() -> void:
	var column := _breakthrough()
	var free: Sector = _group(side,-11.,2.,3,true)
	for b in free.members: b.active = false
	var army: Command.Director = command.directors[side]
	command.step(soldiers,NOW)
	_expect(command.threats.size()==1 and help.assigned==_number(column) and army._breach.is_finite(),"未建立成队突破与整队拦截")
	if command.threats.is_empty(): return
	var op: Command.Incursion = command.threats[0]
	_expect(army.front.cover_at(help.centre).x==help.members.size(),"己方拦截队后排未计入该处兵力")
	_expect(command.directors[1-side].front.cover_at(help.centre).y==help.members.size(),"敌方观察同一拦截队时漏算后排")
	_expect(army.spare==0,"拦截队仍占可调预备名额")
	var minimum := command.doctrine.minimum_column
	for i: int in range(minimum,column.members.size()): column.members[i].man.hp = 0.
	command.step(soldiers,NOW+.25)
	command.step(soldiers,NOW+.5)
	_expect(column.members.size()==minimum and army._breach.is_finite(),"仍满足成队门槛却提前解除应急")
	# 选在两次常规军团评估之间减员，验证下一指挥拍就能解除紧急态。
	column.members[minimum-1].man.hp = 0.
	command.step(soldiers,NOW+.75)
	_expect(command.threats.has(op) and help.assigned==_number(column),"人数下降后提前解除了观察或锁定岗")
	_expect(not army._breach.is_finite(),"已不足成队门槛仍抢占全军应急")
	_expect(army.mode!=Mode.REPAIR,"原紧急增援的保持时间阻止军团重新评估普通战术")
	for j: int in range(4,9): command.step(soldiers,NOW+.25*j)
	_expect(op.tasks.is_empty() and help.assigned<0,"锁期结束后继续占用拦截岗位")
	_expect(army.spare==1 and army.front.cover_at(help.centre).x==0,"解除拦截后未交回预备名额或仍按在岗计人")
	for b in free.members: b.active = true
	command.step(soldiers,NOW+2.5)
	_expect(free.request!=Kind.RELIEF and not army._breach.is_finite(),"撤岗后仍借原突破警报加派普通接防队")

func _withdrawing_column() -> void:
	const Role := Command.Reserve.Role
	# 敌队在首次观察前就已开始撤退，原先的前冲速度和深度不能建立新警报。
	var retreating := _breakthrough()
	_expect(command.issue(_number(retreating),Command.Mode.WITHDRAW,-1,retreating.live_centre()+Vector2(dir*8.,0.)),"首拍前未能下达撤退令")
	command.step(soldiers,NOW)
	_expect(command.threats.is_empty() and help.assigned<0 and not command.directors[side]._breach.is_finite(),"撤退纵队首次被发现时产生了新警报")
	# 已经拦截时只改变玩家命令，对照相同的新预备队能否占用第二个岗位。
	for withdrawing: bool in [false,true]:
		var column := _breakthrough()
		var spare := _group(side,-11.,2.,3,true,true)
		for b in spare.members: b.active = false
		var army: Command.Director = command.directors[side]
		command.step(soldiers,NOW)
		_expect(command.threats.size()==1 and army._breach.is_finite(),"手动撤退对照未建立成队突破")
		if command.threats.is_empty(): continue
		var op: Command.Incursion = command.threats[0]
		_expect(op.tasks.size()==1 and op.tasks.get(Role.STOP)==help,"首拍未派出单一正面拦截队")
		var until: float = op.locked.get(Role.STOP,-INF)
		if withdrawing:
			var goal := column.centre+Vector2(dir*8.,0.)
			_expect(command.issue(_number(column),Command.Mode.WITHDRAW,-1,goal),"敌纵队未接收手动撤令")
		for b in spare.members: b.active = true
		command.step(soldiers,NOW+.25)
		_expect(command.threats.has(op) and op.tasks.get(Role.STOP)==help and op.locked.get(Role.STOP)==until and until>NOW+.25,"已锁定的正面岗被取消、替换或延期")
		if withdrawing:
			_expect(column.nerve.phase==Sector.Resolve.Phase.LINE and column.mission.mode==Command.Mode.WITHDRAW,"未覆盖仍在列的手动撤退")
			_expect(not army._breach.is_finite(),"手动撤退仍占全军应急")
			_expect(op.tasks.size()==1 and spare.assigned<0,"手动撤退仍新增截后队")
		else:
			_expect(army._breach.is_finite() and op.tasks.get(Role.REAR)==spare,"未撤退的对照纵队未触发截后")

func _unavailable() -> void:
	_setup()
	lead = _group(side,-12.,0.,4)
	enemy = _group(1-side,12.,0.,4)
	help = _group(side,-20.,0.,2,true)
	help.request = Kind.RELIEF
	help.revision += 1
	help.mission.start(help.request,help.revision)
	_fall(help)
	var army: Command.Director = command.directors[side]
	army.think(plan,NOW,lead.members,enemy.members,command.sections,Vector2.INF,true,command.doctrine.minimum_column)
	_expect(help.request<0 and help.mission.phase==Sector.Order.Phase.ABORT and help.mission.reason==help.nerve.label(),"军团独立评估清令后仍遗留执行中的任务")
