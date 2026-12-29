extends RefCounted
## 单次军团评估的可调名单、已占位置和各任务的候选。结束后不保存分队引用。
const Sector := preload("res://scripts/field_line/sector.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const March := preload("res://scripts/field_line/flank_march.gd")
const Rotation := preload("res://scripts/field_line/rotation.gd")
const Push := preload("res://scripts/field_line/push_support.gd")
const Thrust := preload("res://scripts/field_line/thrust.gd")
const Guard := preload("res://scripts/field_line/gap_guard.gd")
const ReliefDispatch := preload("res://scripts/field_line/relief_dispatch.gd")
const Kind := Plan.Branch.Kind
const Purpose := Sector.Order.Purpose
enum Mode { HOLD, ATTACK, REPAIR, FLANK }
enum Job { RELIEF, ROTATE, FOLLOW, REAR, WHEEL, MASS, GAP }
const LABELS := ["接防","轮换","先锋接应","后跟","迂回","进攻增援","缺口接防"]

class Bid:
	var job: Job
	var unit: Sector
	var goal: Vector2
	var signal_value: float
	var eta: float
	var score: float
	var route: March
	var exchange: Rotation.Proposal
	var support: Push.Proposal
	var guard: Guard.Proposal

var side: int
var now: float
var front: Front
var plan: Plan
var units: Array[Sector]
var available: Array[Sector] = []
var occupied: Array[Vector2] = []
var _cover_posts: Dictionary[int,Sector] = {}
var minimum: int
var dispatch: bool
var defenders := 0
var attackers := 0
var wheels := 0
var wing := -1
var following := false
var mode: int
var lane: int
var emergency := Vector2.INF
var contracting := false
var awarded: Array[Dictionary] = []
var _best: Bid
var _rear: Thrust
var _relief: ReliefDispatch

func _init(team: int, report: Front, policy: Plan, troops: Array[Sector], time: float, enabled: bool, size: int) -> void:
	side = team
	front = report
	plan = policy
	units = troops
	now = time
	dispatch = enabled
	minimum = size

# 突破、拦截和撤退掩护独立执行，每拍从现役队伍重建入口占用。
func reserve_posts(attack: Thrust) -> void:
	if attack and attack.company and attack.support:
		_claim_rear(attack)
	for s in units:
		if s.team!=side or s.controlled() or s.members.is_empty(): continue
		if s.nerve.covering>=0 and s.nerve.intercept.is_finite(): _reserve_cover(s,s.nerve.intercept)
		if s.assigned>=0 and s.movement_goal.is_finite(): occupied.append(s.movement_goal)

func register(s: Sector) -> void:
	if s.request==Kind.WHEEL:
		wheels += 1
		occupied.append(s.target)
		wing = 0 if s.target.y<0. else 4
		front.flank = front.band(s.target.y)
	elif s.request==Kind.RELIEF:
		# 途中被截仍归原令管，不能再调；但它尚未守住入口，允许另一队接防。
		if not emergency.is_finite() and ReliefDispatch.intercepted(s,units,front): return
		occupied.append(s.target)
		if not emergency.is_finite() or s.target.distance_to(emergency)<8.*front.width:
			defenders += 1
	elif s.request==Kind.MASS:
		occupied.append(s.target)
		attackers += 1
		if s.mission.purpose==Purpose.FOLLOW: following = true

func _claim_rear(attack: Thrust) -> void:
	occupied.append(attack.company.thrust)
	occupied.append(attack.rear_anchor(front.width))

func _reserve_cover(s: Sector, point: Vector2) -> void:
	_cover_posts[occupied.size()] = s
	occupied.append(point)

func _claimed(at: Vector2, rear := false) -> bool:
	for i in occupied.size():
		var goal := occupied[i]
		if goal.distance_squared_to(at)>=16.*front.width*front.width: continue
		# 掩护队的预订仍独占本入口。邻列尚未赶到的掩护队无法替穿插队守住后路。
		if rear and _cover_posts.has(i) and not front.in_post(goal,at):
			if _cover_posts[i].centre.distance_to(at)>=4.*front.width: continue
		return true
	return false

# 尽早抵达的收益按本军承诺期折算。普通增援只在主攻方向有需求时参与比较。
func _offer(job: Job, s: Sector, goal: Vector2, value: float, preference: float, eta: float = -1.) -> Bid:
	if preference<=0. or not available.has(s): return null
	if eta<0.: eta = Pool.arrival(s,goal)
	var score := preference*plan.commitment/(plan.commitment+eta)
	if _best and score<=_best.score: return null
	var item := Bid.new()
	item.job = job
	item.unit = s
	item.goal = goal
	item.signal_value = value
	item.eta = eta
	item.score = score
	_best = item
	return item

func _request_line(defend: bool, reserves: int) -> void:
	var urgent := emergency.is_finite()
	var repair := mode==Mode.REPAIR
	if defend and defenders>=(3 if repair else 1): return
	if not defend and (mode!=Mode.ATTACK or attackers>=2): return
	var band := (lane if repair else front.danger) if defend else lane
	if urgent: band = front.band(emergency.y)
	var kind := Kind.RELIEF if defend else Kind.MASS
	var signal_value := front.pressure[band]+(5. if urgent else 0.) if defend else front.advantage[band]+front.enemy_loss
	var gate := Pool.threshold(plan,kind)
	if signal_value<gate or (defend and not repair and signal_value<1.): return
	if not defend and front.hostiles[band]==0: return
	var keep := Pool.floor_size(plan,front) if defend else Pool.target_size(plan,front)
	var aim := emergency if urgent else front.point(band)
	var weight := plan.weights[Mode.REPAIR if defend else Mode.ATTACK]
	if weight<=0.: return
	var demand := weight*signal_value/maxf(.01,gate)
	var promised := 0
	if defend and not urgent:
		if not _relief: _relief = ReliefDispatch.new(front,aim)
		promised = _relief.inbound(units,side,front,now)
	# 已在路上的前排占据阵段宽度。中心已补齐时仅比较两侧仍有敌人的位置。
	for i in 3:
		var offset := 0. if i==0 else (-1. if i==1 else 1.)
		var post := aim+Vector2.DOWN*offset*Front.POST_SPAN*front.width
		if not urgent: post = front.local_line(post)
		var required := _relief.need(i,promised) if defend and not urgent else front.local_need(post,defend)
		if required<=0. and not (urgent and defend and i==0): continue
		if defend: post.x -= front.dir*front.width*1.5
		if _claimed(post): continue
		var goal := post+Vector2(front.dir*front.width*(.9 if defend else 2.5),0.)
		for s in available:
			if s.rejected==kind or (s.standby and (not dispatch or reserves<=keep or urgent)): continue
			var travel := (post-s.centre)/front.width
			if absf(travel.y)>(14. if front.loss>=.5 and not urgent else 21.): continue
			if contracting and absf(travel.y)>8.: continue
			if defend and not repair and not Pool.local_reach(travel): continue
			if not Pool.requires_move(s,goal,post,kind,front.width,now,urgent): continue
			# 进攻只检查到受命接战面。前压落点在敌阵内，守住该处的对手正是本次进攻目标。
			if not urgent and not Pool.can_reach_post(s,goal if defend else post,units,front.width): continue
			var eta := Pool.travel_time(s,goal,units,front.width)
			var cost := Pool.exposure(s,front,band)
			if s.standby: cost += .2
			# 保留原战术表的修补优先级，普通接防先有缺额才参与比较。
			var priority := demand*required/(1.+cost)
			if defend:
				priority = demand*(1.+required)/(1.+cost)
				if i==0: priority *= 1.2
				if not urgent: _relief.option(s,post,eta,priority)
			_offer(Job.RELIEF if defend else Job.MASS,s,post,signal_value,priority,eta)

func _gap() -> Guard.Proposal:
	if not plan.guard_lane or defenders>=2 or plan.weights[Mode.REPAIR]<=0.: return null
	return Guard.propose(side,available,units,front,plan,now,minimum,occupied)

func restock() -> void:
	# 空缺已有敌队压入时，不能先把能拦住它的机动队转入最低留守名额。
	var g := _gap()
	Pool.restock(side,units,front,plan,now,g.helper if g else null)

func _request_gap() -> void:
	var g := _gap()
	if not g: return
	var value := (g.pressure+5.)*plan.weights[Mode.REPAIR]/maxf(.01,Pool.threshold(plan,Kind.RELIEF))
	var bid := _offer(Job.GAP,g.helper,g.goal,g.pressure,value)
	if bid: bid.guard = g

func _request_exchange(keep: int) -> void:
	var exchange := Rotation.propose(units,side,plan,now,front.width,keep,occupied)
	if not exchange: return
	var benefit := exchange.score*plan.weights[Mode.REPAIR]
	var bid := _offer(Job.ROTATE,exchange.helper,exchange.goal,exchange.score,benefit,exchange.eta)
	if bid: bid.exchange = exchange

func _request_support() -> void:
	if not plan.support_push or following or plan.weights[Mode.ATTACK]<=0.: return
	var p := Push.propose(side,available,units,front,plan,now,minimum,occupied)
	if not p: return
	var demand := p.score*plan.weights[Mode.ATTACK]/maxf(.01,Pool.threshold(plan,Kind.MASS))
	var bid := _offer(Job.FOLLOW,p.helper,p.goal,p.score,demand,p.eta)
	if bid: bid.support = p

func _request_rear(surplus: bool) -> void:
	if not _rear or not _rear.company: return
	var goal := _rear.company.thrust
	var anchor := _rear.rear_anchor(front.width)
	if _claimed(goal,true) or _claimed(anchor,true): return
	var helper := _rear.propose(units,available,front.width,surplus)
	if not helper: return
	if _rear.guarded_by_others(units,helper,front.width): return
	var eta := Pool.travel_time(helper,anchor,units,front.width)
	if not _rear.can_arrive(now,eta): return
	var depth := (_rear.company.centre.x-goal.x)*front.dir/front.width
	var urgency := 1.+clampf(depth/plan.leash,0.,1.)
	_offer(Job.REAR,helper,goal,urgency,plan.weights[Mode.ATTACK]*urgency,eta)

func _request_wing(route: March) -> void:
	if wheels>=2 or (wheels==1 and not plan.second_flank): return
	if mode==Mode.REPAIR and (defenders==0 or wheels>0): return
	route.scan(side,available,units,front,plan,now,wing,occupied,wheels==0 and mode==Mode.FLANK)
	if not route.can_assign(available,front,wheels==0 and mode==Mode.FLANK): return
	if _claimed(route.goal): return
	var benefit := route.opportunity*plan.weights[Mode.FLANK]/maxf(.01,Pool.threshold(plan,Kind.WHEEL))
	var bid := _offer(Job.WHEEL,route.candidate,route.goal,route.opportunity,benefit,route.eta)
	if bid: bid.route = route

func _commit(item: Bid) -> bool:
	var s := item.unit
	match item.job:
		Job.GAP:
			Guard.commit(item.guard,now)
		Job.WHEEL:
			if not item.route.assign(available,units,front,plan,now,wheels==0 and mode==Mode.FLANK): return false
			if wheels>0: s.mission.purpose = Purpose.OTHER_WING
		Job.ROTATE:
			if not Rotation.commit(item.exchange,now): return false
			available.erase(item.exchange.ward)
			_reserve_cover(s,item.goal)
		Job.REAR:
			_rear.commit(s)
			_claim_rear(_rear)
		Job.FOLLOW:
			Push.commit(item.support,plan,now)
		Job.RELIEF,Job.MASS:
			s.revision += 1
			s.request = Kind.RELIEF if item.job==Job.RELIEF else Kind.MASS
			s.mandate = item.signal_value
			s.target = item.goal
			s.expiry = now+clampf(item.eta+plan.commitment,4.,32.)
	if s.request>=0: register(s)
	available.erase(s)
	awarded.append({"unit":units.find(s),"task":LABELS[item.job],"eta":item.eta,"score":item.score,"band":front.band(item.goal.y)})
	if item.job==Job.RELIEF and _relief: _relief.accept(s,awarded.back())
	return true

# 每次只批准一个最高可用请求。批准后用剩余可调人数、未占入口和剩余需求重新配对。
func resolve(strategy: int, sector: int, breach: Vector2, shrink: bool, attack: Thrust, primary: March, secondary: March) -> void:
	mode = strategy
	lane = sector
	emergency = breach
	contracting = shrink
	_rear = attack
	_relief = null
	var keep := Pool.floor_size(plan,front)
	while not available.is_empty():
		_best = null
		var reserves := 0
		for squad in available:
			if squad.standby: reserves += 1
		_request_line(true,reserves)
		if dispatch and reserves>keep: _request_exchange(keep)
		if not emergency.is_finite():
			if dispatch:
				_request_gap()
				_request_rear(reserves>keep)
				if mode!=Mode.REPAIR: _request_support()
			_request_wing(primary if wheels==0 else secondary)
			_request_line(false,reserves)
		if not _best: break
		if not _commit(_best):
			push_error("候选分队在同一次分配中失效")
			break
	if _relief: _relief.pair(front,plan,now)
