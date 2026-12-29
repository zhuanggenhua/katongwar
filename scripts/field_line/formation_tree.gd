extends RefCounted
## 每个分队各有一棵 GF 选择树。树只产生命令，运动层另行解释。
const Director := preload("res://scripts/field_line/army_director.gd")
const Sector := Director.Sector
const Kind := Director.Kind
const Branch := Director.Branch
const BT := preload("res://addons/gf/extensions/behavior_tree/runtime/gf_behavior_tree.gd")
const DIRECT := -5
const ANCHOR := -4
const SAFETY := -3
const Phase := Sector.Resolve.Phase
const Duty := Sector.Field.Duty
const FIXED := -1
const DEFAULT := -2
const Stance := Sector.Field.Stance
var army_plan: Director.Plan
var runner: BT.Runner

func _init(plan: Director.Plan) -> void:
	army_plan = plan
	var nodes: Array[BT.BTNode] = []
	var priority: Array[BT.BTNode] = []
	for duty in Duty.values():
		priority.append(_sequence(_needed.bind(duty),_protect.bind(duty)))
	nodes.append(BT.Selector.new(priority))
	nodes.append(_sequence(_directed,_choose.bind(DIRECT,DIRECT)))
	nodes.append(_sequence(_anchor,_choose.bind(ANCHOR,ANCHOR)))
	nodes.append(_sequence(_mandatory,_choose.bind(FIXED,FIXED)))
	for index in plan.branches.size():
		var branch := plan.branches[index]
		if branch.enabled:
			nodes.append(_sequence(_passes.bind(branch),_choose.bind(index,branch.kind)))
	if plan.shield_wall: nodes.append(_sequence(_close.bind(TroopStats.Role.GUARD),_stance.bind(Stance.WALL)))
	if plan.exploit_edge: nodes.append(_sequence(_close.bind(TroopStats.Role.RAIDER),_stance.bind(Stance.ASSAULT)))
	nodes.append(BT.Action.new(_choose.bind(DEFAULT,DEFAULT)))
	runner = BT.Runner.new(BT.Selector.new(nodes),false)

static func _sequence(test: Callable, act: Callable) -> BT.Sequence:
	var sequence: Array[BT.BTNode] = [BT.Condition.new(test),BT.Action.new(act)]
	return BT.Sequence.new(sequence)

static func _close(bb: Dictionary, role: int) -> bool:
	return bb.near_line and not bb.mounted and bb.role==role

static func _stance(bb: Dictionary, posture: int) -> int:
	bb.stance = posture
	return _choose(bb,DEFAULT,DEFAULT)

static func _needed(bb: Dictionary, duty: int) -> bool:
	match duty:
		Duty.EXIT: return bb.phase==Phase.LOST
		Duty.FLEE: return bb.phase==Phase.ROUT
		Duty.FORM: return bb.phase==Phase.FORM
		Duty.FALL: return bb.phase==Phase.FALL
		Duty.RESCUE: return bb.covering>=0 and bb.rescue
		Duty.COVER: return bb.covering>=0
	return false

static func _protect(bb: Dictionary, duty: int) -> int:
	bb.duty = duty
	return _choose(bb,SAFETY,SAFETY)

static func _directed(bb: Dictionary) -> bool:
	return bb.directed

static func _anchor(bb: Dictionary) -> bool:
	return bb.anchor and bb.fixed.is_empty()

static func _mandatory(bb: Dictionary) -> bool:
	return not bb.fixed.is_empty()

static func _passes(bb: Dictionary, branch: Branch) -> bool:
	# 启动阈值只用于接新令。已受领的同版军令仍经过上层安全与强制职责判断。
	if bb.active_order >= 0: return branch.kind == bb.active_order
	return bb.values[branch.kind]>=branch.threshold

static func _choose(bb: Dictionary, index: int, kind: int) -> int:
	bb.index = index
	bb.action = kind
	return BT.Status.SUCCESS

func decide(s: Sector, army: Director, fixed: String, now: float) -> void:
	var f := army.front
	s.values.resize(Kind.size())
	s.values.fill(-1.)
	if fixed.is_empty() and s.assemble_here and s.engaged==0:
		s.values[Kind.BRACE] = f.enemy_loss*10.
	elif fixed.is_empty():
		var i := f.band(s.centre.y)
		if s.mission.owns(s.request,s.revision):
			s.values[s.request] = s.mandate
		if not army.scattered and not s.mobile and s.engaged==0 and not s.fought and army.mode==Director.Mode.HOLD and s.distance>=2.6:
			s.values[Kind.BRACE] = army.scores[Director.Mode.HOLD]
		if not army.scattered and s.mobile and not s.standby and not s.fought and s.distance>3.:
			s.values[Kind.SUPPORT] = f.contact[i]
		if s.pursuit_target!=Vector2.INF and s.engaged==0 and not s.standby:
			s.values[Kind.PURSUE] = f.enemy_loss*10.
	var bb := runner.blackboard
	bb.stance = Stance.FREE
	bb.near_line = not s.standby and s.members.size()>=3 and (s.engaged>0 or s.distance<4.)
	var stats: TroopStats = s.members[0].man.profile.stats if not s.members.is_empty() else null
	bb.role = stats.role if stats else -1
	bb.mounted = stats != null and stats.is_mounted()
	bb.phase = s.nerve.phase
	bb.covering = s.nerve.covering
	bb.rescue = s.nerve.rescue
	bb.duty = -1
	bb.directed = s.controlled()
	bb.anchor = not s.discipline.is_empty()
	bb.fixed = fixed
	bb.values = s.values
	var assigned: bool = s.mission.owns(s.request, s.revision)
	var continuing: bool = assigned and s.accepted == s.revision and s.action == s.request
	bb.active_order = s.request if continuing else -1
	var status := runner.tick()
	if status!=BT.Status.SUCCESS:
		push_error("分队行为树未返回合法指令")
		return
	s.stance = bb.stance
	s.chosen = bb.index
	s.duty = bb.duty
	var title := s.nerve.label() if bb.action==SAFETY else fixed
	if bb.action==DIRECT:
		title = s.mission.caption()
		if _close(bb,TroopStats.Role.GUARD) and army_plan.shield_wall and s.mission.mode!=Sector.Order.Mode.CHARGE:
			s.stance = Stance.WALL
	elif bb.action==ANCHOR:
		title = s.discipline
	elif bb.action>=0:
		title = Branch.NAMES[bb.action]
		if s.mission.owns(bb.action,s.revision) and s.mission.purpose!=s.mission.Purpose.ORDINARY:
			title = s.mission.PURPOSE_NAMES[s.mission.purpose]
		if bb.action==Kind.WHEEL and not s.mission.departed.is_empty() and s.flank_stage>=s.mission.Leg.TURN: title = "转攻邻队"
		if bb.action==Kind.WHEEL and s.mission.engaged():
			title = "保持接战"
			if s.mission.clash.formed():
				title = "侧翼施压" if s.mission.clash.side_formed() else "正面交锋"
		if bb.action==Kind.WHEEL and s.mission.reviewing(): title = "稳住侧翼"
		if bb.action==Kind.WHEEL and s.mission.ride.active(): title = s.mission.ride.label()
	elif bb.action==DEFAULT:
		title = "预备待命" if s.standby else ("阵前接战" if s.engaged>0 else "随阵推进")
		if s.stance==Stance.WALL: title = "并盾推进"
		if s.stance==Stance.ASSAULT: title = "牵制破阵"
	if bb.action in [DIRECT,Kind.WHEEL,Kind.RELIEF,Kind.MASS] and s.mission.local_control(): title = "局部迎战"
	# 分队每拍决策，军团可能隔拍才评估。拒令由军团完成下一次分配后消费。
	if assigned and bb.action != s.request and bb.action not in [SAFETY, DIRECT, FIXED, ANCHOR]:
		s.rejected = s.request
	# 同一军令从“迂回”转“侧翼施压”时保留出发点与接令时刻。
	var changed_duty: bool = not continuing and bb.action != DIRECT and s.decision != title
	if bb.action!=s.action or changed_duty or s.accepted!=s.revision:
		s.accepted = s.revision
		s.ordered_at = now
		s.start = s.centre
		s.arrived = false
		if bb.action!=FIXED: s.movement_goal = s.centre
		s.orders_issued += 1
	s.action = bb.action
	s.decision = title
