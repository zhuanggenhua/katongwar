extends RefCounted
## 新任务出发前的抽身与净宽检查。只读本拍脚点，不接管军令或改写行进路线。
const Front := preload("res://scripts/field_line/engagement_front.gd")
const Shape := preload("res://scripts/field_line/formation_shape.gd")

static func obstacle(foot: Front.Field.Foot, groups: Array, intended: int) -> Front.Field.Foot:
	if not Front.live(foot): return null
	var foe := Front.opponent(foot)
	if foe and _other(foot,foe,groups,intended) and Front.standing(groups[foe.company]): return foe
	# 自己在向受命敌队出手时，也可能正被另一队从侧面攻击。不能只凭附近有人判定被缠住。
	for near: Front.Field.Foot in foot.near:
		if near.team==foot.team or not Front.Field._threatening(near,foot) or not Front.live(near): continue
		if not _other(foot,near,groups,intended) or not Front.standing(groups[near.company]): continue
		if foot.p.distance_squared_to(near.p)<=near.man.melee_reach()**2: return near
	return foe if foe and _other(foot,foe,groups,intended) else null

static func _other(foot: Front.Field.Foot, foe: Front.Field.Foot, groups: Array, intended: int) -> bool:
	if foe.team==foot.team or foe.company==intended or foe.giving_way_to(foot): return false
	return foe.company>=0 and foe.company<groups.size() and groups[foe.company].body.contains(foe)

static func can_leave(s: Variant, groups: Array, intended: int = -1) -> bool:
	if s.members.is_empty(): return false
	for foot: Front.Field.Foot in s.members:
		if not s.body.contains(foot): continue
		var foe := obstacle(foot,groups,intended)
		if foe and Front.standing(groups[foe.company]): return false
	return true

static func clear_path(s: Variant, groups: Array, waypoints: PackedVector2Array, pitch: float, intended: int = -1) -> bool:
	if s.members.is_empty() or pitch<=0. or not is_finite(pitch): return false
	var count: int = s.body.count if s.body.count>0 else s.members.size()
	var files := Shape.frontage(count,s.wing)
	var extent := Shape.extent(count,files,pitch)
	var half := (extent.y+pitch)*.5
	# 净宽至少能通过主体的过半列。相邻路线段不合并统计敌人。
	var required := Shape.extent(count,(files>>1)+1,pitch).y+pitch
	var start: Vector2 = s.centre
	if not start.is_finite(): return false
	var remaining := 0.
	for point in waypoints:
		if not point.is_finite(): return false
		remaining += start.distance_to(point)
		start = point
	start = s.centre
	# 目的地可在接战面上。只从整条路线末端扣除前排到队心的距离与一个肩距。
	remaining -= extent.x*.5+pitch
	for point in waypoints:
		var length := start.distance_to(point)
		if remaining<=0.: break
		if length>0.:
			var points := _obstacles(s.team,groups,intended,start,point,remaining,half+pitch*.5)
			if _closed(points,pitch,half,required): return false
		remaining -= length
		start = point
	return true

static func _obstacles(team: int, groups: Array, intended: int, start: Vector2, end: Vector2, remaining: float, reach: float) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var axis := start.direction_to(end)
	var length := start.distance_to(end)
	for i in groups.size():
		var enemy: Variant = groups[i]
		if i==intended or enemy.team==team or not Front.standing(enemy): continue
		for b: Front.Field.Foot in enemy.members:
			var delta := b.p-start
			var along := axis.dot(delta)
			if along<=0. or along>length or along>=remaining or is_equal_approx(along,remaining): continue
			var across := axis.cross(delta)
			if absf(across)>=reach or b.yielding: continue
			if Front.live(b) and enemy.body.contains(b): points.append(Vector2(along,across))
	return points

# 只在同一横截面合并肩宽。不同纵深的零星敌兵不能拼成一道拦截线。
static func _closed(points: Array[Vector2], pitch: float, half: float, required: float) -> bool:
	if points.size()<2: return false
	var radius := pitch*.5
	points.sort()
	for i in range(points.size()-1):
		if i>0 and points[i].x==points[i-1].x: continue
		if points[i+1].x-points[i].x>=pitch: continue
		var offsets := PackedFloat32Array()
		for j in range(i,points.size()):
			if points[j].x-points[i].x>=pitch: break
			offsets.append(points[j].y)
		offsets.sort()
		var edge := -half
		var widest := 0.
		for offset in offsets:
			widest = maxf(widest,offset-radius-edge)
			edge = maxf(edge,offset+radius)
		if maxf(widest,half-edge)<required: return true
	return false
