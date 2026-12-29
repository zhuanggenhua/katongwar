extends RefCounted
## 军令决定谁要通过。只在有友军挡道的局部临时开列，原队仍保留阵位和目标。
const Sector := preload("res://scripts/field_line/sector.gd")
const Field := Sector.Field
const Book := preload("res://scripts/field_line/doctrine.gd")
const Kind := preload("res://scripts/field_line/branch.gd").Kind

static func _priority(s: Sector) -> int:
	if s.members.is_empty() or s.nerve.phase!=Sector.Resolve.Phase.LINE: return 0
	if s.nerve.covering>=0: return 3
	if not s.mission.owns(s.action,s.revision) or s.mission.engaged(): return 0
	if s.action==Kind.RELIEF: return 3
	if s.action==Kind.MASS: return 2
	if s.action==Kind.WHEEL: return 1
	return 0

static func _free(s: Sector) -> bool:
	if s.controlled() or s.nerve.unavailable() or s.assigned>=0 or s.request>=0: return false
	return not s.column and not s.thrust.is_finite() and s.breach_order.is_empty() and s.discipline.is_empty()

static func arrange(units: Array[Sector], book: Book, pitch: float) -> void:
	var requests: Array[Sector] = []
	for s in units:
		if book.plans[s.team].yield_files and _priority(s)>0: requests.append(s)
	requests.sort_custom(func(a: Sector,b: Sector)->bool: return _priority(a)>_priority(b))
	for s in requests:
		if not s.movement_goal.is_finite() or s.centre.distance_to(s.movement_goal)<pitch: continue
		var axis := s.centre.direction_to(s.movement_goal)
		var across := Vector2(-axis.y,axis.x)
		var owner := s.members[0].company
		for v in s.members:
			if not v.active or v.contact or v.man.swing>=0. or v.intent<Field.Intent.FORM: continue
			# 只为正朝入口行进的前列开路。同向行进的队伍沿用原来的跟随。
			if (v.seat-v.p).dot(axis)<pitch*.5: continue
			for a: Field.Foot in v.near:
				if a.team!=s.team or a.company==owner or a.passage_for>=0 or a.contact: continue
				if not a.active or a.man.hp<=0. or not a.man.deployed or a.man.swing>=0.: continue
				if a.job>=0 or a.duty>=0 or a.intent>=Field.Intent.SEAM or a.filling or a.hook>=0: continue
				var along := (a.p-v.p).dot(axis)/pitch
				if along<.1 or along>2.25 or absf((a.p-v.p).dot(across))>pitch: continue
				if not _free(units[a.company]): continue
				if Vector2(a.man.velocity.x,a.man.velocity.z).dot(axis)>v.pace*.65: continue
				var gap := (a.p-s.centre).dot(across)/pitch
				if absf(gap)>=1.55: continue
				var sign_side := 1. if gap>=0. else -1.
				# 最多让一个肩距。碰撞仍由双方共用的脚点求解器负责。
				a.passage_for = owner
				a.passage_shift = across*sign_side*minf(1.,1.55-absf(gap))*pitch
