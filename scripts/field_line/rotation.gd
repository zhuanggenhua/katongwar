extends RefCounted
## 主动交班。候选只读同一拍的守军与预备队。军团接受后才绑定双方。
const Sector := preload("res://scripts/field_line/sector.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Phase := Sector.Resolve.Phase
const Front := Sector.Order.Engagement.Front

class Proposal:
	var helper: Sector
	var ward: Sector
	var helper_id := -1
	var ward_id := -1
	var goal := Vector2.INF
	var line := Vector2.INF
	var entry_side := 0.
	var enemy := -1
	var score := 0.
	var eta := 0.
	var window := 0.

static func _free(s: Sector, now: float) -> bool:
	if s.controlled() or s.members.size()<6 or not s.members[0].active: return false
	if s.nerve.unavailable() or s.thrust.is_finite() or s.assigned>=0 or s.column or s.nerve.escort>=0: return false
	return s.request<0 and s.nerve.rotate_after<=now and s.discipline!="护翼" and s.breach_order.is_empty()

static func _worn(s: Sector) -> bool:
	return s.engaged>0 and s.nerve.front_time>=4. and s.nerve.behind<3 and s.members.size()*5<=s.strength*4

static func _ready(s: Sector, now: float) -> bool:
	return s.standby and Pool.available(s,now) and s.nerve.cohesion>=70. and s.nerve.morale>=70.

static func propose(groups: Array[Sector], side: int, plan: Plan, now: float, pitch: float, keep: int, occupied: Array[Vector2] = []) -> Proposal:
	if not plan.resolve.cover or not plan.resolve.rotate or Pool.count(side,groups,now)<=keep: return null
	var spare: Array[int] = []
	var front: Array[int] = []
	for i in groups.size():
		var s := groups[i]
		if s.team!=side: continue
		if s.nerve.replacing: return null
		if not _free(s,now): continue
		if _ready(s,now): spare.append(i)
		elif _worn(s): front.append(i)
	if spare.is_empty(): return null
	var best := INF
	var choice: Proposal
	for i in front:
		var ward := groups[i]
		var enemy := _opponent(ward,groups,pitch)
		if enemy<0: continue
		var line := _line(ward,pitch,enemy)
		# 军团比较战损与士气缺额。候选内部再按靠拢路程和横移成本择近。
		var pressure := 1.-float(ward.members.size())/ward.strength
		pressure += (100.-ward.nerve.morale)/maxf(1.,100.-plan.resolve.withdraw)
		for j in spare:
			var helper := groups[j]
			var delta := (helper.centre-ward.centre)/pitch
			if delta.length()>9. or absf(delta.y)>5. or delta.x*ward.members[0].dir>0.: continue
			var near := 1. if helper.centre.y>=line.y else -1.
			for entry: float in [near,-near]:
				var goal := _meet(line,helper,pitch,entry)
				if occupied.any(func(at: Vector2)->bool: return at.distance_to(goal)<4.*pitch): continue
				if not Pool.can_reach_post(helper,goal,groups,pitch,enemy): continue
				var eta := Pool.arrival(helper,goal)+Pool.lane_cost(helper,goal,groups,pitch)
				var cost := eta+absf(delta.y)*pitch/maxf(.1,helper.members[0].pace)-pressure
				if cost>=best: continue
				best = cost
				choice = Proposal.new()
				choice.helper = helper
				choice.ward = ward
				choice.helper_id = j
				choice.ward_id = i
				choice.enemy = enemy
				choice.line = line
				choice.entry_side = entry
				choice.goal = goal
				choice.score = pressure
				choice.eta = eta
				choice.window = maxf(6.,eta+plan.commitment)
	return choice

static func commit(choice: Proposal, now: float) -> bool:
	if not choice or not _free(choice.helper,now) or not _free(choice.ward,now): return false
	if not _ready(choice.helper,now) or not _worn(choice.ward): return false
	var n := choice.helper.nerve
	n.covering = choice.ward_id
	n.replacing = true
	n.rescue = false
	n.until = now+choice.window
	n.entry_side = choice.entry_side
	n.intercept = choice.goal
	n.handoff_line = choice.line
	n.handoff_enemy = choice.enemy
	n.reason = "准备接替 #%d"%choice.ward_id
	choice.helper.standby = false
	choice.ward.nerve.escort = choice.helper_id
	return true

static func offer(groups: Array[Sector], side: int, plan: Plan, now: float, pitch: float, keep: int) -> void:
	commit(propose(groups,side,plan,now,pitch,keep),now)

# 选敌、交班线和接替兵共用实际交手对象。近敌偏好不能取代尚未落下的挥击。
static func _enemy_id(b: Sector.Field.Foot, groups: Array[Sector] = []) -> int:
	var foe := Front.touching_enemy(b)
	if not foe or foe.giving_way_to(b): return -1
	if not groups.is_empty() and not Front.standing(groups[foe.company]): return -1
	return foe.company

# 取当前防段实际接触最多的在列敌队。交班途中只在原对手退出时接管同段的新对手。
static func _opponent(ward: Sector, groups: Array[Sector], pitch: float, previous: int = -1, line: Vector2 = Vector2.INF) -> int:
	var counts := {}
	var winner := -1
	for b in ward.members:
		var id := _enemy_id(b,groups)
		if id<0: continue
		if b.p.distance_squared_to(ward.centre)>16.*pitch*pitch: continue
		if line.is_finite() and b.p.distance_squared_to(line)>9.*pitch*pitch: continue
		if id==previous: return id
		counts[id] = counts.get(id,0)+1
		if winner<0 or counts[id]>counts[winner]: winner = id
	return winner

static func _line(ward: Sector,pitch: float,enemy: int) -> Vector2:
	var point := Vector2.ZERO
	var n := 0
	for b in ward.members:
		if _enemy_id(b)!=enemy: continue
		if b.p.distance_squared_to(ward.centre)>16.*pitch*pitch: continue
		point += b.p
		n += 1
	return point/n if n>0 else ward.centre

static func _meet(line: Vector2,helper: Sector,pitch: float,entry: float) -> Vector2:
	var depth := maxf(pitch,helper.formation.depth*.5)
	return line+Vector2(-helper.members[0].dir*depth,entry*1.6*pitch)

static func handoff(ward: Sector,helper: Sector,now: float,pitch: float,groups: Array[Sector] = []) -> bool:
	var h := helper.nerve
	if ward.controlled() or helper.controlled() or ward.assigned>=0 or ward.column or ward.request>=0: return false
	if ward.nerve.phase!=Phase.LINE:
		# 原队先撤或溃退，立即改为掩护，不再等它与接替兵对齐。
		h.replacing = false
		h.until = now+6.
		h.handoff_enemy = -1
		if h.handoff_line.is_finite():
			h.intercept = _meet(h.handoff_line,helper,pitch,0.)
		return ward.nerve.phase in [Phase.FALL,Phase.ROUT]
	if ward.nerve.unavailable() or ward.thrust.is_finite(): return false
	var enemy := _opponent(ward,groups,pitch,h.handoff_enemy,h.handoff_line)
	if enemy>=0:
		var line := _line(ward,pitch,enemy)
		if not h.handoff_line.is_finite(): h.handoff_line = line
		else: h.handoff_line = h.handoff_line.move_toward(line,pitch*.55)
		h.handoff_enemy = enemy
	elif not h.handoff_line.is_finite(): return false
	var clear := enemy<0 and ward.nerve.safe>0.
	var dir := ward.members[0].dir
	# 入场侧只管接近路线。队首到了老队后面就开始向交班线合拢，不能一直顶着邻段。
	var remaining := (h.handoff_line.x-helper.centre.x)*dir-helper.formation.depth*.5
	var entry := 0. if clear else h.entry_side*smoothstep(0.,3.*pitch,remaining)
	var aim := _meet(h.handoff_line,helper,pitch,entry)
	h.intercept = h.intercept.move_toward(aim,pitch*.55)
	# 少数脱队的先头兵不足以接管正面，主群必须跟到阵后。
	if helper.centre.distance_to(h.handoff_line)>helper.formation.depth*.5+3.*pitch: return true
	var arrivals := 0
	var fighting := 0
	var centre_covered := false
	for b in helper.members:
		var d := (b.p-h.handoff_line)/pitch
		if not Front.live(b) or absf(d.y)>2.75 or absf(d.x)>1.5: continue
		# 邻段自卫者不能同时占住本段前排。不要求敌人留下来配合轮换。
		var opponent := _enemy_id(b,groups)
		if opponent>=0 and opponent!=h.handoff_enemy: continue
		arrivals += 1
		if absf(d.y)<=1.: centre_covered = true
		if opponent>=0: fighting += 1
	if arrivals<2 or (fighting==0 and (arrivals<3 or not centre_covered)): return true
	h.intercept = h.handoff_line-Vector2(dir*helper.formation.depth*.5,0.)
	ward.nerve.rotate_out(ward,now,pitch)
	ward.nerve.anchor.y -= h.entry_side*2.*pitch
	ward.standby = false
	h.replacing = false
	h.until = now+6.
	h.rotate_after = now+8.
	return true
