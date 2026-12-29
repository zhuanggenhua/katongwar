extends Control
## 面板暂停会战。数值和命中分支来自上次决策，编辑只改变本场下一次求值的输入。
signal close_requested

const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")

const Command := preload("res://scripts/field_line/command.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Hud := preload("res://scripts/field_line/overview.gd")
const SHEET := Vector2(1456, 878)
const SIDES := ["盾剑卫队", "战斧军团"]
const TEAM_COLORS := [Hud.BLUE, Hud.RED]
const MUTED := Color("b1c6d6")
const ACTIVE := Color("85e9ce")
const LINE := Color("427b78")
const SCORE_Y := 317
const SCORE_HEIGHT := 53
const BRANCH_Y := 357
const BRANCH_HEIGHT := 58
const DISPATCH_Y := 616
const DISPATCH_ROWS := [
	["keep", "保留预备队", "队"],
	["hunters", "同时追击上限", "队"],
	["leash", "领先邻段上限", "肩距"],
]
const MAX_WEIGHT := 3.
const MAX_THRESHOLD := 12.
const POLICY_Y := 455
const POLICY_HEIGHT := 37
const ROW_HEIGHT := 54
const POLICY_ROWS := [
	["withdraw", "后撤士气", "受敌时士气过低或主群持续断开，尝试有序脱离。"],
	["rout", "溃退士气", "受敌时士气降至此值，分队可能溃退。"],
	["rally", "归队士气", "集结后，士气至少要恢复到此值。"],
	["minimum", "归队完整性", "归队还需同时达到此完整性。"],
]
const SUPPORT_ROWS := [
	["cover", "撤退掩护", "派友军接替撤退分队，掩护其脱离。"],
	["rescue", "突进解围", "派友军接应退路被截断的突进分队。"],
	["contract", "战线收缩", "连续撤退或减员后向主阵收拢，保留撤退纵深。"],
	["flank_guard", "侧翼保护", "敌军绕侧时派邻队在主阵端部斜向设防。"],
	["rotate", "梯队轮换", "预备队到位后再撤下久战分队，需开启撤退掩护。"],
]
enum Page { TREE, MORALE, AUTHORITY }
const AUTHORITY_Y := 354
const AUTHORITY_STEP := 102
const AUTHORITY_ROWS := [
	["guard_lane", "缺口接防", "敌军威胁后方时，派空闲分队接防。", "两个战团之间留有空地，不会单独触发接防。", Command.Director.Purpose.GAP],
	["second_flank", "两翼侧击", "一翼出发后，另一翼可独立申请迂回。", "两翼分别检查通路和守备，均有机会才会同时出击。", Command.Director.Purpose.OTHER_WING],
	["support_push", "突击接应", "突击队接敌后，可派待命队跟进。", "先留足左侧设置的预备队，再从其余队伍中调派。", Command.Director.Purpose.FOLLOW],
]
const SAFETY_ORDER := "离场 → 溃退 → 集结 → 后撤 → 解围 → 掩护"

var _command: Command
var _initial: Array[Plan] = []
var _team: int = 0
var _selected: Array[int] = [-1, -1]
var _buttons: Control = Control.new()
var _font: SystemFont = SystemFont.new()
var _teams: Array[Button] = []
var _sections: Array[Button] = []
var _weights: Array[Button] = []
var _dispatch_steps: Array[Button] = []
var _switches: Array[Button] = []
var _thresholds: Array[Button] = []
var _moves: Array[Button] = []
var _merge: Button
var _wall: Button
var _edge: Button
var _tree_tab: Button
var _morale_tab: Button
var _authority_tab: Button
var _authority: Array[Button] = []
var _page: Page = Page.TREE
var _reset_rebuild: bool = false
var _policy_steps: Array[Button] = []
var _support: Array[Button] = []
var _reset: Button
var _close: Button

func _init() -> void:
	hide()
	mouse_force_pass_scroll_events = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	_font.font_weight = 600
	var skin := preload("res://data/valley_controls.tres").duplicate() as Theme
	skin.default_font = _font
	skin.set_font_size("font_size","Button",19)
	_buttons.theme = skin
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_buttons)
	for i in SIDES.size():
		_teams.append(_button(SIDES[i], Rect2(224 + i * 150, 24, 140, 46), _select_team.bind(i)))
		_teams[i].toggle_mode = true
		_teams[i].add_theme_color_override("font_color", TEAM_COLORS[i])
	_merge = _button("", Rect2(597, 24, 210, 46), _toggle_posture.bind("consolidate"))
	_merge.tooltip_text = "同兵种残队实际会合才合编，保留战损。停用后不再发起新合编。"
	_wall = _button("", Rect2(824, 24, 172, 46), _toggle_posture.bind("shield_wall"))
	_edge = _button("", Rect2(1008, 24, 190, 46), _toggle_posture.bind("exploit_edge"))
	_wall.tooltip_text = "盾剑接敌时保持两肩、协防，优先由有盾的后排补位。"
	_edge.tooltip_text = "战斧正面牵制，利用敌阵的空肩与缺口包侧。"
	_reset = _button("恢复本方开战设置", Rect2(1220, 24, 204, 46), _restore)
	_close = _button("返回战场   F4", Rect2(1220, 801, 204, 50), close_requested.emit)
	_tree_tab = _button("分队行为树", Rect2(516, 106, 136, 40), _select_morale.bind(false))
	_morale_tab = _button("士气与撤退", Rect2(662, 106, 136, 40), _select_morale)
	_authority_tab = _button("调兵权限", Rect2(808, 106, 118, 40), _select_page.bind(Page.AUTHORITY))
	for tab: Button in [_tree_tab, _morale_tab, _authority_tab]: tab.toggle_mode = true
	for i in AUTHORITY_ROWS.size():
		var y: int = AUTHORITY_Y + i * AUTHORITY_STEP
		_authority.append(_button("", Rect2(680, y - 20, 108, 40), _toggle_authority.bind(AUTHORITY_ROWS[i][0])))
	for i in POLICY_ROWS.size():
		_pair(_policy_steps, 776, POLICY_Y + i * POLICY_HEIGHT, 60, _adjust_policy.bind(POLICY_ROWS[i][0]))
	for i in SUPPORT_ROWS.size():
		var y: int = POLICY_Y + (i + POLICY_ROWS.size()) * POLICY_HEIGHT
		_support.append(_button("", Rect2(722, y - 16, 108, 32), _toggle_support.bind(SUPPORT_ROWS[i][0])))
	for i in Command.Director.NAMES.size():
		_pair(_weights, 361, SCORE_Y + i * SCORE_HEIGHT, 55, _adjust.bind(i, true))
	for i in DISPATCH_ROWS.size():
		_pair(_dispatch_steps, 361, DISPATCH_Y + i * ROW_HEIGHT, 60, _adjust_dispatch.bind(DISPATCH_ROWS[i][0]))
	for i in Plan.Branch.Kind.size():
		var y: int = BRANCH_Y + i * BRANCH_HEIGHT
		_switches.append(_button("", Rect2(577, y - 19, 76, 38), _toggle.bind(i)))
		_pair(_thresholds, 1034, y, 55, _adjust.bind(i, false))
		_pair(_moves, 1358, y, 24, _move.bind(i), "↑", "↓")
	_moves[0].disabled = true
	_moves[-1].disabled = true
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var extent: Vector2 = (size - Vector2(32, 24)) / SHEET
	_buttons.scale = Vector2.ONE * clampf(minf(extent.x, extent.y), .01, 1.)
	_buttons.position = ((size - SHEET * _buttons.scale) * .5).round()
	queue_redraw()

func _button(caption: String, area: Rect2, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	_buttons.add_child(button)
	button.position = area.position
	button.size = area.size
	return button

func _pair(buttons: Array[Button], x: int, y: int, spread: int, action: Callable, left: String = "−", right: String = "+") -> void:
	for direction in [-1, 1]:
		var h := 16 if is_same(buttons, _policy_steps) else 19
		var area: Rect2 = Rect2(x + direction * spread - 19, y - h, 38, h * 2)
		buttons.append(_button(left if direction < 0 else right, area, action.bind(direction)))

func bind(command: Command) -> void:
	assert(not _command and command.doctrine.valid(), "指挥面板需要绑定本场有效的军团战术")
	_command = command
	for plan in command.doctrine.plans:
		_initial.append(plan.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Plan)
	for i in command.sections.size():
		var button: Button = _button(str(i), Rect2(), _select_section.bind(i))
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 17)
		_sections.append(button)

func inspect_section(index: int) -> void:
	if index>=0 and index<_command.sections.size():
		_team = _command.sections[index].team
		_selected[_team] = index
	refresh()

func _select_team(team: int) -> void:
	_team = team
	refresh()

func _select_section(index: int) -> void:
	_selected[_team] = index
	refresh()

func _select_morale(enabled: bool = true) -> void:
	_select_page(Page.MORALE if enabled else Page.TREE)

func _select_page(page: Page) -> void:
	_page = page
	refresh()

func _plan() -> Plan:
	return _command.doctrine.plans[_team]

func _adjust_dispatch(direction: int, key: String) -> void:
	var plan: Plan = _plan()
	var bounds: Vector2 = Plan.LIMITS[key]
	var delta: int = direction * (5 if Input.is_key_pressed(KEY_SHIFT) else 1)
	var value: float = clampf(float(plan.get(key)) + delta, bounds.x, bounds.y)
	if key == "leash": plan.leash = value
	else: plan.set(key, int(value))
	_apply()

func _adjust_policy(direction: int, key: String) -> void:
	var policy: Plan.Policy = _plan().resolve
	var bounds: Vector2 = Plan.Policy.LIMITS[key]
	var delta: int = direction * (5 if Input.is_key_pressed(KEY_SHIFT) else 1)
	policy.set(key, clampf(float(policy.get(key)) + delta, bounds.x, bounds.y))
	_apply()

func _toggle_support(key: String) -> void:
	var policy: Plan.Policy = _plan().resolve
	policy.set(key, not policy.get(key))
	_apply()

func _adjust(direction: int, i: int, weight: bool) -> void:
	var plan: Plan = _plan()
	var delta: float = direction * (.5 if Input.is_key_pressed(KEY_SHIFT) else .1)
	# 开战参数可能带百分位，单步调整要保留该精度。
	if weight:
		plan.weights[i] = clampf(snappedf(plan.weights[i] + delta, .01), 0., MAX_WEIGHT)
	else:
		var branch: Plan.Branch = plan.branches[i]
		branch.threshold = clampf(snappedf(branch.threshold + delta, .01), 0., MAX_THRESHOLD)
	_apply()

func _move(direction: int, i: int) -> void:
	var branches: Array[Plan.Branch] = _plan().branches
	var moved: Plan.Branch = branches[i]
	branches.remove_at(i)
	branches.insert(i + direction, moved)
	_apply(true)

# 军团下次选派时读取权限；在途命令和行为树的执行状态都不需要重建。
func _toggle_authority(key: String) -> void:
	var plan: Plan = _plan()
	plan.set(key, not plan.get(key))
	_apply()

func _toggle_posture(key: String) -> void:
	var plan: Plan = _plan()
	plan.set(key, not plan.get(key))
	_apply(key in ["shield_wall", "exploit_edge"])

func _toggle(i: int) -> void:
	var branch: Plan.Branch = _plan().branches[i]
	branch.enabled = not branch.enabled
	_apply(true)

func _restore() -> void:
	var plan: Plan = _plan()
	var initial: Plan = _initial[_team]
	for row: Array in AUTHORITY_ROWS + DISPATCH_ROWS:
		plan.set(row[0], initial.get(row[0]))
	for row: Array in POLICY_ROWS + SUPPORT_ROWS:
		plan.resolve.set(row[0], initial.resolve.get(row[0]))
	plan.weights = initial.weights.duplicate()
	plan.consolidate = initial.consolidate
	plan.shield_wall = initial.shield_wall
	plan.exploit_edge = initial.exploit_edge
	# GF 节点绑定了本场分支对象。原位恢复，后续调阈值仍能被原树读到。
	var by_kind: Dictionary[int, Plan.Branch] = {}
	for branch: Plan.Branch in plan.branches: by_kind[branch.kind] = branch
	for i in plan.branches.size():
		var before: Plan.Branch = initial.branches[i]
		var branch: Plan.Branch = by_kind[before.kind]
		branch.enabled = before.enabled
		branch.threshold = before.threshold
		plan.branches[i] = branch
	_apply(_reset_rebuild)

# 只有增删、移动树节点时重建。本场参数由军团和存活的分队树共享。
func _apply(rebuild_tree: bool = false) -> void:
	if rebuild_tree:
		_command.rebuild(_team)
	else:
		_command.pending[_team] = true
	refresh()

func _sync_sections() -> void:
	var indices: Array[int] = []
	for i in _sections.size():
		_sections[i].visible = _command.sections[i].team == _team
		if _sections[i].visible: indices.append(i)
	if _selected[_team] < 0:
		_selected[_team] = indices[0]
		for i in indices:
			if _command.sections[i].chosen >= 0:
				_selected[_team] = i
				break
	var spacing: float = 888. / indices.size()
	for n in indices.size():
		var i: int = indices[n]
		var button: Button = _sections[i]
		button.position = Vector2(516 + roundf(n * spacing), 158)
		button.size = Vector2(floorf(spacing) - 4, 36)
		button.set_pressed_no_signal(i == _selected[_team])
		var squad: Command.Sector = _command.sections[i]
		var ink: Color = MUTED if squad.members.is_empty() else Hud.WHITE
		if _page == Page.MORALE and squad.chosen == Command.OrdersTree.SAFETY:
			ink = ACTIVE if squad.nerve.covering >= 0 else Hud.GOLD
		elif _page == Page.TREE and squad.chosen == Command.OrdersTree.ANCHOR:
			ink = ACTIVE
		button.add_theme_color_override("font_color", ink)

func _limits(buttons: Array[Button], i: int, value: float, maximum: float, minimum: float = 0.) -> void:
	buttons[2 * i].disabled = value <= minimum
	buttons[2 * i + 1].disabled = value >= maximum

func _sync_page() -> void:
	_tree_tab.set_pressed_no_signal(_page == Page.TREE)
	_morale_tab.set_pressed_no_signal(_page == Page.MORALE)
	_authority_tab.set_pressed_no_signal(_page == Page.AUTHORITY)
	for button: Button in _switches + _thresholds + _moves: button.visible = _page == Page.TREE
	for button: Button in _policy_steps + _support: button.visible = _page == Page.MORALE
	for button: Button in _authority: button.visible = _page == Page.AUTHORITY

func _sync_policy(policy: Plan.Policy, original: Plan.Policy) -> bool:
	var dirty: bool = false
	for i in POLICY_ROWS.size():
		var key: String = POLICY_ROWS[i][0]
		var bounds: Vector2 = Plan.Policy.LIMITS[key]
		var value: float = policy.get(key)
		_limits(_policy_steps, i, value, bounds.y, bounds.x)
		if not is_equal_approx(value, float(original.get(key))): dirty = true
	for i in SUPPORT_ROWS.size():
		var key: String = SUPPORT_ROWS[i][0]
		var enabled: bool = policy.get(key)
		_support[i].text = "启用" if enabled else "停用"
		_support[i].add_theme_color_override("font_color", ACTIVE if enabled else MUTED)
		if enabled != original.get(key): dirty = true
	return dirty

func refresh() -> void:
	for i in _teams.size(): _teams[i].set_pressed_no_signal(i == _team)
	_sync_sections()
	_sync_page()
	var plan: Plan = _plan()
	var original: Plan = _initial[_team]
	_merge.text = "残阵合编  ·  " + ("启用" if plan.consolidate else "停用")
	_merge.add_theme_color_override("font_color", ACTIVE if plan.consolidate else MUTED)
	_wall.text = "盾墙  ·  " + ("启用" if plan.shield_wall else "停用")
	_edge.text = "破阵绕侧  ·  " + ("启用" if plan.exploit_edge else "停用")
	_wall.add_theme_color_override("font_color", ACTIVE if plan.shield_wall else MUTED)
	_edge.add_theme_color_override("font_color", ACTIVE if plan.exploit_edge else MUTED)
	var dirty: bool = _sync_policy(plan.resolve, original.resolve) or plan.weights != original.weights
	_reset_rebuild = plan.shield_wall != original.shield_wall or plan.exploit_edge != original.exploit_edge
	dirty = dirty or plan.consolidate != original.consolidate or _reset_rebuild
	for i in DISPATCH_ROWS.size():
		var key: String = DISPATCH_ROWS[i][0]
		var bounds: Vector2 = Plan.LIMITS[key]
		var value: float = float(plan.get(key))
		_limits(_dispatch_steps, i, value, bounds.y, bounds.x)
		if not is_equal_approx(value, float(original.get(key))): dirty = true
	for i in plan.weights.size():
		_limits(_weights, i, plan.weights[i], MAX_WEIGHT)
	for i in plan.branches.size():
		var branch: Plan.Branch = plan.branches[i]
		var before: Plan.Branch = original.branches[i]
		_switches[i].text = "启用" if branch.enabled else "停用"
		_switches[i].add_theme_color_override("font_color", ACTIVE if branch.enabled else MUTED)
		_limits(_thresholds, i, branch.threshold, MAX_THRESHOLD)
		if branch.kind != before.kind or branch.enabled != before.enabled: _reset_rebuild = true
		if not is_equal_approx(branch.threshold, before.threshold): dirty = true
	dirty = dirty or _reset_rebuild
	for i in AUTHORITY_ROWS.size():
		var key: String = AUTHORITY_ROWS[i][0]
		var enabled: bool = plan.get(key)
		var tint: Color = ACTIVE if enabled else MUTED
		_authority[i].text = "启用" if enabled else "停用"
		_authority[i].add_theme_color_override("font_color", tint)
		_authority[i].add_theme_color_override("font_hover_color", tint)
		if enabled != original.get(key): dirty = true
	_reset.disabled = not dirty
	queue_redraw()

func _label(x: float, y: float, text: String, px: int, color: Color, center: bool = false) -> void:
	if center: x -= roundf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * .5)
	draw_string(_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _draw() -> void:
	if not _command: return
	draw_rect(Rect2(Vector2.ZERO, size), Color("06121db0"))
	draw_set_transform(_buttons.position, 0., _buttons.scale)
	ValleyUI.panel(self, Rect2(Vector2.ZERO, SHEET), Color("052f34"), ValleyUI.HONEY)
	_label(32, 58, "战场指挥", 32, Hud.GOLD)
	_label(528, 54, "暂停", 20, MUTED)
	_draw_director()
	var id: int = _selected[_team]
	var squad: Command.Sector = _command.sections[id]
	ValleyUI.panel(self, Rect2(492, 94, 932, 682), ValleyUI.INK, LINE)
	_label(945, 133, "#%d   在场 %d   接敌 %d" % [id, squad.members.size(), squad.engaged], 18, Hud.WHITE)
	var current := squad.mission.caption() if squad.controlled() else squad.decision
	_label(1162, 133, "行动  " + current, 18, Hud.GOLD)
	match _page:
		Page.TREE: _draw_tree(squad)
		Page.MORALE: _draw_morale(squad)
		Page.AUTHORITY: _draw_authority(squad)
	var pending: bool = _command.pending[_team]
	var note: String = "已调整    ·    仍显示上次决策，恢复战斗后重新评估" if pending else "显示最近一次决策    ·    调整将在下一次决策时生效"
	_label(34, 834, note, 20, Hud.GOLD if pending else MUTED)
	_label(770, 834, "按住 Shift 点击加减键可调 5 格", 19, MUTED)

func _draw_director() -> void:
	var director: Command.Director = _command.directors[_team]
	var plan: Plan = _plan()
	ValleyUI.panel(self, Rect2(32, 94, 438, 682), ValleyUI.INK, LINE)
	_label(56, 133, "军团战术", 24, TEAM_COLORS[_team])
	_label(56, 174, director.title if director.mode >= 0 else "等待首次决策", 28, Hud.WHITE)
	draw_multiline_string(_font, Vector2(56, 207), director.reason, HORIZONTAL_ALIGNMENT_LEFT, 390, 19, 2, MUTED)
	if director.held_until > _command.last_step:
		_label(220, 132, "军令剩余 %.2f 秒" % (director.held_until - _command.last_step), 18, Hud.GOLD)
	else:
		_label(220, 132, "军令通常至少保持 %.2f 秒" % plan.commitment, 18, MUTED)
	draw_rect(Rect2(33, 250, 436, 40), Color("125a5b"))
	_label(56, 277, "战术", 18, Hud.BLUE)
	_label(222, 277, "效用", 18, Hud.BLUE, true)
	_label(361, 277, "权重", 18, Hud.BLUE, true)
	var peak: float = .01
	for score in director.scores: peak = maxf(peak, score)
	for i in plan.weights.size():
		var title: String = Command.Director.NAMES[i]
		var score: float = director.scores[i]
		var y: int = SCORE_Y + i * SCORE_HEIGHT
		var ink: Color = ACTIVE if director.mode == i else Hud.WHITE
		_label(56, y + 3, title, 20, ink)
		_label(222, y + 3, "%.2f" % score, 20, ink, true)
		draw_rect(Rect2(56, y + 18, 198, 4), LINE)
		draw_rect(Rect2(56, y + 18, 198 * maxf(0., score) / peak, 4), ACTIVE if ink == ACTIVE else TEAM_COLORS[_team])
		_label(361, y + 7, "%.2f" % plan.weights[i], 20, Hud.WHITE, true)
	_label(56, 527, "权重为 0 时停用，全部为 0 则稳住阵线。", 18, MUTED)
	draw_rect(Rect2(33, 544, 436, 42), Color("125a5b"))
	_label(56, 572, "可用预备 %d 队" % director.spare, 18, Hud.BLUE)
	_label(203, 572, "追击 %d 队" % director.chasing, 18, Hud.BLUE)
	_label(308, 572, "回援或收束 %d 队" % director.checking, 18, Hud.BLUE)
	for i in DISPATCH_ROWS.size():
		var y: int = DISPATCH_Y + i * ROW_HEIGHT
		var row: Array = DISPATCH_ROWS[i]
		var value: String = "%.0f %s" % [plan.get(row[0]), row[2]]
		if row[0] == "hunters" and plan.hunters == 0: value = "禁追"
		_label(56, y + 7, row[1], 20, Hud.WHITE)
		_label(361, y + 7, value, 18, Hud.WHITE, true)
	if not _command.doctrine.dispatch:
		_label(56, 762, "F2 已关闭预备队调度", 17, Hud.GOLD)
	else:
		_label(56, 762, "保留数仅限常规调度，追击上限为 0 时禁追。", 17, MUTED)

func _draw_safety(squad: Command.Sector, y: int) -> void:
	var hit: bool = squad.chosen == Command.OrdersTree.SAFETY
	var ink: Color = ACTIVE if hit else MUTED
	_label(516, y, "GF 优先判断    " + SAFETY_ORDER, 18, ink)
	if hit: _label(1380, y, "命中", 18, ink, true)

func _meter(x: int, title: String, value: float, ink: Color, sampled: bool) -> void:
	_label(x, 271, title, 19, Hud.WHITE)
	_label(x + 350, 271, "%.1f / 100" % value if sampled else "—", 20, ink, true)
	draw_rect(Rect2(x, 283, 410, 7), LINE)
	if sampled: draw_rect(Rect2(x, 283, 4.1 * value, 7), ink)

func _assigned_squads(purpose: int) -> String:
	var ids: PackedStringArray = []
	for i in _command.sections.size():
		var s: Command.Sector = _command.sections[i]
		if s.team != _team or s.members.is_empty() or s.mission.purpose != purpose: continue
		if s.mission.owns(s.request, s.revision): ids.append("#%d" % i)
	return "、".join(ids)

func _draw_authority(squad: Command.Sector) -> void:
	_label(516, 235, SIDES[_team] + "的调兵权限", 23, TEAM_COLORS[_team])
	_label(800, 235, "调整仅影响之后的自动调派，已下达的军令继续执行。", 19, MUTED)
	draw_rect(Rect2(493, 259, 930, 44), Color("125a5b"))
	_label(516, 288, "战术", 18, Hud.BLUE)
	_label(734, 288, "本场设置", 18, Hud.BLUE, true)
	_label(828, 288, "启用后", 18, Hud.BLUE)
	for i in AUTHORITY_ROWS.size():
		var row: Array = AUTHORITY_ROWS[i]
		var y: int = AUTHORITY_Y + i * AUTHORITY_STEP
		_label(516, y - 6, row[1], 21, Hud.WHITE)
		var assigned: String = _assigned_squads(row[4])
		_label(516, y + 24, "暂无派令" if assigned.is_empty() else "已派 " + assigned, 17, MUTED if assigned.is_empty() else Hud.GOLD)
		_label(828, y - 6, row[2], 20, Hud.WHITE)
		_label(828, y + 24, row[3], 18, MUTED)
		draw_line(Vector2(516, y + AUTHORITY_STEP * .5), Vector2(1400, y + AUTHORITY_STEP * .5), LINE)
	var scope: String = "第 %d 队由你指挥，交还后才会参与自动调派。" % _selected[_team] if squad.controlled() else "分队编号只切换观察对象。上方开关对本方全军生效。"
	_label(516, 656, scope, 19, ACTIVE if squad.controlled() else MUTED)
	if not _command.doctrine.dispatch:
		_label(516, 708, "F2 已关闭预备队调度，缺口接防和突击接应暂停派兵。", 19, Hud.GOLD)

func _draw_morale(squad: Command.Sector) -> void:
	var nerve: Command.Sector.Resolve = squad.nerve
	# 未动员的增援队尚未采样，初始值不代表实测战况。
	var sampled: bool = not squad.members.is_empty() and nerve.last > 0
	var status: String = nerve.label() if sampled else squad.decision
	if sampled and squad.merged_from >= 0: status += " · 接收 #%d" % squad.merged_from
	var reason: String = nerve.reason
	if not sampled and nerve.retired == 0:
		reason = "全队阵亡" if squad.members.is_empty() and squad.strength > 0 else "等待动员后评估"
		if squad.absorbed_by >= 0: reason = squad.decision
	_label(516, 230, "状态    " + status, 22, ACTIVE)
	_label(770, 230, "原因    " + reason, 19, Hud.WHITE)
	_label(1134, 230, "队号", 17, MUTED)
	_label(1185, 230, "撤离或集结", 17, Hud.GOLD)
	_label(1300, 230, "掩护或解围", 17, ACTIVE)
	_meter(516, "士气", nerve.morale, Hud.GOLD, sampled)
	var main: String = "完整性    主群 %d / %d 人" % [nerve.main, squad.members.size()] if sampled else "完整性"
	_meter(986, main, nerve.cohesion, Hud.BLUE, sampled)
	_label(516, 325, "支援目标    " + ("#%d" % nerve.covering if nerve.covering >= 0 else "—"), 19, Hud.WHITE)
	_label(766, 325, "接应分队    " + ("#%d" % nerve.escort if nerve.escort >= 0 else "—"), 19, Hud.WHITE)
	if sampled:
		_label(1016, 325, "近敌 %d    其中侧后 %d    友军 %d" % [nerve.foes, nerve.behind, nerve.friends], 18, MUTED)
	draw_line(Vector2(516, 342), Vector2(1400, 342), LINE)
	_draw_safety(squad, 372)
	draw_rect(Rect2(493, 390, 930, 46), Color("125a5b"))
	_label(516, 420, "本方撤退策略", 18, Hud.BLUE)
	_label(776, 420, "本场设置", 18, Hud.BLUE, true)
	_label(902, 420, "作用", 18, Hud.BLUE)
	if not _command.doctrine.dispatch:
		_label(974, 420, "F2 已关闭预备队调度，掩护、解围和轮换暂停", 18, Hud.GOLD)
	var policy: Plan.Policy = _plan().resolve
	var rows: Array = POLICY_ROWS + SUPPORT_ROWS
	for i in rows.size():
		var y: int = POLICY_Y + i * POLICY_HEIGHT
		_label(516, y + 7, rows[i][1], 20, Hud.WHITE)
		if i < POLICY_ROWS.size():
			_label(776, y + 7, "%.0f" % policy.get(rows[i][0]), 20, Hud.WHITE, true)
		_label(902, y + 7, rows[i][2], 18, MUTED)
		draw_line(Vector2(516, y + POLICY_HEIGHT * .5), Vector2(1400, y + POLICY_HEIGHT * .5), LINE)

func _draw_tree(squad: Command.Sector) -> void:
	var branches: Array[Plan.Branch] = _plan().branches
	var empty: bool = squad.members.is_empty()
	_draw_safety(squad, 218)
	var anchor: bool = not empty and squad.chosen == Command.OrdersTree.ANCHOR
	var order: String = "—" if empty or squad.discipline.is_empty() else squad.discipline
	if squad.controlled():
		_label(516,246,"直接军令   第 %d 版    %s    交回指挥前不参与自动调度"%[squad.revision,squad.mission.caption()],18,ACTIVE)
	else:
		_label(516,246,"战线协同    稳线 / 接防 / 收拢 / 归列 / 缩线 / 护翼    本队指令    " + order,18,ACTIVE if anchor else MUTED)
	if anchor: _label(1380, 246, "命中", 18, ACTIVE, true)
	var priority: Color = ACTIVE if not empty and squad.chosen == Command.OrdersTree.FIXED else MUTED
	_label(516, 274, "固定任务    尚未动员   /   正面拦截或截后   /   突破纵队", 18, priority)
	_label(1380, 274, "命中" if priority == ACTIVE else "", 18, priority, true)
	draw_rect(Rect2(493, 286, 930, 42), Color("125a5b"))
	for column in [[544, "优先"], [615, "开关"], [746, "判断条件"], [885, "条件值"], [1034, "触发下限"], [1200, "行动"], [1358, "顺序"]]:
		_label(column[0], 314, column[1], 18, Hud.BLUE, true)
	for i in branches.size():
		var branch: Plan.Branch = branches[i]
		var y: int = BRANCH_Y + i * BRANCH_HEIGHT
		# 换序后仍用上次命中的行动类型，不能用当时的行号。
		var match_hit: bool = not empty and squad.action == branch.kind
		var ink: Color = Hud.WHITE if branch.enabled else MUTED
		if match_hit:
			draw_rect(Rect2(493, y - BRANCH_HEIGHT * .5, 930, BRANCH_HEIGHT), Color("166964"))
			draw_rect(Rect2(493, y - BRANCH_HEIGHT * .5, 4, BRANCH_HEIGHT), ACTIVE)
			ink = ACTIVE
		_label(544, y + 7, "命中" if match_hit else str(i + 1), 18, ink, true)
		_label(746, y + 7, branch.condition(), 19, ink, true)
		var value: float = -1. if empty else squad.values[branch.kind]
		_label(885, y + 7, "—" if value < 0. else "%.2f" % value, 20, ink, true)
		_label(1034, y + 7, "%.2f" % branch.threshold, 20, ink, true)
		_label(1200, y + 7, branch.title(), 20, ink, true)
		draw_line(Vector2(516, y + BRANCH_HEIGHT * .5), Vector2(1400, y + BRANCH_HEIGHT * .5), LINE)
	var fallback: Color = ACTIVE if not empty and squad.chosen == Command.OrdersTree.DEFAULT else MUTED
	_label(516, 716, "常规接敌     盾剑并盾推进  /  战斧牵制破阵  /  其他情况留守或随阵接敌", 18, fallback)
	_label(1380, 716, "命中" if fallback == ACTIVE else "", 18, fallback, true)
	var note := "从上到下执行首条满足条件的分支。军令取接令时的值，横线表示本队不满足前提。"
	var reason := squad.mission.reason if not squad.mission.reason.is_empty() else squad.mission.previous_reason
	if not reason.is_empty():
		note = "最近军令变化    " + reason + "      ·      横线表示本队不满足该分支前提。"
	_label(516, 752, note, 18, MUTED)
