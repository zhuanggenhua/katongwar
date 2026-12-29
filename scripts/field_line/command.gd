extends RefCounted
## 双方共用这套规则。命令每四分之一秒评估一次，只下发软目标，不移动角色或改写战斗属性。
const Field := preload("res://scripts/field_line/open_contact.gd")
const Doctrine := preload("res://scripts/field_line/doctrine.gd")
const Rule := preload("res://scripts/field_line/order_rule.gd")
const Sector := preload("res://scripts/field_line/sector.gd")
const Incursion := preload("res://scripts/field_line/incursion.gd")
const Reserve := preload("res://scripts/field_line/reserve.gd")
const Director := preload("res://scripts/field_line/army_director.gd")
const OrdersTree := preload("res://scripts/field_line/formation_tree.gd")
const Seams := preload("res://scripts/field_line/front_seams.gd")
const Relief := preload("res://scripts/field_line/relief.gd")
const Withdrawal := preload("res://scripts/field_line/withdraw_motion.gd")
const MountedMotion := preload("res://scripts/field_line/mounted_motion.gd")
const Motion := preload("res://scripts/field_line/formation_motion.gd")
const Passage := preload("res://scripts/field_line/formation_passage.gd")
const Direct := preload("res://scripts/field_line/direct_motion.gd")
const Mode := Sector.Order.Mode
const Front := Sector.Order.Engagement.Front
const CONTACT_OPENING := 6
var directors: Array[Director] = []
var trees: Array[OrdersTree] = []
var pending := [false,false]
var regroup := preload("res://scripts/field_line/reconstitution.gd").new()
var ranks := preload("res://scripts/field_line/close_ranks.gd").new()
const Thrust := preload("res://scripts/field_line/thrust.gd")
var attacks: Array[Thrust] = [Thrust.new(),Thrust.new()]
var reserves := Reserve.new()
var report := ""
var _engaged := false
const NAMES := ["侧翼转向","封口","正面拦截","重新整队"]
var doctrine: Doctrine
var sections: Array[Sector] = []
var threats: Array[Incursion] = []
# 同一突破结束后，只有再次进入或继续向前推进才能重新触发，不能原地续锁。
var _released: Dictionary[int,Incursion.Exit] = {}
var last := ""
var changed := 0.
var _sides := [[],[]]
var _front := [[],[]]
var _given := {}
var _pitch: float
var _time: float
var last_step: float:
	get: return _time
var _precedence := {}
var _strength := -1

func setup(settings: Doctrine, pitch: float) -> void:
	doctrine = settings.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Doctrine
	_pitch = pitch
	reserves.setup(doctrine,pitch)
	for i in 2: directors.append(Director.new(i,pitch))

func rebuild(team: int) -> void:
	pending[team] = true
	directors[team].reconsider()
	for i in sections.size():
		if sections[i].team==team: trees[i] = OrdersTree.new(doctrine.plans[team])

func add_section(team: int) -> int:
	var section := Sector.new()
	section.team = team
	sections.append(section)
	trees.append(OrdersTree.new(doctrine.plans[team]))
	return sections.size()-1

# 同一个入口负责改派、撤令和解除旧任务的双向引用。失败不改变当前任务。
func issue(id: int, mode: int, enemy: int = -1, point: Vector2 = Vector2.INF, issued_at: float = -1.) -> bool:
	if id<0 or id>=sections.size() or mode<Mode.AUTO or mode>Mode.WITHDRAW: return false
	var s := sections[id]
	if s.members.is_empty() or not s.members[0].active or s.nerve.phase!=Sector.Resolve.Phase.LINE: return false
	var current := s.live_centre()
	if not current.is_finite(): return false
	var axis := s.formation.forward if s.formation.ready else Vector2(s.members[0].dir,0.)
	var targeted: bool = mode in [Mode.ATTACK,Mode.FLANK]
	if targeted:
		if enemy<0 or enemy>=sections.size(): return false
		var mark := sections[enemy]
		if mark.team==s.team or not mark.live_centre().is_finite() or mark.nerve.phase==Sector.Resolve.Phase.LOST: return false
	elif enemy!=-1: return false
	if mode==Mode.WITHDRAW and (not point.is_finite() or (point-current).dot(axis)>=0.): return false
	if mode==Mode.AUTO and not s.controlled(): return false
	_release(id)
	s.revision += 1
	if mode==Mode.AUTO:
		# 单队交回由正常评估接手，不能重置同阵营其他队的任务。
		s.decision = "已交回指挥，等待评估"
		return true
	s.mission.issue(mode,s.revision,issued_at if issued_at>=0. else _time,point if mode==Mode.WITHDRAW else current,axis,enemy)
	if mode==Mode.FLANK:
		var sign_z := -1. if sections[enemy].centre.y<0. else 1.
		s.target = Director.March.outside(sections[enemy],sign_z,_pitch)
		s.flank_mark = enemy
	return true

func _release(id: int) -> void:
	var s := sections[id]
	if s.mission.owns(s.mission.kind,s.revision): s.mission.finish("指挥官改令")
	s.request = -1
	for op in threats:
		if op.tasks.get(s.role)==s: reserves.release(op,s.role)
	attacks[s.team].cancel(s)
	if s.nerve.escort>=0:
		var helper := sections[s.nerve.escort].nerve
		if helper.replacing:
			helper.release_cover()
			s.nerve.escort = -1
	if s.nerve.covering>=0:
		sections[s.nerve.covering].nerve.escort = -1
		s.nerve.release_cover()
	s.column = false
	s.standby = false
	s.post = Vector2.INF
	s.discipline = ""
	s.breach_order = ""
	s.flank_mark = -1
	s.chase_id = -1
	s.pursuit_target = Vector2.INF
	s.assemble_here = false
	s.rejected = -1
	for b in s.members:
		b.job = -1
		b.objective = -1
		b.locked_until = 0.
		b.hook = -1
		b.filling = false
		b.pressing = false

func step(soldiers: Array[Field.Foot], time: float) -> void:
	_time = time
	_given.clear()
	_precedence.clear()
	_strength = -1
	for section in sections: section.members.clear()
	for k in 2:
		_sides[k].clear()
		_front[k].clear()
	for b in soldiers:
		if b.man.hp<=0. or not b.man.deployed: continue
		_sides[b.team].append(b)
		sections[b.company].members.append(b)
		Front.refresh(b)
		b.begin_order()
		if b.contact: _front[b.team].append(b)
	for section in sections:
		section.observe(_sides[1-section.team],_pitch,doctrine.screen_depth)
		if section.engaged>0: section.clear_since = time
	Relief.observe(sections,doctrine,time,_pitch)
	for s in sections:
		s.review_order(time)
		Direct.prepare(s,sections,_pitch,time)
	regroup.combine(sections,threats,doctrine,time,_pitch,_sides)
	var queue: Array[Rule] = []
	for rule in doctrine.rules:
		if not rule.enabled: continue
		var i := 0
		while i<queue.size() and queue[i].priority>=rule.priority: i += 1
		queue.insert(i,rule)
		_precedence[rule.kind] = rule.priority
	# 武器长度不同，任一军先形成有效接触都能开启机动，判据对双方相同。
	if maxi(_front[0].size(),_front[1].size())>=CONTACT_OPENING: _engaged = true
	if _engaged:
		for k in 2: attacks[k].plan(k,sections,_front[1-k],_sides[1-k],doctrine,_pitch,time)
		for attack in attacks: attack.maintain()
	_threats()
	var floors := [0,0]
	for k in 2: floors[k] = Director.Pool.floor_size(doctrine.plans[k],directors[k].front)
	Relief.assign(sections,threats,doctrine,time,_pitch,floors,false)
	var emergency := [Vector2.INF,Vector2.INF]
	var danger := [-INF,-INF]
	for s in sections:
		if s.standby and s.assigned<0 and (s.engaged>0 or (s.request>=0 and s.arrived)): s.standby = false
		reserves.maintain(s,not _engaged or _front[s.team].size()>=2 or not directors[s.team].scattered)
	for op in threats:
		reserves.cover_advance(op,sections)
		var side := 1-op.source.team
		# 低于成队门槛或正在撤离时保留观察与原有盯防，停止全军应急调度。
		if not Front.standing(op.source) or op.source.members.size()<doctrine.minimum_column: continue
		if not op.open_lane and op.phase==Incursion.WATCH: continue
		var priority: float = op.priority / (1.+op.tasks.size())
		if priority>danger[side]:
			danger[side] = priority
			emergency[side] = op.throat
	if doctrine.dispatch:
		for op in threats:
			for rule in queue:
				if rule.kind in [Rule.Kind.SEAL,Rule.Kind.WRAP]: reserves.respond(op,rule,sections,_give,time)
	for s in sections:
		if s.members.is_empty(): continue
		s.mission.observe(s,time,_pitch,sections)
		if s.request>=0 and s.arrived: s.standby = false
		if s.request>=0 and not s.mission.owns(s.request,s.revision):
			s.request = -1
	var ready := [[],[]]
	# 双方看到同一拍开始时的在列兵力，不把先决策一方的新令当成敌军已经到场。
	var roster := Director.Report.deployed(sections)
	for s in sections:
		if s.nerve.phase==Sector.Resolve.Phase.LINE: ready[s.team].append_array(s.members)
	for k in 2:
		directors[k].thrust = attacks[k]
		if pending[k]: directors[k].reconsider()
		directors[k].think(doctrine.plans[k],time,ready[k],ready[1-k],sections,emergency[k],doctrine.dispatch,doctrine.minimum_column,roster)
		attacks[k].advance(_pitch,sections,doctrine,time)
		directors[k].coordinate(doctrine.plans[k],sections,time,doctrine.dispatch)
		pending[k] = false
	regroup.rendezvous(sections,threats,doctrine,_pitch,directors)
	for i in sections.size():
		var s := sections[i]
		if s.members.is_empty():
			s.decision = s.departure()
			s.request = -1
			s.chosen = OrdersTree.FIXED
			s.action = OrdersTree.FIXED
			continue
		var director := directors[s.team]
		trees[i].decide(s,director,_commitment(s),time)
		if s.mission.owns(s.request,s.revision) and s.action!=s.mission.kind:
			s.mission.finish("分队拒绝任务" if s.rejected==s.request else "军令被抢占")
			s.request = -1
		if s.action in [OrdersTree.DIRECT,Director.Kind.WHEEL] and s.mission.ride.active():
			MountedMotion.execute(s,_pitch,time)
		elif s.action==OrdersTree.DIRECT:
			Direct.execute(s,sections,director.front,time)
		elif s.action==OrdersTree.SAFETY:
			Withdrawal.apply(s,_pitch,time)
		elif s.action!=OrdersTree.FIXED:
			Motion.execute(s,director,time)
		if s.action==OrdersTree.DEFAULT and s.ready and not s.standby:
			for rule in queue:
				if rule.kind in [Rule.Kind.TURN,Rule.Kind.RALLY]: _direct(rule,s)
	for director in directors: director.count_orders(sections,time)
	for b in soldiers:
		if b.man.hp<=0. or not b.man.deployed: continue
		if not _given.has(b.id):
			b.job = -1
			b.objective = -1

	ranks.arrange(sections,_pitch,time)
	for k in 2: Seams.cover(_front[k],sections,_pitch,time)
	for s in sections: Seams.regroup(s,_pitch)
	Passage.arrange(sections,doctrine,_pitch)
	for b in soldiers: b.exchanged.clear()

func _commitment(s: Sector) -> String:
	if not s.members[0].active: return "尚未动员"
	if s.assigned>=0: return Reserve.TITLES[s.role]
	if s.column: return "突破纵队"
	if not s.breach_order.is_empty(): return s.breach_order
	return ""

func _threats() -> void:
	report = ""
	var trigger := INF
	var active := {}
	for rule in doctrine.rules:
		if rule.enabled and rule.kind in [Rule.Kind.SEAL,Rule.Kind.WRAP]:
			trigger = minf(trigger,rule.threshold)
	var enabled := trigger<INF
	for i in range(threats.size()-1,-1,-1):
		var op := threats[i]
		var before := op.phase
		op.observe(doctrine,trigger,.25)
		if before!=op.phase:
			report += "%.2f #%d %s %s count=%d depth=%.2f "%[_time,op.company,before,op.phase,op.source.members.size(),op.depth]
		if not enabled or op.phase==Incursion.RELEASE or op.source.nerve.phase==Sector.Resolve.Phase.LOST:
			if enabled and op.phase==Incursion.RELEASE:
				_released[op.company] = op.exit_point()
			reserves.disband(op)
			threats.remove_at(i)
			continue
		for role: int in op.tasks.keys():
			var kind := Rule.Kind.SEAL if role==Reserve.Role.REAR else Rule.Kind.WRAP
			if not doctrine.dispatch or not _precedence.has(kind): reserves.release(op,role)
		reserves.reduce(op,_time)
		active[op.company] = true
	if not enabled:
		_released.clear()
		return
	# 依据原通道和纵队的实际位移解锁。两肩一拍未交锋并不意味着纵队已经退出。
	for id: int in _released.keys():
		var unit := sections[id]
		if unit.members.is_empty() or _released[id].cleared(unit.centre,doctrine,_pitch): _released.erase(id)
	for i in sections.size():
		var squad := sections[i]
		if squad.nerve.unavailable() or squad.standby or squad.members.is_empty() or not squad.members[0].active or active.has(i) or _released.has(i) or not Front.standing(squad): continue
		# 调往本阵的接防队和在外翼机动的队伍，不能被自己的前进速度改派为突击纵队。
		if not squad.discipline.is_empty() or squad.assigned>=0 or squad.request==Director.Kind.WHEEL: continue
		var at := Incursion.crossing(squad,_front[1-squad.team],_pitch,doctrine,_sides)
		if at==Vector2.INF: at = Incursion.entered(squad,_front[1-squad.team],_pitch,doctrine)
		if at==Vector2.INF: continue
		var op := Incursion.new()
		op.begin(i,squad,at,_pitch)
		op.observe(doctrine,trigger,0.)
		threats.append(op)
		report += "%.2f #%d %s at=%s depth=%.1f "%[_time,i,op.phase,at,op.depth]
	threats.sort_custom(func(a: Incursion,b: Incursion)->bool: return a.priority>b.priority)

func dispose() -> void:
	_released.clear()
	for op in threats: reserves.disband(op)
	threats.clear()

func _available(b: Field.Foot, rule: Rule) -> bool:
	if not b.active or _given.has(b.id): return false
	if b.job==rule.kind or b.locked_until<=_time: return true
	return rule.priority>_precedence.get(b.job,-1)

func _direct(rule: Rule, section: Sector) -> void:
	var free: Array[Field.Foot] = []
	for b in section.free:
		if _available(b,rule): free.append(b)
	var slots := section.assemble(rule,_time,_pitch,free)
	if slots.is_empty(): return
	var reason := "邻段敌距 %.1f 身位"%section.distance if rule.kind==Rule.Kind.TURN else "平均离队心 %.1f 身位"%section.dispersion
	for slot in slots:
		var i := _nearest(free,slot,rule.kind)
		if i<0: break
		var b := free[i]
		free.remove_at(i)
		_give(b,rule,slot,section.heading,-1,reason)

func _nearest(pool: Array[Field.Foot], slot: Vector2, kind: int) -> int:
	var best := INF
	var pick := -1
	for i in pool.size():
		var b := pool[i]
		var cost := b.p.distance_squared_to(slot)
		if b.job==kind and b.seat.distance_squared_to(slot)<.12*_pitch*_pitch:
			if b.locked_until>_time or cost<1.44*_pitch*_pitch: return i
		if b.job==kind:
			cost = cost*.78+.22*b.seat.distance_squared_to(slot)-_pitch*_pitch
		if cost<best:
			best = cost
			pick = i
	return pick

func _give(b: Field.Foot,rule: Rule,point: Vector2,axis: Vector2,target: int,reason: String) -> void:
	var owner := sections[b.company]
	if owner.controlled() or owner.nerve.unavailable(): return
	if target>=0 and owner.assigned!=target: return
	if b.job!=rule.kind or b.objective!=target:
		b.locked_until = _time+rule.hold
		if rule.priority>_strength and (_time-changed>1.8 or last.is_empty()):
			_strength = rule.priority
			last = "%s  ·  %s    %s"%["盾剑" if b.team==0 else "战斧",NAMES[rule.kind],reason]
			changed = _time
	b.job = rule.kind
	b.reserve = false
	b.offer(Field.Intent.SPECIAL,point,axis)
	b.objective = target
	_given[b.id] = true
