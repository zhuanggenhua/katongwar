extends RefCounted
## 机动分队的集合地点。只在退出冲锋或原退路失效时选点，行进中不追随敌方队心。
const Front := preload("res://scripts/field_line/engagement_front.gd")
const Access := preload("res://scripts/field_line/maneuver_access.gd")

static func choose(s: Variant, groups: Array, axis: Vector2, through: bool, distance: float, pitch: float) -> Vector2:
	var origin: Vector2 = s.centre
	var exit := axis if through else -axis
	var best := Vector2.INF
	var best_cost := INF
	for turn: float in [0., PI/4., -PI/4., PI/2., -PI/2.]:
		var dir := exit.rotated(turn)
		var point := origin+dir*distance
		# 目标本身参与检测，堵在阵前时不允许把集合点选到阵后。
		if not Access.clear_path(s,groups,PackedVector2Array([point]),pitch): continue
		var cost := absf(turn) + _crowding(s,groups,point,pitch)
		if cost<best_cost:
			best_cost = cost
			best = point
	return best

static func _crowding(s: Variant, groups: Array, point: Vector2, pitch: float) -> float:
	var cost := 0.
	var radius := .5*Vector2(s.formation.width,s.formation.depth).length()+pitch
	for group in groups:
		if group==s: continue
		var friendly: bool = s.team==group.team
		for b: Front.Field.Foot in group.members:
			if not Front.live(b): continue
			var gap := point.distance_to(b.p)-radius
			if gap<0.: return INF
			if not friendly:
				if gap<b.man.melee_reach(): return INF
				cost += maxf(0.,3.-gap/pitch)
			elif b.screening and b.seat.distance_to(point)<radius:
				cost += 1.
	return cost

static func gathered(s: Variant, point: Vector2, pitch: float, share: float) -> bool:
	if not point.is_finite() or s.engaged>0 or s.centre.distance_to(point)>pitch*1.5: return false
	var needed := ceili(s.members.size()*share)
	if s.body.count<needed: return false
	var radius := .5*Vector2(s.formation.width,s.formation.depth).length()+pitch
	var near := 0
	for b: Front.Field.Foot in s.members:
		if s.body.contains(b) and b.p.distance_to(point)<=radius: near += 1
	return near>=needed
