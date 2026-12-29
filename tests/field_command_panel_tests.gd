extends SceneTree
## 只走实际场景的快捷键和按钮。后台实机可传入项目外现有目录，保存完整视口。
const Scene := preload("res://scenes/field_line.tscn")
const Session := preload("res://scripts/field_line/session.gd")
const Command := Session.Encounter.Command
const Plan := Command.Doctrine.Plan

var _errors: int = 0
var _checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_errors += 1
		push_error(message)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event)

func _click(button: Button) -> void:
	var at: Vector2 = button.get_global_rect().get_center()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func _capture(file: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path(): return
	var folder: String = args[0].replace("\\", "/").simplify_path()
	var project: String = ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	if (folder.to_lower() + "/").begins_with(project.to_lower() + "/") or not DirAccess.dir_exists_absolute(folder):
		_expect(false, "截图目录必须已存在且位于工程外")
		return
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(folder.path_join(file)) == OK, "无法保存 " + file)

func _same(a: Plan, b: Plan) -> bool:
	if a.consolidate != b.consolidate or a.shield_wall != b.shield_wall or a.exploit_edge != b.exploit_edge: return false
	if a.guard_lane != b.guard_lane or a.second_flank != b.second_flank or a.support_push != b.support_push: return false
	if a.weights != b.weights or a.branches.size() != b.branches.size(): return false
	if a.keep != b.keep or a.hunters != b.hunters or a.leash != b.leash: return false
	for key: String in Plan.Policy.LIMITS:
		if a.resolve.get(key) != b.resolve.get(key): return false
	if a.resolve.rotate != b.resolve.rotate or a.resolve.contract != b.resolve.contract or a.resolve.flank_guard != b.resolve.flank_guard: return false
	if a.resolve.cover != b.resolve.cover or a.resolve.rescue != b.resolve.rescue: return false
	for i in a.branches.size():
		var left: Plan.Branch = a.branches[i]
		var right: Plan.Branch = b.branches[i]
		if left.kind != right.kind or left.enabled != right.enabled or left.threshold != right.threshold: return false
	return true

func _check_layout(panel: Session.CommandPanel, page: String) -> void:
	var bounds: Rect2 = panel.get_global_rect()
	var rects: Array[Rect2] = []
	for child in panel._buttons.get_children():
		var button: Button = child as Button
		if not button.visible: continue
		var rect: Rect2 = button.get_global_rect()
		_expect(bounds.encloses(rect), page + "按钮越出屏幕 " + button.text)
		for previous in rects:
			if previous.intersects(rect): _expect(false, page + "按钮相互遮挡 " + button.text)
		rects.append(rect)

func _exercise_dispatch(scene: Session, initial: Plan, enemy: Plan) -> bool:
	var panel: Session.CommandPanel = scene.command_panel
	var cmd: Command = scene.battle.command
	var guard: Plan = cmd.doctrine.plans[0]
	var axe: Plan = cmd.doctrine.plans[1]
	var steps: Array[Button] = panel._dispatch_steps
	var director: Command.Director = cmd.directors[0]
	var observed: Vector3i = Vector3i(director.spare, director.chasing, director.checking)
	var squad: Command.Sector = cmd.sections[panel._selected[0]]
	var last_order: String = squad.discipline
	var other_tree: Command.OrdersTree = cmd.trees[panel._selected[1]]
	_expect(steps.size() == 6 and steps[0].visible and panel._reset.disabled, "军团调度按钮初始状态错误")
	_expect(not guard.consolidate and not axe.consolidate, "未授权时默认启用了残阵合编")
	_click(panel._merge)
	_expect(guard.consolidate and not axe.consolidate and not panel._reset.disabled, "残阵合编开关串到敌军")
	_click(panel._wall)
	_expect(not guard.shield_wall and axe.shield_wall and not panel._reset.disabled, "盾墙开关串到敌军")
	_click(panel._edge)
	_expect(not guard.exploit_edge and axe.exploit_edge, "绕侧开关串到敌军")
	_click(panel._reset)
	_expect(_same(guard, initial) and panel._reset.disabled, "接敌战术未随本方设置恢复")
	_click(steps[1])
	_expect(guard.keep == initial.keep + 1 and guard.hunters == initial.hunters and guard.leash == initial.leash, "增加保留队数影响了其他设置")
	_expect(not panel._reset.disabled and cmd.trees[panel._selected[1]] == other_tree, "本方调度无法恢复或重建了对方行为树")
	_click(steps[0])
	_expect(panel._reset.disabled, "手动调回保留队数后仍提示可恢复")
	_click(steps[2])
	_click(steps[5])
	_expect(guard.hunters == initial.hunters - 1 and guard.leash == initial.leash + 1., "追击上限或领先肩距步长错误")
	for i in 12:
		for index in [0, 2, 4]: _click(steps[index])
	_expect(guard.keep == 0 and guard.hunters == 0 and guard.leash == 3., "调度下限或禁止追击设置错误")
	_expect(steps[0].disabled and steps[2].disabled and steps[4].disabled, "达到调度下限后减号仍可点击")
	_expect(observed == Vector3i(director.spare, director.chasing, director.checking) and squad.discipline == last_order, "暂停调节覆盖了上次战况或协同指令")
	await _capture("command_dispatch.png")
	_click(panel._teams[1])
	_expect(panel._reset.disabled and _same(axe, enemy) and not steps[2].disabled, "切换军团时错误沿用盾剑的调度限制")
	_click(panel._morale_tab)
	_click(steps[3])
	_expect(axe.hunters == enemy.hunters + 1 and guard.hunters == 0 and not panel._reset.disabled, "士气页不能独立设置战斧追击队数")
	_click(panel._teams[0])
	for i in 12:
		for index in [1, 3, 5]: _click(steps[index])
	_expect(guard.keep == 4 and guard.hunters == 4 and guard.leash == 14., "调度设置超过上限")
	_expect(steps[1].disabled and steps[3].disabled and steps[5].disabled, "达到调度上限后加号仍可点击")
	_click(panel._reset)
	_expect(_same(guard, initial) and axe.hunters == enemy.hunters + 1 and panel._reset.disabled, "恢复调度设置未隔离两军")
	_click(panel._teams[1])
	_click(panel._reset)
	_click(panel._teams[0])
	_click(panel._tree_tab)
	_expect(_same(axe, enemy) and _same(scene.doctrine.plans[0], initial) and _same(scene.doctrine.plans[1], enemy), "调度未恢复或写回了作者数据")
	return true

func _exercise_authority(scene: Session, initial: Plan, enemy: Plan) -> bool:
	var panel: Session.CommandPanel = scene.command_panel
	var cmd: Command = scene.battle.command
	var guard: Plan = cmd.doctrine.plans[0]
	var axe: Plan = cmd.doctrine.plans[1]
	_expect(scene.battle.issue(0, Command.Mode.ATTACK, 12), "不能对照已下达的玩家军令")
	var player: Command.Sector = cmd.sections[0]
	var revision: int = player.revision
	# 一队接受玩家指令，另一队带有既有的军团接防军令。
	var guard_order: Command.Sector = cmd.sections[1]
	guard_order.revision += 1
	guard_order.request = Command.Director.Kind.RELIEF
	guard_order.mission.purpose = Command.Director.Purpose.GAP
	var trees: Array[Command.OrdersTree] = cmd.trees.duplicate()
	var orders: Array[int] = []
	for s: Command.Sector in cmd.sections: orders.append(s.revision)
	scene.orders.selected = 0
	_key(KEY_F4)
	_click(panel._authority_tab)
	_expect(panel._authority_tab.button_pressed and not panel._tree_tab.button_pressed and not panel._morale_tab.button_pressed, "调兵权限分页状态错误")
	_expect(panel._selected[0] == 0 and not panel._switches[0].visible and not panel._support[0].visible, "调兵权限页丢失观察对象或混入其他分页按钮")
	_check_layout(panel, "调兵权限页")
	await _capture("command_authority.png")
	var keys: Array[String] = ["guard_lane", "second_flank", "support_push"]
	for i in keys.size():
		var button: Button = panel._authority[i]
		_expect(button.visible and button.text == ("启用" if initial.get(keys[i]) else "停用"), "权限初值错误")
		_click(button)
		for key: String in keys:
			_expect((guard.get(key) != initial.get(key)) == (key == keys[i]), "单个调兵开关影响其他权限")
		var tint: Color = panel.ACTIVE if guard.get(keys[i]) else panel.MUTED
		_expect(button.get_theme_color("font_color") == tint and button.get_theme_color("font_hover_color") == tint, "调兵开关颜色与权限不符")
		_expect(_same(axe, enemy) and cmd.pending[0] and not cmd.pending[1] and not panel._reset.disabled, "调兵修改未隔离两军")
		_click(panel._reset)
		_expect(_same(guard, initial) and panel._reset.disabled and cmd.trees == trees, "只恢复调兵设置时重建了行为树或恢复有误")
	_click(panel._authority[0])
	_expect(panel._assigned_squads(Command.Director.Purpose.GAP) == "#1", "停用接防后错误撤销在途军令或隐藏受令队")
	_click(panel._teams[1])
	_expect(panel._assigned_squads(Command.Director.Purpose.GAP).is_empty(), "另一军团显示了对手的接防分队")
	_expect(panel._authority_tab.button_pressed and panel._reset.disabled, "另一个军团的权限被覆盖")
	_click(panel._authority[1])
	_click(panel._authority[2])
	_expect(axe.second_flank != enemy.second_flank and axe.support_push != enemy.support_push and axe.guard_lane == enemy.guard_lane, "战斧军团不能独立开关两翼和突击接应")
	_click(panel._teams[0])
	_click(panel._morale_tab)
	_expect(not panel._authority[0].visible and panel._support[0].visible, "士气页仍显示调兵开关")
	_click(panel._reset)
	_expect(_same(guard, initial) and not _same(axe, enemy), "跨页恢复未隔离两军")
	_click(panel._teams[1])
	_click(panel._tree_tab)
	_click(panel._reset)
	_expect(_same(axe, enemy) and panel._switches[0].visible and not panel._authority[0].visible, "调兵恢复或返回树页异常")
	_click(panel._teams[0])
	_click(panel._authority_tab)
	_click(panel._authority[2])
	_expect(_same(scene.doctrine.plans[0], initial) and _same(scene.doctrine.plans[1], enemy), "调兵开关写回作者配置")
	_expect(cmd.trees == trees, "调兵开关刷新了两军的行为树")
	for i in cmd.sections.size():
		_expect(cmd.sections[i].revision == orders[i], "暂停时分队被改令")
	guard_order.request = -1
	_expect(panel._assigned_squads(Command.Director.Purpose.GAP).is_empty(), "接防结束后仍显示在途分队")
	_click(panel._close)
	for i in 17: await physics_frame
	_expect(player.controlled() and player.revision == revision and player.mission.mark == 12, "恢复决策后玩家指令被撤销或重发")
	_expect(not cmd.pending[0] and not cmd.pending[1] and guard.support_push != initial.support_push, "调兵修改未在本场保留")
	return true

func _exercise_morale(scene: Session, initial: Plan, enemy: Plan) -> bool:
	var panel: Session.CommandPanel = scene.command_panel
	var cmd: Command = scene.battle.command
	var guard: Plan = cmd.doctrine.plans[0]
	var axe: Plan = cmd.doctrine.plans[1]
	var id: int = panel._selected[0]
	var squad: Command.Sector = cmd.sections[id]
	var nerve: Command.Sector.Resolve = squad.nerve
	var tree: Command.OrdersTree = cmd.trees[id]
	var other_tree: Command.OrdersTree = cmd.trees[panel._selected[1]]
	var old_action: int = squad.action
	_expect(not is_same(guard.resolve, scene.doctrine.plans[0].resolve) and not is_same(guard.resolve, axe.resolve), "双方撤退策略未独立深拷贝")
	_click(panel._morale_tab)
	_expect(panel._morale_tab.button_pressed and not panel._tree_tab.button_pressed and panel._selected[0] == id, "切换士气页丢失分队选择")
	_expect(not panel._switches[0].visible and not panel._moves[0].visible and not panel._thresholds[0].visible, "士气页仍有常规分支按钮")
	_expect(panel._support[0].visible and panel._policy_steps[0].visible and panel._reset.disabled, "首次切换士气页未同步按钮")
	_check_layout(panel, "士气页")
	await _capture("command_morale.png")
	for i in 4: _click(panel._policy_steps[2 * i + 1])
	_expect(guard.resolve.withdraw == initial.resolve.withdraw + 1. and guard.resolve.rout == initial.resolve.rout + 1., "后撤与溃退阈值未分别增加")
	_expect(guard.resolve.rally == initial.resolve.rally + 1. and guard.resolve.minimum == initial.resolve.minimum + 1., "归队士气与完整性阈值未分别增加")
	_expect(not panel._reset.disabled and cmd.pending[0] and cmd.trees[id] == tree and cmd.trees[panel._selected[1]] == other_tree, "调整撤退策略应只更新本方运行参数，不能替换两军行为树")
	_expect(tree.army_plan.resolve == guard.resolve and tree.army_plan.resolve.withdraw == initial.resolve.withdraw + 1., "原树未读取本场更新的撤退策略")
	for i in range(2, 5):
		_click(panel._support[i])
	_expect(not guard.resolve.contract and not guard.resolve.flank_guard and not guard.resolve.rotate, "战线收缩、护翼、轮换开关没有单独写入")
	_expect(guard.resolve.cover and guard.resolve.rescue and _same(axe, enemy), "战线开关影响了救援或另一个军团")
	_click(panel._support[0])
	_expect(guard.resolve.cover != initial.resolve.cover and guard.resolve.rescue == initial.resolve.rescue, "掩护开关影响了解围策略")
	_click(panel._teams[1])
	_expect(panel._morale_tab.button_pressed and panel._reset.disabled and _same(axe, enemy), "战斧军团继承了盾剑的撤退设置")
	_click(panel._support[1])
	_expect(axe.resolve.rescue != enemy.resolve.rescue and axe.resolve.cover == enemy.resolve.cover, "解围开关影响了掩护策略")
	_click(panel._teams[0])
	for i in 24:
		_click(panel._policy_steps[0])
		_click(panel._policy_steps[3])
	_expect(panel._policy_steps[0].disabled and guard.resolve.withdraw == Plan.Policy.LIMITS.withdraw.x, "后撤阈值低于下限")
	_expect(panel._policy_steps[3].disabled and guard.resolve.rout == Plan.Policy.LIMITS.rout.y, "溃退阈值超过上限")
	_expect(_same(scene.doctrine.plans[0], initial) and _same(scene.doctrine.plans[1], enemy), "士气编辑写回了作者数据")
	_click(panel._reset)
	_expect(_same(guard, initial) and not _same(axe, enemy) and panel._reset.disabled, "恢复撤退策略未隔离两军")
	_expect(is_same(nerve, squad.nerve) and squad.action == old_action, "编辑时丢失分队状态或提前改变上次决策")
	_click(panel._teams[1])
	_click(panel._reset)
	_click(panel._teams[0])
	_click(panel._tree_tab)
	_expect(_same(axe, enemy) and panel._tree_tab.button_pressed and panel._switches[0].visible, "恢复战斧设置或返回分队行为树失败")
	_expect(not panel._policy_steps[0].visible and not panel._support[0].visible, "切回行为树后士气页仍有可见按钮")
	return true

func _run() -> void:
	if await _exercise() != true: _expect(false, "指挥面板测试中断")
	if await _exercise_march() != true: _expect(false, "在途军令测试中断")
	if await _exercise_rejection() != true: _expect(false, "拒令反馈测试中断")
	print("field_command_panel ", "PASS" if _errors == 0 else "FAIL", " checks=", _checks, " errors=", _errors)
	quit(0 if _errors == 0 else 1)

func _exercise_rejection() -> bool:
	change_scene_to_packed(Scene)
	await scene_changed
	var scene: Session = current_scene as Session
	scene.set_physics_process(false)
	var battle: Session.Encounter = scene.battle
	while battle.tick_count < 30: battle.advance()
	# 有意下发低于门槛的新令，隔一拍核实分队反馈仍保留到军团调度。
	var squad: Command.Sector = battle.command.sections[0]
	squad.revision += 1
	squad.request = Plan.Branch.Kind.MASS
	squad.mandate = 0.
	squad.target = squad.centre + Vector2.RIGHT * battle.pitch * 8.
	squad.expiry = battle.time + 10.
	battle.advance()
	_expect(squad.request < 0 and squad.rejected == Plan.Branch.Kind.MASS, "分队未上报低于门槛的新令")
	for step in 15: battle.advance()
	_expect(squad.rejected == Plan.Branch.Kind.MASS, "分队在军团评估之前擦除了拒令")
	for step in 15: battle.advance()
	_expect(squad.rejected < 0, "军团评估后仍保留已消费的拒令")
	return true

func _exercise_march() -> bool:
	change_scene_to_packed(Scene)
	await scene_changed
	var scene: Session = current_scene as Session
	scene.set_physics_process(false)
	var panel: Session.CommandPanel = scene.command_panel
	var cmd: Command = scene.battle.command
	var plan: Plan = cmd.doctrine.plans[0]
	# 重现 5.25 秒退令问题，不依赖分队编号，选择军团实际派出的整队。
	while scene.battle.tick_count < 310: scene.battle.advance()
	var orders: Array[Command.Sector] = []
	for squad: Command.Sector in cmd.sections:
		if squad.team == 0 and squad.action == Plan.Branch.Kind.WHEEL and squad.mission.owns(squad.action, squad.revision):
			orders.append(squad)
	_expect(not orders.is_empty(), "正常长阵需要已经出发的迂回军令")
	if orders.is_empty(): return false
	var wheel: int = -1
	for i in plan.branches.size():
		if plan.branches[i].kind == Plan.Branch.Kind.WHEEL: wheel = i
	var raise_threshold: Button = panel._thresholds[2 * wheel + 1]
	for button: Button in [panel._dispatch_steps[2], panel._dispatch_steps[1], panel._merge, panel._weights[1], raise_threshold, panel._wall, panel._moves[1], panel._reset]:
		_key(KEY_F4)
		if not panel.visible: return false
		await process_frame
		var trees: Array[Command.OrdersTree] = cmd.trees.duplicate()
		var before: Array = []
		for squad: Command.Sector in orders: before.append(_march_state(squad))
		_expect(button.visible and not button.disabled, "在途调整控件不可用 " + button.text)
		_click(button)
		if button == raise_threshold:
			for increase in 120:
				if button.disabled: break
				_click(button)
			_expect(plan.branches[wheel].threshold > orders[0].mandate, "未覆盖在途军令门槛超过原值的情况")
		var rebuild: bool = button in [panel._wall, panel._moves[1], panel._reset]
		_expect(cmd.pending[0] and not cmd.pending[1], "调整未提交给当前军团")
		for i in cmd.sections.size():
			var replaced: bool = cmd.trees[i] != trees[i]
			_expect(replaced == (rebuild and cmd.sections[i].team == 0), "调参重建范围错误 #%d" % i)
		_key(KEY_F4)
		for step in 15: scene.battle.advance()
		_expect(not cmd.pending[0], "恢复后没有评估新参数")
		for i in orders.size():
			var squad: Command.Sector = orders[i]
			_expect(squad.mission.owns(Plan.Branch.Kind.WHEEL, squad.revision) and _march_state(squad) == before[i], "调整 %s 中断或重发在途迂回 #%d 于 %.2f 秒" % [button.text, cmd.sections.find(squad), cmd.last_step])
	_expect(_same(plan, scene.doctrine.plans[0]), "在途调整后恢复没有还原当前军团")
	_key(KEY_F4)
	_click(panel._switches[wheel])
	_key(KEY_F4)
	for step in 15: scene.battle.advance()
	for squad: Command.Sector in orders:
		_expect(squad.action != Plan.Branch.Kind.WHEEL and squad.request != Plan.Branch.Kind.WHEEL, "明确停用迂回后仍在执行该分支")
	return true

func _march_state(squad: Command.Sector) -> Array:
	return [squad.action, squad.request, squad.revision, squad.accepted, squad.ordered_at, squad.orders_issued, squad.expiry, squad.mission.purpose, squad.start]

func _exercise() -> bool:
	change_scene_to_packed(Scene)
	await scene_changed
	var scene: Session = current_scene as Session
	await physics_frame
	await physics_frame
	var panel: Session.CommandPanel = scene.command_panel
	var cmd: Command = scene.battle.command
	var guard: Plan = cmd.doctrine.plans[0]
	var axe: Plan = cmd.doctrine.plans[1]
	var initial: Plan = scene.doctrine.plans[0].duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Plan
	var enemy: Plan = scene.doctrine.plans[1].duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Plan
	_expect(not is_same(guard.branches[0], scene.doctrine.plans[0].branches[0]), "分支错误地引用作者数据")
	_key(KEY_F4)
	var t: float = scene.battle.time
	await physics_frame
	await physics_frame
	_expect(panel.visible and not scene.panel.visible and scene.battle.time == t, "指挥面板没有暂停会战")
	_expect(panel._reset.disabled and panel._moves[0].disabled and panel._moves[-1].disabled, "无效按钮未禁用")
	var guard_id: int = panel._selected[0]
	var squad: Command.Sector = cmd.sections[guard_id]
	_expect(squad.team == 0 and panel._sections[guard_id].button_pressed, "首帧未选中盾剑分队")
	_expect(squad.chosen >= 0 and squad.action == guard.branches[squad.chosen].kind, "首帧没有读取生效的分队行动")
	_check_layout(panel, "行为树页")
	await _capture("command.png")

	var last_action: int = squad.action
	var scores: PackedFloat32Array = cmd.directors[0].scores.duplicate()
	var tree: Command.OrdersTree = cmd.trees[guard_id]
	var threshold_branch: Plan.Branch = guard.branches[0]
	_click(panel._weights[1])
	_click(panel._thresholds[1])
	_expect(cmd.trees[guard_id] == tree and cmd.pending[0], "调整权重或启动阈值不应改变行为树结构")
	_click(panel._reset)
	_expect(cmd.trees[guard_id] == tree and guard.branches[0] == threshold_branch and _same(guard, initial), "恢复数值时断开了本场分支绑定")
	_click(panel._weights[1])
	_click(panel._thresholds[1])
	_click(panel._switches[0])
	_click(panel._moves[1])
	_expect(is_equal_approx(guard.weights[0], initial.weights[0] + .1), "单步修改权重丢失精度")
	_expect(guard.branches[1].kind == initial.branches[0].kind and guard.branches[1].enabled != initial.branches[0].enabled, "换序未保留开关")
	_expect(is_equal_approx(guard.branches[1].threshold, initial.branches[0].threshold + .1), "换序未保留阈值")
	_expect(cmd.pending[0] and not cmd.pending[1] and cmd.trees[guard_id] != tree, "未单独重建本方行为树")
	_expect(squad.action == last_action and scores == cmd.directors[0].scores, "提前覆盖上一次决策")
	_expect(_same(guard, initial) == false and _same(axe, enemy) and _same(scene.doctrine.plans[0], initial), "编辑影响另一方或作者数据")
	await _capture("command_edited.png")
	_key(KEY_F2)
	_expect(scene.panel.visible and not panel.visible, "F2 未切换到战术表")
	_key(KEY_F4)
	_expect(not scene.panel.visible and panel.visible and cmd.pending[0], "F4 未切换回本场调整")
	_click(panel._teams[1])
	_expect(panel._team == 1 and not panel._sections[guard_id].visible and panel._reset.disabled, "战斧军团显示盾剑的选择或修改")
	var axe_id: int = cmd.sections.size() - 1
	_click(panel._sections[axe_id])
	_expect(panel._selected[1] == axe_id and cmd.sections[axe_id].team == 1, "不能切换到末支分队")
	await _capture("command_axe.png")
	_click(panel._weights[0])
	_click(panel._moves[2])
	_expect(axe.weights[0] < enemy.weights[0] and axe.branches[0].kind == enemy.branches[1].kind, "战斧军团编辑失败")
	_click(panel._teams[0])
	_expect(panel._selected[0] == guard_id and not panel._reset.disabled, "返回盾剑时丢失选择或修改")
	_click(panel._reset)
	_expect(_same(guard, initial) and not _same(axe, enemy) and panel._reset.disabled, "恢复开战设置影响另一方")
	_click(panel._teams[1])
	_click(panel._reset)
	_expect(_same(axe, enemy) and _same(scene.doctrine.plans[1], enemy), "战斧恢复失败或写入作者数据")
	_click(panel._teams[0])
	for i in 32: _click(panel._weights[1])
	_expect(panel._weights[1].disabled and guard.weights[0] == 3., "权重超过上限")
	for i in 20: _click(panel._thresholds[0])
	_expect(panel._thresholds[0].disabled and guard.branches[0].threshold == 0., "判断阈值低于下限")
	_click(panel._reset)
	_expect(_same(guard, initial), "多次恢复时初始设置已被污染")
	_expect(await _exercise_dispatch(scene, initial, enemy) == true, "军团调度按钮测试中断")
	_expect(await _exercise_morale(scene, initial, enemy) == true, "士气与撤退页面测试中断")

	for i in guard.branches.size():
		if guard.branches[i].enabled: _click(panel._switches[i])
	_key(KEY_SPACE)
	_expect(not scene.halted and not root.gui_get_focus_owner(), "面板内点击或空格改变战场暂停状态")
	_click(panel._close)
	for i in 17: await physics_frame
	_expect(not panel.visible and scene.battle.time > t and not cmd.pending[0], "关闭面板后战斗或决策没有恢复")
	_expect(squad.chosen == Command.OrdersTree.DEFAULT, "全部关闭后未按新行为树执行默认分支")
	_key(KEY_SPACE)
	_key(KEY_F4)
	_key(KEY_ESCAPE)
	t = scene.battle.time
	await physics_frame
	await physics_frame
	_expect(scene.halted and not panel.visible and scene.battle.time == t, "Esc 关闭时没有保留手动暂停")
	_key(KEY_R)
	await scene_changed
	scene = current_scene as Session
	_expect(_same(scene.battle.command.doctrine.plans[0], initial) and _same(scene.battle.command.doctrine.plans[1], enemy), "重演沿用了本场临时改动")
	await physics_frame
	await physics_frame
	_expect(await _exercise_authority(scene, initial, enemy) == true, "调兵权限测试中断")
	return true
