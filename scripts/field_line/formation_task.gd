extends RefCounted
## 仅在受命防段或指定敌队前形成接战面。路上的自卫不改变分队目的地。
const Kind := preload("res://scripts/field_line/branch.gd").Kind
enum Phase { IDLE, MOVE, CONTACT, HOLD, DONE, ABORT }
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
var original_side_peak := 0
var actual_side_peak := 0
## 指挥拍开始时正在执行的目标，含本拍决定撤离的对手。只有通过接战判定才能计入 side_peak。
var target_side_peak: int = 0
## 外移路标与回切落点分开。近身接触只作本拍的瞄准依据，不授予改令权。
var turn_point: Vector2 = Vector2.INF
var close_mark: int = -1
var close_point: Vector2 = Vector2.INF
## 最长连续双人侧压的首末采样间隔。一次擦边为零秒，仍保留该拍峰值。
var side_duration := 0.
var _side_since := -INF
var interceptor_id := -1
var _blocked_by_others: int = 0
var loss_reason := ""
var threat_left := false
var outcome := ""
var previous_result: Dictionary = {}
var touched := {}
var pivot := Vector2.INF
## 接应的动态行军落点。原军令目标仍用于接敌范围和撤令判断。
var rendezvous := Vector2.INF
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
	kind = order
	purpose = Purpose.ORDINARY
	lead_id = -1
	revision = version
	phase = Phase.MOVE
	leg = Leg.OUT
	pivot = Vector2.INF
	rendezvous = Vector2.INF
	facing = Vector2.ZERO
	contact_at = -INF
	last_touch = -INF
	peak = 0
	side_peak = 0
	original_mark = -1
	original_side_peak = 0
	actual_side_peak = 0
	target_side_peak = 0
	turn_point = Vector2.INF
	close_mark = -1
	close_point = Vector2.INF
	side_duration = 0.
	_side_since = -INF
	interceptor_id = -1
	_blocked_by_others = 0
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
	phase = Phase.DONE if completed else Phase.ABORT
	rendezvous = Vector2.INF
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
	return order>=0 and order==kind and version==revision and phase in [Phase.MOVE,Phase.CONTACT,Phase.HOLD]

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
	pivot = Vector2.INF
	rendezvous = Vector2.INF
	facing = Vector2.ZERO
	contact_at = -INF
	if leg == Leg.PRESS: leg = Leg.TURN
	_progress = s.centre
	_blocked = now

func observe(s: Variant, now: float, p: float, groups: Array) -> void:
	if not owns(s.request,s.revision): return
	if s.members.is_empty():
		finish("分队已离场")
		return
	if s.nerve.unavailable() or s.assigned>=0 or s.column or not s.breach_order.is_empty():
		finish("转交优先任务")
		return
	var reach: float = Vector2(s.formation.width, s.formation.depth).length() * .5 + p
	if kind==Kind.WHEEL:
		if s.flank_mark<0 or s.flank_mark>=groups.size():
			_close("目标失效","无有效目标")
			return
		if original_mark<0: original_mark = s.flank_mark
		_observe_side(s,reach)
		if intercepted(s.members.size()):
			_close("拦截","被邻队截住，转入自卫")
			return
		var mark: Variant = groups[s.flank_mark]
		if mark.nerve.phase!=mark.Resolve.Phase.LINE or mark.members.size()<4:
			# 移动中只由军团决定能否转向邻队，已经打起来的分队不转追。
			if not engaged() and not s.controlled(): return
			_close("目标失效","侧翼目标已脱离战线")
			return
	var goal: Vector2 = s.movement_goal if kind == Kind.WHEEL else approach(s.target, s.members[0].dir, p)
	if phase == Phase.MOVE: _track_leg(s.centre, goal, p, now)
	# 接防和突击使用本队半个阵面加一名近战者的肩距，排除路过其他接战区。
	var point := Vector2.ZERO
	var normal := Vector2.ZERO
	var n := 0
	var side := 0
	var leading := 0
	var shoulder := Vector2.ZERO
	for b in s.members:
		if not b.contact or not b.foe or b.foe.man.hp<=0.: continue
		var toward: Vector2 = b.p.direction_to(b.foe.p)
		if kind==Kind.WHEEL:
			if b.foe.company!=s.flank_mark or not b.foe.man.deployed: continue
			if b.foe.observed_face().dot(-toward)<.5:
				side += 1
				if b.p.distance_to(s.centre)<=reach: leading += 1
				shoulder += b.p
		elif b.p.distance_to(s.target) > reach or b.p.distance_to(s.centre) > reach:
			continue
		point += b.p
		normal += toward
		touched[b.id] = true
		n += 1
	# 接触指定目标侧面的两名先头兵可引导过肩，不要求全队继续穿过接触圈。
	if kind==Kind.WHEEL and leg<Leg.TURN:
		# 目标会自己转向或前出。只有本队主群够得到、确实贴住指定侧面的两名士兵才能改向。
		var passed: bool = leg==Leg.PASS and (shoulder.x/maxi(1,side)-s.flank_point.x)*s.members[0].dir>=-p
		if side<2 or (leading<2 and not passed):
			if s.engaged>=maxi(3,ceili(s.members.size()*.25)):
				_close("拦截","外线遭拦截")
			elif now-_blocked>2.5:
				_close("受阻","外线行进受阻")
			return
	if n < 2:
		if engaged():
			if kind==Kind.WHEEL: _lose_side()
			if now - last_touch > 1.25: _resume(s, now)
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
	_join(s, now, p, point / n, normal, n, side)

func intercepted(strength: int) -> bool:
	return _blocked_by_others>=maxi(3,ceili(strength*.25))

func _observe_side(s: Variant, reach: float) -> void:
	var on_side: Dictionary[int,int] = {}
	var contacts: Dictionary[int,int] = {}
	var most := 0
	interceptor_id = -1
	close_point = Vector2.INF
	close_mark = -1
	_blocked_by_others = 0
	var locked: int = 0
	var nearest: float = INF
	for foot in s.members:
		if not foot.contact or not foot.foe or foot.foe.man.hp<=0. or not foot.foe.man.deployed: continue
		var id: int = foot.foe.company
		if id<0: continue
		if id!=s.flank_mark:
			_blocked_by_others += 1
			contacts[id] = contacts.get(id,0)+1
			if contacts[id]>most:
				most = contacts[id]
				interceptor_id = id
		else: locked += 1
		if foot.foe.observed_face().dot(foot.foe.p.direction_to(foot.p))>=.5: continue
		if id==s.flank_mark:
			# 沿已接触的侧面继续回切。正面单兵对打不能把迂回主力拉回正面。
			var distance: float = foot.p.distance_to(s.centre)
			if distance<=reach and distance<nearest:
				nearest = distance
				close_mark = id
				close_point = foot.foe.p
		on_side[id] = on_side.get(id,0)+1
		actual_side_peak = maxi(actual_side_peak,on_side[id])
		if id==original_mark: original_side_peak = maxi(original_side_peak,on_side[id])
		if id==s.flank_mark: target_side_peak = maxi(target_side_peak,on_side[id])
	# 一人触及指定目标不能盖过主力被截。两人已接住该队时保留原令，其他人仍就近自卫。
	if locked>=2: _blocked_by_others = 0

# 临时落点只管移动。不能在原接应阵段外把到达一个移动路标当成完成军令。
func _arrived(centre: Vector2, goal: Vector2, target: Vector2, pitch: float) -> bool:
	if purpose!=Purpose.FOLLOW: return centre.distance_to(goal)<2.*pitch
	return centre.distance_to(goal)<.85*pitch and centre.distance_to(target)<.85*pitch

func _lose_side() -> void:
	_side_since = -INF
	if phase==Phase.HOLD: phase = Phase.CONTACT

func _join(s: Variant, now: float, p: float, point: Vector2, normal: Vector2, n: int, side: int) -> void:
	if not engaged() or now - last_touch > 1.25:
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
		if side>=2:
			if not is_finite(_side_since): _side_since = now
			side_duration = maxf(side_duration,now-_side_since)
		else:
			_lose_side()
	if n >= mini(4, ceili(s.members.size() * .3)) and (not flanking or side >= 2):
		phase = Phase.HOLD
	var held: float = now - contact_at
	var sustained := now-_side_since if flanking else held
	if phase == Phase.HOLD and sustained >= 1.5:
		_close("接战","形成接战面",true)
	elif held >= (5. if flanking else 2.75):
		_close("局部交战","交给局部战线",not flanking or (side>=2 and sustained>=1.5))

# 支点位于前排，整队的目标应落在支点之后，避免所有人争抢同一个敌人的位置。
func contact_goal(centre: Vector2,depth: float,pitch: float) -> Vector2:
	var cross := Vector2(-facing.y,facing.x)
	var slide := clampf((pivot-centre).dot(cross),-.8*pitch,.8*pitch)
	return centre+cross*slide+facing*((pivot-centre).dot(facing)-depth*.5+.3*pitch)
