extends RefCounted
## 两军使用同一组候选战术，目标来自当前战况。军团仅分配方向和兵力预算。
const Line := preload("res://scripts/field_line/line_control.gd")
const Pursuit := preload("res://scripts/field_line/pursuit.gd")
const Report := preload("res://scripts/field_line/front_report.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Sector := preload("res://scripts/field_line/sector.gd")
const Branch := Plan.Branch
const Kind := Branch.Kind
const Allocation := preload("res://scripts/field_line/army_allocation.gd")
const Mode := Allocation.Mode
var thrust: Allocation.Thrust
var allocations: Array[Dictionary] = []
const NAMES := ["稳住阵线","集中进攻","增援薄弱段","侧翼迂回"]
const March := preload("res://scripts/field_line/flank_march.gd")
const GapGuard := preload("res://scripts/field_line/gap_guard.gd")
const PushSupport := preload("res://scripts/field_line/push_support.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Purpose := Sector.Order.Purpose
var march := March.new()
var other_wing := March.new()
var front := Report.new()
var recovery := preload("res://scripts/field_line/front_recovery.gd").new()
var team: int
var scores := PackedFloat32Array([0.,0.,0.,0.])
var mode := -1
var lane := 2
var title := "观察阵线"
var reason := ""
var chasing := 0
var checking := 0
var spare := 0
var sent := 0
var changed := -INF
var orders := 0
var held_until := 0.
var scattered := false
var _next := 0.
var _wheel := 0
var _fresh_wing := 0
var _hot := false
var _forced := false
var _pitch: float
var _breach := Vector2.INF

func _init(side: int, pitch: float) -> void:
	team = side
	_pitch = pitch

func reconsider() -> void:
	_next = 0.
	_forced = true

func think(plan: Plan, time: float, own: Array, enemy: Array, units: Array[Sector], breach: Vector2, dispatch: bool, minimum: int, roster := PackedByteArray()) -> void:
	var emergency := breach!=Vector2.INF
	if time<_next and breach==_breach: return
	var new_threat := emergency and (not _hot or _breach.distance_to(breach)>4.*_pitch)
	allocations = []
	_breach = breach
	_next = time+.5
	front.read(own,enemy,1. if team==0 else -1.,_pitch,units,team,roster)
	# 系统门槛与成队突破共用，任一阵段仍有成队敌兵便继续正常会战。
	var dispersed: bool = front.enemy_capable<2*minimum and Array(front.hostiles).max()<minimum
	var last_group := front.enemy_capable<2*minimum and front.own_count>=8*front.enemy_capable
	scattered = (dispersed or last_group) and front.own_count>=4*front.enemy_capable
	if scattered:
		for s in units:
			if s.team!=team or s.controlled(): continue
			s.rejected = -1
			if s.request>=0:
				s.mission.finish("敌军已失去组织")
				s.request = -1
		_hot = false
		_forced = false
		scores.fill(0.)
		scores[Mode.HOLD] = plan.weights[0]
		mode = Mode.HOLD
		held_until = 0.
		title = "整队 · 就近追击"
		reason = "敌军在列 %d 人，含待集结共 %d 人"%[front.enemy_count,front.enemy_capable]
		return
	var frame := Allocation.new(team,front,plan,units,time,dispatch,minimum)
	frame.emergency = breach
	frame.reserve_posts(thrust)
	for s in units:
		if s.team!=team or s.controlled() or s.members.is_empty(): continue
		if s.nerve.unavailable():
			if s.request>=0: s.mission.finish(s.nerve.label())
			s.request = -1
			continue
		var cause := ""
		if s.thrust.is_finite() or s.assigned>=0: cause = "转交突破战术"
		elif not dispatch and s.standby: cause = "停止预备队调度"
		# 只收回仍在本段行军、能够回援的普通命令。已交战和远翼任务仍由原分队完成。
		var recall := new_threat and s.request>=0 and s.request!=Kind.RELIEF
		var nearby := emergency and absf(s.centre.y-breach.y)<=10.*_pitch
		recall = recall and not s.mission.engaged() and not s.mission.local_control() and s.engaged==0 and nearby
		if s.rejected>=0: cause = "分队拒绝任务"
		elif nearby and s.mission.reviewing(): cause = "侧翼目标已撤，交回军团应急"
		elif recall and (s.request!=Kind.WHEEL or s.flank_stage==0): cause = "召回处理突破"
		elif s.request==Kind.WHEEL and not March.track(s,units,front,time): cause = s.mission.loss_reason
		elif s.request==Kind.MASS and s.mission.purpose==Purpose.FOLLOW and PushSupport.released(s,units,front):
			cause = s.mission.loss_reason
		if s.request==Kind.RELIEF and (not emergency or s.target.distance_to(breach)>8.*_pitch) and not s.mission.engaged():
			var band := front.band(s.target.y)
			if s.mission.purpose==Purpose.GAP and GapGuard.cleared(s,units,front):
				cause = "缺口威胁已撤离"
			elif front.contact[band]==0 and front.hostiles[band]<3 and time-s.ordered_at>=1.:
				cause = "接防区域已安全"
			elif front.contact[band]>=2 and s.mission.purpose!=Purpose.GAP:
				var anchor := front.local_line(Vector2(front.line[band],s.target.y))
				s.target.x = move_toward(s.target.x,anchor.x-front.dir*_pitch*1.5,_pitch)
		if time>=s.expiry and cause.is_empty(): cause = "军令期满"
		if s.request>=0 and cause.is_empty() and not s.mission.review_post(s,units,_pitch,time):
			cause = "被邻队截住，转入自卫"
		if s.request>=0 and not cause.is_empty():
			s.mission.finish(cause)
			s.request = -1
		if s.request>=0:
			frame.register(s)
		elif Pool.available(s,time) and (dispatch or not s.standby):
			frame.available.append(s)
	_wheel = frame.wheels
	_fresh_wing = 0
	var mobiles := _wheel
	if _wheel==0 and not emergency:
		march.scan(team,frame.available,units,front,plan,time,-1,frame.occupied,true)
		if march.candidate:
			front.flank = march.band
			mobiles = 1
			if march.candidate.wing and not march.candidate.fought: _fresh_wing = 1
	_decide(plan,time,emergency,breach,mobiles)
	_hot = emergency
	_forced = false
	if front.enemy_count>0 and (front.joined>=4 or front.loss>.18):
		if dispatch and not emergency: frame.restock()
		frame.resolve(mode,lane,breach,recovery.contracting,thrust,march,other_wing)
		allocations = frame.awarded
	# 分队拒令反馈保留到军团实际读取，不能被中间的分队帧提前清掉。
	for s in units:
		if s.team==team: s.rejected = -1

func coordinate(plan: Plan, units: Array[Sector], time: float, dispatch := true) -> void:
	Line.prepare(team,units,front,plan,scattered)
	recovery.apply(team,units,front,plan,time,scattered,dispatch)
	Pursuit.assign(team,units,plan,front,scattered,time)
	Line.screen(team,units,front,scattered)

func count_orders(units: Array[Sector], now: float) -> void:
	spare = Pool.count(team,units,now)
	sent = 0
	chasing = 0
	checking = 0
	for s in units:
		if s.team!=team or s.controlled() or s.members.is_empty() or not s.members[0].active: continue
		if s.action==Kind.PURSUE: chasing += 1
		if not s.discipline.is_empty(): checking += 1
		if not s.breach_order.is_empty() or s.nerve.covering>=0 or s.thrust.is_finite() or s.assigned>=0 or (s.request>=0 and s.action==s.request): sent += 1

func _decide(plan: Plan, time: float, emergency: bool, breach: Vector2, mobiles: int) -> void:
	var danger := front.pressure[front.danger]
	var margin := clampf(float(front.own_count-front.enemy_count)/90.,-2.,2.)
	var opening := front.advantage[front.opening]
	var wing := front.advantage[front.flank]
	var contact := minf(1.,front.joined/20.)
	# 四项全关时按默认守势计分，结阵仍由分队树按本方开关和阈值决定。
	var hold_weight := 1. if plan.weights.count(0.)==plan.weights.size() else plan.weights[Mode.HOLD]
	scores[Mode.HOLD] = hold_weight*(2.25-.55*contact+front.loss-.4*margin)
	scores[Mode.ATTACK] = plan.weights[1]*maxf(.1,1.32+opening+.55*margin+front.enemy_loss)
	scores[Mode.REPAIR] = plan.weights[2]*(.35+danger*1.45+(5. if emergency else 0.))
	scores[Mode.FLANK] = plan.weights[3]*(.4+wing*.8+contact+minf(.7,mobiles*.2)+minf(1.6,.9*_fresh_wing)) if mobiles>0 else 0.
	var candidate := scores.find(Array(scores).max())
	if Array(scores).max()<=0.: candidate = Mode.HOLD
	# 进入或解除应急时立即复评，解除后不再沿用紧急补防的最短保持期。
	var reassess := emergency and (not _hot or front.band(breach.y)!=lane)
	if _hot and not emergency and mode==Mode.REPAIR: reassess = true
	if mode>=0 and not _forced and not reassess:
		if time-changed<plan.commitment and scores[mode]>0.: candidate = mode
		if candidate!=mode and scores[candidate]<scores[mode]+plan.switch_margin and scores[mode]>0.:
			candidate = mode
	var target := 2
	match candidate:
		Mode.REPAIR: target = front.band(breach.y) if emergency else front.danger
		Mode.ATTACK: target = front.opening
		Mode.FLANK: target = front.flank
	if mode==candidate and not reassess and not _forced:
		if time-changed<plan.commitment: target = lane
		elif mode==Mode.FLANK and (_wheel>0 or (_fresh_wing==0 and front.advantage[target]<front.advantage[lane]+.45)): target = lane
		elif mode==Mode.ATTACK and front.advantage[target]<front.advantage[lane]+.35: target = lane
	if mode!=candidate or target!=lane:
		changed = time
		orders += 1
	held_until = changed+plan.commitment if scores[candidate]<Array(scores).max() else 0.
	mode = candidate
	lane = target
	title = NAMES[mode]+(" · "+Report.NAMES[lane] if mode!=Mode.HOLD else "")
	reason = ["主阵接敌 %d 人，己方减员 %.0f%%"%[front.joined,front.loss*100.],
		"目标段优势 %.1f，敌军减员 %.0f%%"%[front.advantage[lane],front.enemy_loss*100.],
		"发现成队突破" if emergency else "防段压力 %.1f，接敌 %d 人"%[front.pressure[lane],front.contact[lane]],
		"外翼优势 %.1f，可机动 %d 队"%[front.advantage[lane],mobiles]][mode]
