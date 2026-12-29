extends RefCounted
## 只从本拍交手者确定自卫阵面。既不存军令副本，也不把拦路者的队心当进攻目标。
const Front := preload("res://scripts/field_line/engagement_front.gd")
const Access := preload("res://scripts/field_line/maneuver_access.gd")
var since := -INF
var blocker := -1
var point := Vector2.INF
var normal := Vector2.ZERO
var blocked := 0
var rear := 0
var _opponents: Dictionary[int,bool] = {}

func reset() -> void:
	since = -INF
	_clear_sample()

func _clear_sample() -> void:
	blocker = -1
	point = Vector2.INF
	normal = Vector2.ZERO
	blocked = 0
	rear = 0
	_opponents.clear()

func read(s: Variant, groups: Array, target: int, on_post: PackedInt32Array) -> void:
	var last := blocker
	_clear_sample()
	var counts: Dictionary[int,int] = {}
	var points: Dictionary[int,Vector2] = {}
	var normals: Dictionary[int,Vector2] = {}
	var most := 0
	for foot: Front.Field.Foot in s.members:
		if not s.body.contains(foot): continue
		if target<0 and on_post.has(foot.id): continue
		var foe := Access.obstacle(foot,groups,target)
		if not foe: continue
		var id := foe.company
		_opponents[foe.id] = true
		# 撤离队的断后者仍能攻击。是否还能集体拦截以当前建制为准，与是否曾被点名无关。
		if not Front.standing(groups[id]): rear += 1
		else: blocked += 1
		counts[id] = counts.get(id,0)+1
		points[id] = points.get(id,Vector2.ZERO)+foot.p
		normals[id] = normals.get(id,Vector2.ZERO)+foot.p.direction_to(foe.p)
		if counts[id]>most or (counts[id]==most and id==last):
			most = counts[id]
			blocker = id
	if most>0:
		point = points[blocker]/most
		normal = normals[blocker].normalized()

func pinned(strength: int, on_target: bool) -> bool:
	# 多人围住一个散兵不构成分队交锋。沿用指定队接战所需的最少独立敌兵数。
	if _opponents.size()<2: return false
	if (blocked+rear)*2>strength: return true
	return not on_target and blocked>=maxi(3,ceili(strength*.25))

func defend(s: Variant, pitch: float, now: float) -> void:
	var axis: Vector2 = normal if not normal.is_zero_approx() else s.formation.forward
	for b in s.members: b.preferred_company = blocker
	s.formation.update(s,pitch,now,axis)
	var goal: Vector2 = s.centre
	# 只让空闲排补在实际交锋面后。失去接触而尚未复核时停在本阵，不追拦截队。
	if point.is_finite() and not axis.is_zero_approx():
		var depth: float = s.formation.depth*.5
		goal += axis*clampf((point-goal).dot(axis)-depth,-pitch,pitch)
	s.formation.order(s,goal,true)
