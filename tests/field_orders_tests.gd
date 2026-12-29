extends SceneTree
## 在实际战斗场景中按键和点击，验证作者资源隔离、暂停和重新进入。
const Scene := preload("res://scenes/field_line.tscn")
const Session := preload("res://scripts/field_line/session.gd")
var errors := 0

func _initialize() -> void:
	_check.call_deferred()

func _expect(value: bool, message: String) -> void:
	if value: return
	push_error(message)
	errors += 1

func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	root.push_input(key)
	key.pressed = false
	root.push_input(key)

func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		root.push_input(event,true)

func _check() -> void:
	change_scene_to_packed(Scene)
	await scene_changed
	var scene := current_scene as Session
	await process_frame
	var runtime := scene.battle.command.doctrine
	var author := scene.doctrine
	_expect(author.valid() and runtime.valid(),"未加载有效规则")
	_expect(not is_same(runtime.rules[0],author.rules[0]),"运行时规则不能回写作者资源")
	var before := scene.hud.show_orders
	_key(KEY_F3)
	_expect(scene.hud.show_orders!=before,"战术标记未切换")
	_key(KEY_F3)
	_expect(scene.hud.show_orders==before,"战术标记未还原")
	_key(KEY_F2)
	var t := scene.battle.time
	await physics_frame
	await physics_frame
	_expect(scene.panel.visible and scene.battle.time==t,"战术表未暂停战斗")
	var args := OS.get_cmdline_user_args()
	if args.size() and args[0].is_absolute_path() and DisplayServer.get_name()!="headless":
		var dir := args[0].replace("\\","/").simplify_path()
		var project := ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
		if not (dir.to_lower()+"/").begins_with(project.to_lower()+"/") and DirAccess.dir_exists_absolute(dir):
			await RenderingServer.frame_post_draw
			_expect(root.get_texture().get_image().save_png(dir.path_join("orders.png"))==OK,"无法写入战术表截图")
	_click(scene.panel._switches[1])
	_expect(runtime.rules[1].enabled!=author.rules[1].enabled,"开关未生效")
	var priority := runtime.rules[0].priority
	_click(scene.panel._adjusters[1 if priority<100 else 0])
	_expect(runtime.rules[0].priority!=priority and author.rules[0].priority==priority,"优先级编辑越界")
	_click(scene.panel._dispatch)
	_click(scene.panel._min_plus)
	_expect(runtime.dispatch!=author.dispatch and runtime.minimum_column==author.minimum_column+1,"预备队编辑未生效")
	_click(scene.panel._reset)
	_expect(runtime.dispatch==author.dispatch and runtime.minimum_column==author.minimum_column,"预备队复原失败")
	_expect(runtime.rules[1].enabled==author.rules[1].enabled and runtime.rules[0].priority==priority,"复原失败")
	_click(scene.panel._switches[0])
	_key(KEY_ESCAPE)
	await physics_frame
	await physics_frame
	_expect(not scene.panel.visible and scene.battle.time>t,"返回战场失败")
	_key(KEY_R)
	await scene_changed
	scene = current_scene as Session
	_expect(scene.battle.command.doctrine.rules[0].enabled==author.rules[0].enabled,"重开没有恢复作者设置")
	_thresholds(scene)
	print("field_orders ", "PASS" if errors==0 else "FAIL")
	quit(0 if errors==0 else 1)

func _thresholds(scene: Session) -> void:
	# 人工脚点只用于验证状态迁移。实际战果由全场轨迹独立量测。
	var planner := Session.Encounter.Command.new()
	planner.setup(scene.doctrine,1.)
	var samples := Session.Encounter.Contact.new()
	var left := planner.add_section(0)
	var right := planner.add_section(1)
	for rule in planner.doctrine.rules:
		rule.enabled = true
		rule.threshold = 10.
		rule.limit = 15
	var tips: Array[Session.Encounter.Contact.Foot] = []
	var shields: Array[Session.Encounter.Contact.Foot] = []
	var n := planner.doctrine.minimum_column+1
	for i in n:
		tips.append(_place(samples,left,0,Vector2(9.8,1.*i-(n-1)*.5),scene))
	for i in 5:
		var section := planner.add_section(1)
		planner.sections[section].standby = true
		for j in 6:
			shields.append(_place(samples,section,1,Vector2(12.+j*.4,(i-2.)*4.),scene))
	# 两肩各一对确实在武器范围内的交锋者，避免用孤立的接敌标志模拟战线。
	var screen := planner.add_section(0)
	for z in [-6.,6.]:
		var flank := _place(samples,right,1,Vector2(0.,z),scene)
		var rival := _place(samples,screen,0,Vector2(-1.,z),scene)
		flank.contact = true
		rival.contact = true
		flank.foe = rival
		rival.foe = flank
	const breach := Session.Encounter.Command.Incursion
	# 高阈值下从观察范围内进入，尚未达标时允许预置，禁止收口。
	planner.doctrine.plans[1].keep = 4
	planner.sections[2].standby = false
	for b in tips: b.p.x = 6.
	planner.step(samples.soldiers,0.)
	_expect(planner.threats.size()==1,"未跟踪成队目标")
	if planner.threats.is_empty():
		samples.dispose()
		return
	var op := planner.threats[0]
	const Role := Session.Encounter.Command.Reserve.Role
	const Rule := Session.Encounter.Command.Rule.Kind
	_expect(op.tasks.is_empty(),"未证实的突破耗尽常规留守名额")
	planner.sections[2].standby = true
	for b in tips: b.p.x = 9.8
	planner.step(samples.soldiers,.25)
	_expect(op.phase==breach.WATCH,"未过阈值已拦截")
	_expect(op.tasks.size()==1 and op.tasks.has(Role.STOP),"一次观察应只预置正面拦截队")
	var front: Session.Encounter.Command.Sector = op.tasks.get(Role.STOP)
	for b in tips: b.p.x = 10.2
	planner.step(samples.soldiers,.5)
	_expect(op.phase==breach.BLOCK,"超过阈值未拦截")
	tips[0].man.hp = 0.
	planner.step(samples.soldiers,.75)
	_expect(op.phase==breach.CLOSE and op.tasks.size()==2 and op.tasks.has(Role.REAR)
		and front != null and front == op.tasks.get(Role.STOP),"先头阵亡导致原拦截队丢失目标或未派整队截后")
	for role: int in op.tasks:
		var squad: Session.Encounter.Command.Sector = op.tasks[role]
		var duty: int = Rule.SEAL if role == Role.REAR else Rule.WRAP
		for b in squad.members:
			_expect(b.objective==left and b.job==duty,"整队命令不一致")
	for b in shields:
		if not op.tasks.values().has(planner.sections[b.company]):
			_expect(b.objective != left and b.job not in [Rule.WRAP,Rule.SEAL],"未获授权的邻队被抽走个人")
	for r in planner.doctrine.rules:
		if r.kind==Rule.SEAL: r.limit = 4
	planner.step(samples.soldiers,1.)
	_expect(not op.tasks.has(Role.REAR) and op.tasks.get(Role.STOP)==front and shields.all(
		func(b: Session.Encounter.Contact.Foot) -> bool: return b.job!=Rule.SEAL),"超额分队被拆用或同时撤回正面队")
	for r in planner.doctrine.rules:
		if r.kind==Rule.SEAL: r.limit = 15
	# 开关只能取消征调，不能丢弃同一事件或阻止进攻跟进。
	planner.doctrine.dispatch = false
	planner.step(samples.soldiers,1.25)
	_expect(op.tasks.is_empty() and planner.threats.has(op),"关闭预备队改变了目标感知")
	planner.doctrine.dispatch = true
	planner.step(samples.soldiers,1.5)
	_expect(op.tasks.has(Role.STOP) and op.tasks.has(Role.REAR),"观察中的威胁不能重新征调")
	var locked: Dictionary = op.tasks.duplicate()
	tips[1].man.hp = 0.
	planner.step(samples.soldiers,1.75)
	_expect(op.tasks==locked,"锁定未到期就撤岗或换队")
	for i in range(8,13): planner.step(samples.soldiers,i*.25)
	_expect(op.tasks.is_empty() and shields.all(func(b: Session.Encounter.Contact.Foot) -> bool:
		return b.job not in [Rule.SEAL,Rule.WRAP]),"威胁不再成队，锁定到期后仍占用预备队")
	for i in range(2,5): tips[i].man.hp = 0.
	planner.step(samples.soldiers,3.25)
	_expect(op.tasks.is_empty(),"残部重新征调了预备队")
	for b in tips: b.man.hp = 0.
	planner.step(samples.soldiers,3.5)
	_expect(planner.threats.is_empty() and shields.all(func(b): return b.job<0),"目标失效未释放")
	tips[0].man.hp = 1.
	planner.step(samples.soldiers,3.75)
	_expect(planner.threats.is_empty(),"落单目标不应征用整队")
	planner.dispose()
	samples.dispose()

func _place(field: Session.Encounter.Contact, section: int, team: int, at: Vector2, scene: Session) -> Session.Encounter.Contact.Foot:
	var m := Session.Encounter.Man.new(Vector3(at.x,0.,at.y),scene.library.guard,Vector3.RIGHT)
	field.deploy(m,team,0,3.)
	var b := field.soldiers[-1]
	# 本测试直接提供感知结果，交给场地的正常销毁路径解除对手的双向引用。
	field.bodies.append(b)
	b.active = true
	b.committed = true
	b.company = section
	return b
