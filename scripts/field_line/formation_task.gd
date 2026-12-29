extends RefCounted
## 仅在受命防段或指定敌队前形成接战面。路上的自卫不改变分队目的地。
const Engagement := preload("res://scripts/field_line/engagement.gd")
const LocalEngagement := preload("res://scripts/field_line/local_engagement.gd")
const WHEEL_CONTACT_LIMIT := 5.
const POST_CONTACT_LIMIT := 2.75
const Mounted := preload("res://scripts/field_line/mounted_cycle.gd")
var ride := Mounted.new()
var clash := Engagement.new()
var local := LocalEngagement.new()
var support_mark := -1
const Kind := preload("res://scripts/field_line/branch.gd").Kind
enum Phase { IDLE, MOVE, CONTACT, HOLD, DONE, ABORT, REVIEW, LOCAL }
enum Leg { OUT, PASS, TURN, PRESS }
## 任务来源和执行分支分开。来源只在本次军令有效，复用原有接防、迂回、突击的生命周期。
enum Purpose { ORDINARY, GAP, OTHER_WING, FOLLOW }
const PURPOSE_NAMES := ["", "缺口接防", "对翼侧击", "突击接应"]
var purpose := Purpose.ORDINARY
var lead_id := -1
var phase := Phase.IDLE
var leg := Leg.OUT
var revision := -1
var kind := -1
var contact_at := -INF
var last_touch := -INF
var peak := 0
var side_peak := 0
## 自动迂回的原始指定队、当前被接受的指定队（side_peak）、实际碰到的任一敌队分别计。
## 同一拍按敌队分开统计，不能把分别打到两个敌队的单兵相加。
var original_mark := -1
# 同一军令可能连续换敌，早一支还在撤的敌队不能被当作新拦截者。
var departed := PackedInt32Array()
var original_side_peak := 0
var actual_side_peak := 0
## 指挥拍开始时正在执行的目标，含本拍决定撤离的对手。只有通过接战判定才能计入 side_peak。
var target_side_peak: int = 0
## 外移路标与回切落点分开。近身接触只作本拍的瞄准依据，不授予改令权。
var turn_point: Vector2 = Vector2.INF
## 回切时可改走同一目标的另一个交锋端点，不改变所属战翼。
var other_shoulder := false
var close_mark: int = -1
var close_point: Vector2 = Vector2.INF
## 最长连续双人侧压的首末采样间隔。一次擦边为零秒，仍保留该拍峰值。
var side_duration := 0.
var _side_since := -INF
var interceptor_id := -1
var loss_reason := ""
var threat_left := false
var outcome := ""
var previous_result: Dictionary = {}
var touched := {}
var pivot := Vector2.INF
## 接应的动态行军落点。原军令目标仍用于接敌范围和撤令判断。
var rendezvous := Vector2.INF
## 只给后队确定局部朝向。仍以派令位置决定受命范围和到达。
var supported_edge := Vector2.INF
var facing := Vector2.ZERO
var reason := ""
## 原令受阻时的队心。军团可改派其他入口，不能原地刷新同一条没有进展的路线。
var blocked_from := Vector2.INF
var previous_reason: String = ""
var _blocked := 0.
var _progress := Vector2.INF
var _progress_leg: int = -1

func start(order: int, version: int) -> void:
	if owns(order, version): return
	previous_reason = reason
	if owns(kind, revision):
		previous_reason = "重新下达" if order == kind else "改派新任务"
	if revision>=0:
		# 同一战术拍既可能结令又可能重新受令，只留上一版的标量结果。
		previous_result = {
			"revision":revision, "kind":kind, "purpose":purpose,
			"reason":previous_reason, "outcome":outcome if not outcome.is_empty() else "改令",
			"peak":peak, "side_peak":side_peak, "original_mark":original_mark,
			"original_side_peak":original_side_peak, "actual_side_peak":actual_side_peak,
			"target_side_peak":target_side_peak,
			"side_duration":side_duration,
			"interceptor_id":interceptor_id,
		}
	ride.reset()
	clash.reset()
	support_mark = -1
	kind = order
	purpose = Purpose.ORDINARY
	lead_id = -1
	revision = version
	phase = Phase.MOVE
	leg = Leg.OUT
	supported_edge = Vector2.INF
	pivot = Vector2.INF
	rendezvous = Vector2.INF
	facing = Vector2.ZERO
	contact_at = -INF
	last_touch = -INF
	peak = 0
	side_peak = 0
	original_mark = -1
	departed.clear()
	original_side_peak = 0
	actual_side_peak = 0
	target_side_peak = 0
	turn_point = Vector2.INF
	other_shoulder = false
	close_mark = -1
	close_point = Vector2.INF
	side_duration = 0.
	_side_since = -INF
	interceptor_id = -1
	local.reset()
	loss_reason = ""
	threat_left = false
	outcome = ""
	touched.clear()
	_blocked = 0.
	blocked_from = Vector2.INF
	_progress = Vector2.INF
	_progress_leg = -1
	reason = ""

func finish(why: String,completed := false) -> void:
	ride.reset()
	support_mark = -1
	local.reset()
	clash.reset()
	phase = Phase.DONE if completed else Phase.ABORT
	rendezvous = Vector2.INF
	supported_edge = Vector2.INF
	threat_left = false
	reason = why
	if why=="军令期满":
		outcome = "超时"
	elif why=="被邻队截住，转入自卫":
		outcome = "拦截"
	elif not loss_reason.is_empty() and loss_reason==why:
		outcome = "目标失效"
	else:
		outcome = "完成" if completed else "解除"

func _close(status: String, why: String, completed := false) -> void:
	finish(why,completed)
	outcome = status

func owns(order: int, version: int) -> bool:
	return order>=0 and order==kind and version==revision and phase in [Phase.MOVE,Phase.CONTACT,Phase.HOLD,Phase.REVIEW,Phase.LOCAL]

func local_control() -> bool:
	return phase==Phase.LOCAL

func reviewing() -> bool:
	return phase==Phase.REVIEW

func leave_mark(id: int) -> void:
	if id>=0 and not departed.has(id): departed.append(id)

func resume_flank(s: Variant, now: float) -> void:
	# 只清空上一支敌队的接触段。版本、期限、原始目标和本令峰值不变。
	_resume(s,now)
	last_touch = -INF
	close_point = Vector2.INF
	close_mark = -1
	turn_point = Vector2.INF
	other_shoulder = false

func engaged() -> bool:
	return phase==Phase.CONTACT or phase==Phase.HOLD

func approach(target: Vector2, dir: float, pitch: float) -> Vector2:
	if purpose==Purpose.FOLLOW: return rendezvous if rendezvous.is_finite() and not engaged() else target
	return target + Vector2(dir * pitch * (2.5 if kind == Kind.MASS else .9), 0.)

# 比较两次队心到同一落点的剩余路程，避免目标移近、反向或左右摆动刷新计时。
# 迂回以已下达的当前路标为准。外移时允许远离最终攻击目标。
func _track_leg(centre: Vector2, goal: Vector2, pitch: float, now: float) -> void:
	if _progress_leg != leg or _progress.distance_to(goal) - centre.distance_to(goal) > .55 * pitch:
		_progress_leg = leg
		_progress = centre
		_blocked = now

func _resume(s: Variant, now: float) -> void:
	phase = Phase.MOVE
	local.reset()
	interceptor_id = -1
	clash.reset()
	supported_edge = Vector2.INF
	pivot = Vector2.INF
	rendezvous = Vector2.INF
	facing = Vector2.ZERO
	contact_at = -INF
	if leg == Leg.PRESS: leg = Leg.TURN
	_progress = s.centre
	_blocked = now

# 所有自动阶段共用同一截止拍。离场及失去建制优先保留真实原因，过期后不能再到位或转攻。
func validate_order(s: Variant, now: float) -> bool:
	if not owns(s.request,s.revision): return false
	if s.members.is_empty():
		finish(s.departure())
	elif s.nerve.unavailable():
		finish(s.nerve.label())
	elif now>=s.expiry:
		finish("军令期满")
	else:
		return true
	return false

func observe(s: Variant, now: float, p: float, groups: Array) -> void:
	if not validate_order(s,now): return
	if s.assigned>=0 or s.column or not s.breach_order.is_empty():
		finish("转交优先任务")
		return
	var reach: float = Vector2(s.formation.width, s.formation.depth).length() * .5 + p
	if kind==Kind.WHEEL:
		if s.flank_mark<0 or s.flank_mark>=groups.size() or groups[s.flank_mark].team==s.team:
			_close("目标失效","无有效目标")
			return
		if original_mark<0: original_mark = s.flank_mark
		clash.read(s,groups,now,s.flank_mark)
		_observe_side(s,groups)
		if mounted_flank(s,groups,s.flank_mark,p,now): return
		var mark: Variant = groups[s.flank_mark]
		var lost: bool = not Engagement.Front.standing(mark) or mark.members.size()<4
		if guard_contact(s,groups,s.flank_mark,now):
			if not lost or local.pinned(s.members.size(),clash.formed()) or not LocalEngagement.Access.can_leave(s,groups,s.flank_mark): return
			local.reset()
			interceptor_id = -1
		if reviewing(): return
		if lost:
			# 原接触点只用来识别相邻战段。等军团在下一次评估时决定是否续接。
			_lose_side()
			leave_mark(s.flank_mark)
			phase = Phase.REVIEW
			return
	var goal: Vector2 = s.movement_goal if kind == Kind.WHEEL else approach(s.target, s.members[0].dir, p)
	if phase == Phase.MOVE: _track_leg(s.centre, goal, p, now)
	if kind!=Kind.WHEEL:
		clash.read(s,groups,now,-1,s.target,reach,lead_id if purpose==Purpose.FOLLOW else -1)
		# 接防和增援按阵段收令。已在目标阵段接战的成员不属于途中被截。
		if kind in [Kind.RELIEF,Kind.MASS] and guard_contact(s,groups,-1,now): return
	for id in clash.members: touched[id] = true
	# 越肩前碰到指定队的正面也能接战，侧击仍须由实际接触角度确认。
	if kind==Kind.WHEEL and leg<Leg.TURN and not clash.formed():
		if now-_blocked>2.5: _close("受阻","外线行进受阻")
		return
	if not clash.formed():
		if engaged():
			if kind==Kind.WHEEL: _lose_side()
			if not clash.retained(now): _resume(s, now)
		elif kind!=Kind.WHEEL and _arrived(s.centre,goal,s.target,p):
			s.arrived = true
			if peak>=2:
				_close("接战","接触后接管阵段",true)
			elif purpose==Purpose.FOLLOW and threat_left:
				_close("威胁离开","对手撤离，接管阵段",true)
			else:
				_close("到位","抵达目标阵段",true)
		elif now - _blocked > 3.:
			blocked_from = s.centre
			_close("受阻","接近目标受阻" if s.engaged > 0 else "无法接近")
		return
	_join(s, now, p, clash.point, clash.normal, clash.members.size(), clash.side)

# 自动迂回和玩家点名共用冲程。仅在越肩后接管，保留原军令、目标编号和时限。
func mounted_flank(s: Variant, groups: Array, target: int, pitch: float, now: float) -> bool:
	if not ride.active():
		if leg<Leg.PASS or local_control() or reviewing() or not s.members[0].man.profile.stats.is_mounted(): return false
		if s.members.size()<4 or s.body.count*2<s.strength: return false
		if not Mounted.valid(groups[target]) or not Mounted.on_flank(s,groups[target]): return false
		if not LocalEngagement.Access.clear_path(s,groups,PackedVector2Array([groups[target].centre]),pitch,target): return false
		leg = Leg.TURN
		ride.launch(s,groups[target],target,now)
	var driving := not ride.recovering()
	if driving and clash.formed():
		for id in clash.members: touched[id] = true
		_join(s,now,pitch,clash.point,clash.normal,clash.members.size(),clash.side)
	var result := ride.update(s,groups,now,pitch)
	if not ride.recovering(): return true
	if driving:
		_lose_side()
		resume_flank(s,now)
	else:
		clash.reset()
	if result==Mounted.Result.CONTINUE: return true
	if result==Mounted.Result.READY and ride.can_repeat(s,groups,pitch,now):
		ride.launch(s,groups[target],target,now)
		return true
	var regrouped := result==Mounted.Result.READY
	var why := "骑兵已集结" if regrouped else "骑兵脱离受阻"
	if s.controlled():
		s.mission.secure(ride.anchor if regrouped else s.centre,s.formation.forward,why)
	else:
		_close("集结" if regrouped else "受阻",why,regrouped)
	return true

# 分队可以先停下来迎战，但不能自行换敌。原目标已有接战面时无需重新行军。
func guard_contact(s: Variant, groups: Array, target: int, now: float) -> bool:
	local.read(s,groups,target,clash.members)
	interceptor_id = local.blocker
	if local.pinned(s.members.size(),clash.formed()):
		if not local_control():
			local.since = now
			_lose_side()
			phase = Phase.LOCAL
			if leg==Leg.PRESS: leg = Leg.TURN
		return true
	if local_control() and clash.formed() and (kind!=Kind.WHEEL or groups[target].members.size()>=4):
		phase = Phase.MOVE
		local.reset()
	return local_control()

# 军团已经复核过阵段需求和接应对象，再决定后排是否可以恢复行军。
func review_post(s: Variant, groups: Array, pitch: float, now: float) -> bool:
	if not local_control() or kind not in [Kind.RELIEF,Kind.MASS]: return true
	if now-local.since>=POST_CONTACT_LIMIT: return false
	var at: Vector2 = s.target if kind==Kind.MASS and purpose!=Purpose.FOLLOW else approach(s.target,s.members[0].dir,pitch)
	if local.pinned(s.members.size(),clash.formed()) or not LocalEngagement.Access.can_leave(s,groups): return true
	if not LocalEngagement.Access.clear_path(s,groups,PackedVector2Array([at]),pitch,support_mark): return true
	phase = Phase.MOVE
	local.reset()
	interceptor_id = -1
	_progress = s.centre
	_blocked = now
	return true

func _observe_side(s: Variant, groups: Array) -> void:
	var on_side: Dictionary[int,int] = {}
	close_point = clash.close_point
	close_mark = s.flank_mark if close_point.is_finite() else -1
	for foot in s.members:
		if not foot.contact or not foot.foe or foot.foe.man.hp<=0. or not foot.foe.man.deployed: continue
		var id: int = foot.foe.company
		if id<0 or id>=groups.size(): continue
		if foot.foe.observed_face().dot(foot.foe.p.direction_to(foot.p))>=.5: continue
		on_side[id] = on_side.get(id,0)+1
		actual_side_peak = maxi(actual_side_peak,on_side[id])
		if id==original_mark: original_side_peak = maxi(original_side_peak,on_side[id])
		if id==s.flank_mark: target_side_peak = maxi(target_side_peak,on_side[id])

# 临时落点只管移动。不能在原接应阵段外把到达一个移动路标当成完成军令。
func _arrived(centre: Vector2, goal: Vector2, target: Vector2, pitch: float) -> bool:
	if purpose!=Purpose.FOLLOW: return centre.distance_to(goal)<2.*pitch
	return centre.distance_to(goal)<.85*pitch and centre.distance_to(target)<.85*pitch

func _lose_side() -> void:
	_side_since = -INF
	if phase==Phase.HOLD: phase = Phase.CONTACT

func _join(s: Variant, now: float, p: float, point: Vector2, normal: Vector2, n: int, side: int) -> void:
	if not engaged():
		phase = Phase.CONTACT
		_side_since = -INF
		contact_at = now
		pivot = point
		facing = s.centre.direction_to(s.flank_point) if kind == Kind.WHEEL else Vector2(s.members[0].dir, 0.)
		if kind == Kind.WHEEL: leg = Leg.PRESS
	side_peak = maxi(side_peak, side)
	last_touch = now
	peak = maxi(peak, n)
	pivot = pivot.move_toward(point, .65 * p)
	if normal.length_squared() > .01:
		facing = facing.rotated(clampf(facing.angle_to(normal), -.22, .22))
	var flanking: bool = kind == Kind.WHEEL
	if flanking:
		if clash.side_formed():
			if not is_finite(_side_since): _side_since = now
			side_duration = maxf(side_duration,now-_side_since)
		else:
			_lose_side()
	if ride.active(): return
	var strength: int = s.body.count if s.body.count>0 else s.members.size()
	if n >= mini(4, ceili(strength * .3)) and (not flanking or clash.side_formed()):
		phase = Phase.HOLD
	var held: float = now - contact_at
	var sustained := now-_side_since if flanking else now-clash.since
	if phase == Phase.HOLD and sustained >= 1.5:
		_close("接战","形成接战面",true)
	elif held >= (WHEEL_CONTACT_LIMIT if flanking else POST_CONTACT_LIMIT):
		_close("局部交战","交给局部战线",not flanking or (clash.side_formed() and sustained>=1.5))

# 支点位于前排，整队的目标应落在支点之后，避免所有人争抢同一个敌人的位置。
func contact_goal(centre: Vector2,depth: float,pitch: float) -> Vector2:
	var cross := Vector2(-facing.y,facing.x)
	var slide := clampf((pivot-centre).dot(cross),-.8*pitch,.8*pitch)
	return centre+cross*slide+facing*((pivot-centre).dot(facing)-depth*.5+.3*pitch)
