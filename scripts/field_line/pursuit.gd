extends RefCounted
## 先分配有限的追击席位，再由分队树选择行动。每个目标及周围敌群至多分一队。
const Sector := preload("res://scripts/field_line/sector.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Front := preload("res://scripts/field_line/front_report.gd")
const Phase := Sector.Resolve.Phase
const Kind := Plan.Branch.Kind

static func assign(side: int, troops: Array[Sector], plan: Plan, front: Front, scattered: bool, now: float) -> void:
	var pool: Array[Sector] = []
	var targets: Array[int] = []
	var permits := 0
	for branch in plan.branches:
		if branch.enabled and branch.kind==Kind.PURSUE and front.enemy_loss*10.>=branch.threshold:
			permits = plan.hunters
	for i in troops.size():
		var s := troops[i]
		if s.members.is_empty() or not s.members[0].active: continue
		if s.team!=side:
			if s.nerve.phase!=Phase.LOST and (scattered or (s.engaged<2 and (s.nerve.phase!=Phase.LINE or s.members.size()*2<s.strength))):
				if scattered or not _sheltered(s,troops,front.width): targets.append(i)
			continue
		if s.controlled(): continue
		s.pursuit_target = Vector2.INF
		s.assemble_here = false
		if scattered: s.request = -1
		if s.nerve.unavailable() or s.nerve.escort>=0 or not s.breach_order.is_empty() or s.thrust.is_finite() or s.assigned>=0 or s.column or s.request>=0: continue
		if scattered and s.engaged==0 and s.distance>2.6: s.assemble_here = true
		if s.standby or s.engaged>0 or s.members.size()<5 or s.nerve.cohesion<60. or s.nerve.morale<54.: continue
		if not scattered and (not s.fought or not _supported(s,troops,front.width)): continue
		if s.discipline.is_empty(): pool.append(s)
	for slot in permits:
		var chosen: Sector
		var target := -1
		var best := INF
		for s in pool:
			for id in targets:
				var enemy := troops[id]
				var delta := (enemy.centre-s.centre)/front.width
				if delta.length()<2.5 or (not scattered and delta.length()>11.): continue
				if not scattered:
					if absf(delta.y)>7. or delta.x*front.dir< -1.: continue
					var lead := front.dir*(enemy.centre.x-front.line[front.band(s.centre.y)])/front.width
					if front.joined>=4 and lead>plan.leash+2.: continue
				var cost := delta.length()+absf(delta.y)*.35
				if s.chase_id==id and now<s.chase_until: cost -= 3.
				if cost<best:
					best = cost
					target = id
					chosen = s
		if not chosen: break
		if chosen.chase_id!=target or chosen.chase_until<=now:
			chosen.chase_until = now+2.
		chosen.chase_id = target
		chosen.pursuit_target = troops[target].centre
		chosen.assemble_here = false
		pool.erase(chosen)
		for j in range(targets.size()-1,-1,-1):
			if troops[targets[j]].centre.distance_to(chosen.pursuit_target)<4.*front.width: targets.remove_at(j)

# 局部撤离时只追落单者。敌方仍有成建制的邻队接应时，追击不能把本队带进敌阵。
static func _sheltered(enemy: Sector,troops: Array[Sector],pitch: float) -> bool:
	for other in troops:
		if other!=enemy and other.in_support_range(enemy.centre,enemy.team,pitch): return true
	return false

# 从旁边还能接应本队的友军测量。行进中脱离支援时下次评估即撤销许可。
static func _supported(s: Sector,troops: Array[Sector],pitch: float) -> bool:
	for other in troops:
		if s==other or s.team!=other.team or other.nerve.phase!=Phase.LINE: continue
		if other.members.size()<4 or not other.members[0].active: continue
		if other.centre.distance_to(s.centre)<5.5*pitch: return true
	return false
