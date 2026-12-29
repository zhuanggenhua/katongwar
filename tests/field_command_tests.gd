extends SceneTree
## 从正式长线布阵起跑，不注入缺口、伤亡、增援目标或战斗结果。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Plan := Battle.Command.Director.Plan
const Kind := Plan.Branch.Kind
const LEFT := preload("res://data/smm_reference/shield_guard.tres")
const RIGHT := preload("res://data/smm_reference/raiders.tres")
const BOOK := preload("res://data/field_orders.tres")
var errors := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, reason: String) -> void:
	checks += 1
	if ok: return
	push_error(reason)
	errors += 1

func _continuous(b: Battle) -> void:
	for group in 4:
		var columns := {}
		var ranks := 4 if group<2 else 3
		for unit in b.field.soldiers:
			if unit.group==group: columns[unit.p.y] = columns.get(unit.p.y,0)+1
		var ordered := columns.keys()
		ordered.sort()
		var valid := ordered.size()==(60 if group<2 else 40)
		for i in ordered.size():
			valid = valid and columns[ordered[i]]==ranks
			if i>0:
				valid = valid and absf(ordered[i]-ordered[i-1]-b.line_length/Battle.FILES)<.001
		_expect(valid,"初始队列存在空列或缺排 %d"%group)

func _run() -> void:
	var b := Battle.new()
	b.deploy(LEFT,RIGHT,BOOK)
	_continuous(b)
	var c := b.command
	_expect(not b.breach_drill and b.army.size()==792 and c.sections.size()==43,"未从标准阵线开始")
	_expect(c.trees.size()==c.sections.size() and not is_same(c.trees[0].runner,c.trees[1].runner),"分队共享行为树运行状态")
	var accepted := [{},{}]
	var executed := [{},{}]
	var moved := [false,false]
	var exclusive := true
	var committed := true
	var actions := {}
	var turned := false
	var rallied := false
	var scattered_steps := 0
	var limited := true
	var unique := true
	var coordinated := false
	var guarding := false
	var folding := false
	var rotating := false
	var paired := true
	var ready := true
	var max_chase := 0
	while not b.finished:
		b.advance()
		if b.tick_count%15!=1: continue
		var seen := [{},{}]
		for army in c.directors:
			if army.scattered: scattered_steps += 1
		for s in c.sections:
			if s.members.is_empty(): continue
			if _executing(s): executed[s.team][s.action] = true
			if s.nerve.replacing:
				rotating = true
				var ward := s.nerve.covering
				paired = paired and ward>=0 and c.sections[ward].nerve.escort==c.sections.find(s)
				paired = paired and s.action==Battle.Command.OrdersTree.SAFETY and c.sections[ward].team==s.team
			if s.decision=="护翼":
				guarding = true
				ready = ready and s.normal.is_normalized() and absf(s.normal.y)>.5
			if s.decision=="缩线":
				folding = true
				ready = ready and c.directors[s.team].recovery.contracting
			if s.decision in ["护翼","缩线"]:
				ready = ready and s.action==Battle.Command.OrdersTree.ANCHOR and s.bearing.is_finite()
			if s.action==Kind.PURSUE:
				var goals: Dictionary = seen[s.team]
				unique = unique and s.chase_id>=0 and not goals.has(s.chase_id) and s.pursuit_target.is_finite()
				goals[s.chase_id] = true
				max_chase = maxi(max_chase,goals.size())
				unique = unique and goals.size()<=c.doctrine.plans[s.team].hunters
			if s.action==Battle.Command.OrdersTree.ANCHOR:
				coordinated = true
				exclusive = exclusive and s.assigned<0 and s.request<0 and s.bearing.is_finite() and s.movement_goal==s.bearing
			if c.directors[s.team].scattered:
				if s.action==Kind.BRACE: rallied = true
				if s.action in [Kind.MASS,Kind.WHEEL,Kind.RELIEF]: limited = false
			if s.assigned>=0: exclusive = exclusive and s.action==Battle.Command.OrdersTree.FIXED
			if s.chosen<0: continue
			var branch := c.doctrine.plans[s.team].branches[s.chosen]
			committed = committed and branch.enabled and branch.kind==s.action and s.values[branch.kind]>=branch.threshold
			actions[s.action] = true
			if s.action not in [Kind.RELIEF,Kind.WHEEL,Kind.MASS]: continue
			accepted[s.team][s.action] = true
			if s.centre.distance_to(s.start)>b.pitch*2.: moved[s.team] = true
			if s.action==Kind.WHEEL and s.flank_stage==2: turned = true
	_expect(unique and max_chase>0,"追击没有有效目标、重复指派或超出预算")
	_expect(coordinated,"没有任何实际协同阵位")
	_expect(guarding and folding and ready,"未执行斜向护翼或有效缩线阵位")
	_expect(rotating and paired,"接替队与原队未绑定或接替期间受到其他指令")
	print("散兵阶段军团采样=",scattered_steps," 整队=",rallied," 未发起新攻势=",limited)
	_expect(rallied,"未观察到敌军溃散后整队")
	_expect(limited,"敌军已溃散时仍在整队突击")
	_expect(exclusive and committed,"分队受到重复调令或执行未命中分支")
	_expect(actions.has(Kind.RELIEF),"主战例没有任何接防")
	for team in 2:
		_expect(c.directors[team].orders>=2,"军团未因战况改变目标")
		_expect(accepted[team].has(Kind.MASS),"主战例未执行突击")
		_expect(executed[team].has(Kind.MASS) and executed[team].has(Kind.RELIEF),"主战例双方都须实际执行突击及普通接防")
		_expect(moved[team],"命令未带来分队实际移动")
	print("observed actions=",actions.keys()," accepted=",accepted," wheel_turn=",turned," end=",b.time," alive=",b.alive)
	b.close()
	_bilateral_orders()
	_tuning()
	_limits()
	print("field_command ", "PASS" if errors==0 else "FAIL"," checks=",checks," errors=",errors)
	quit(int(errors>0))

func _executing(s: Battle.Command.Sector) -> bool:
	if s.chosen<0 or s.action not in [Kind.MASS,Kind.RELIEF]: return false
	if s.request!=s.action or not s.mission.owns(s.action,s.revision) or not s.movement_goal.is_finite(): return false
	return s.members.any(func(foot: Battle.Contact.Foot)->bool: return foot.intent==Battle.Contact.Intent.FORM)

# 另查开局三十二秒。已证实的突入由两队拦截、截后时，不应再要求同处额外加派一队。
# 只有同一个敌队、同一拍、双岗位都收到动作才计紧急防御。普通接防的双边实测在主战例独立保留。
func _bilateral_orders() -> void:
	var b := Battle.new()
	b.deploy(LEFT,RIGHT,BOOK,true,Battle.WING_TIME,7350)
	_continuous(b)
	var accepted := [{},{}]
	var paired := [false,false]
	while not b.finished and b.time<32.:
		b.advance()
		if b.tick_count%15!=1: continue
		var roles := [{},{}]
		for s in b.command.sections:
			if s.members.is_empty(): continue
			if _executing(s): accepted[s.team][s.action] = true
			if s.assigned<0 or s.request>=0 or s.action!=Battle.Command.OrdersTree.FIXED: continue
			if not s.members.any(func(foot: Battle.Contact.Foot)->bool: return foot.intent==Battle.Contact.Intent.SPECIAL and foot.objective==s.assigned): continue
			var seen: Dictionary = roles[s.team]
			seen[s.assigned] = int(seen.get(s.assigned,0)) | (1<<s.role)
			if seen[s.assigned]==3: paired[s.team] = true
	print("bilateral seed=7350 executed=",accepted," paired emergency=",paired)
	for team in 2:
		_expect(accepted[team].has(Kind.MASS) and (accepted[team].has(Kind.RELIEF) or paired[team]),"开局须实际执行突击，并接防或协同拦截")
	b.close()

func _tuning() -> void:
	# 同样的实战开局只调整军团偏好与分队阈值，验证运行树和运动是否联动。
	var b := Battle.new()
	b.deploy(LEFT,RIGHT,BOOK)
	var c := b.command
	var own := c.doctrine.plans[0]
	var enemy := c.doctrine.plans[1]
	own.weights = PackedFloat32Array([0.,2.,0.,0.])
	enemy.weights = PackedFloat32Array([2.,0.,0.,0.])
	c.rebuild(0)
	c.rebuild(1)
	b.advance()
	_expect(c.directors[0].mode==1 and c.directors[1].mode==0,"两侧不能交换进攻和防守偏好")
	var left := c.sections[0]
	var right := c.sections[12]
	_expect(right.action==Kind.BRACE and right.members[0].screening and not left.members[0].screening,"守势未转换为阵位")
	for branch in enemy.branches:
		if branch.kind==Kind.BRACE: branch.threshold = 12.
	c.rebuild(1)
	for i in 15: b.advance()
	_expect(right.action==Battle.Command.OrdersTree.DEFAULT and not right.members[0].screening,"提高阈值后旧阵位仍在生效")
	_expect(BOOK.plans[0].weights[0]>0. and BOOK.plans[1].weights[1]>0.,"本场设置污染工程")
	b.close()

# 独立测量授权上限即时变更。使用单独的开战快照，不改变上面完整会战的任何初始条件。
func _limits() -> void:
	var b := Battle.new()
	b.deploy(LEFT,RIGHT,BOOK)
	b.advance()
	var c := b.command
	var general := c.directors[0]
	var plan := c.doctrine.plans[0]
	general.front.enemy_loss = 1.
	general.scattered = true
	for count in [2,1,0]:
		plan.hunters = count
		general.coordinate(plan,c.sections,0.)
		var total := 0
		for i in c.sections.size():
			var s := c.sections[i]
			if s.team==1 or not s.members[0].active: continue
			c.trees[i].decide(s,general,"",.25)
			if s.action==Kind.PURSUE: total += 1
		_expect(total==count,"GF 行为树保留过期的追击许可")
	_expect(BOOK.plans[0].hunters!=0 and c.doctrine.plans[1].hunters==BOOK.plans[1].hunters,"追击设置跨军团或污染作者资源")
	b.close()
