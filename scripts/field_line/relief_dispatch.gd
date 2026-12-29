extends RefCounted
## 只存在于军团本轮评估。已在列的人、按时能到的增援和仍要补的兵分开算。
const Front := preload("res://scripts/field_line/front_report.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Sector := Front.Sector

var _posts: Array[Vector2] = []
var _balance: Array[Vector2i] = []
var _short := 0
var _routes := {}
var _sent: Array[Sector] = []
var _receipts: Array[Dictionary] = []

func _init(front: Front, aim: Vector2) -> void:
	for direction: float in [0.,-1.,1.]:
		var point := front.local_line(aim+Vector2.DOWN*direction*Front.POST_SPAN*front.width)
		var counts := front.cover_at(point)
		_posts.append(point)
		_balance.append(counts)
		_short += maxi(0,counts.y-counts.x)

# 分队任务只在受命阵段确认接战。路上自卫也会增加 engaged 人数，不能据此判定已接防。
static func intercepted(s: Sector, units: Array[Sector], front: Front) -> bool:
	if s.mission.purpose!=Sector.Order.Purpose.ORDINARY or s.mission.engaged(): return false
	if not s.mission.owns(Pool.Kind.RELIEF,s.revision): return false
	var goal := s.mission.approach(s.target,front.dir,front.width)
	if s.centre.distance_to(goal)<2.*front.width: return false
	return not Pool.can_reach_post(s,goal,units,front.width)

# 同一小段已有足够在途兵力时，不为每处少一两个人的阵面各调一队。
# 完全失守的独立入口仍能求援。远处已过期、接战或无法及时赶到的队伍不抵扣。
func inbound(units: Array[Sector], side: int, front: Front, now: float) -> int:
	var count := 0
	if _short==0: return count
	for s in units:
		if s.team!=side or s.members.is_empty() or s.controlled() or s.nerve.unavailable(): continue
		if s.request!=Pool.Kind.RELIEF or not s.mission.owns(s.request,s.revision): continue
		if s.mission.purpose!=Sector.Order.Purpose.ORDINARY or s.mission.engaged() or s.engaged>0: continue
		var goal := s.mission.approach(s.target,front.dir,front.width)
		if not _inside(front,goal): continue
		if intercepted(s,units,front): continue
		if now+Pool.travel_time(s,goal,units,front.width)>=s.expiry: continue
		for b in s.members:
			if b.active and (not front.present(b) or not _inside(front,b.p)): count += 1
	return count

func _inside(front: Front, point: Vector2) -> bool:
	for post in _posts:
		if front.in_post(point,post): return true
	return false

func need(index: int, promised: int) -> float:
	var counts := _balance[index]
	if counts.y<=counts.x or (counts.x>0 and promised>=_short): return 0.
	return float(counts.y-counts.x)/counts.y

# 仅保存本次通过全部筛选的候选。已由行为树执行的旧令不参与配对。
func option(s: Sector, post: Vector2, eta: float, value: float) -> void:
	if not _routes.has(s): _routes[s] = {}
	_routes[s][post] = Vector2(eta,value)

func accept(s: Sector, receipt: Dictionary) -> void:
	_sent.append(s)
	_receipts.append(receipt)

# 只在同轮尚未交给分队树的接防令之间换入口。全组一起复核，不能把一次交叉转嫁给第三队。
func pair(front: Front, plan: Pool.Plan, now: float) -> void:
	if _sent.size()<2: return
	var best: Array[Vector2] = []
	for s in _sent: best.append(s.target)
	var offset := _sent[0].mission.approach(Vector2.ZERO,front.dir,front.width)
	var crossings := _crossings(best,offset)
	if crossings==0: return
	var original_crossings := crossings
	var original := _duration(best)
	var fastest := original
	# 中路与两肩合计至多三处，检查全部可行排列。
	var lanes := best.duplicate()
	for i in lanes.size():
		for j in lanes.size():
			if i==j: continue
			var trial: Array[Vector2] = [lanes[i],lanes[j]]
			if lanes.size()==3: trial.append(lanes[3-i-j])
			var eta := _duration(trial)
			if eta>=original: continue
			var n := _crossings(trial,offset)
			if n>=original_crossings or n>crossings or (n==crossings and eta>=fastest): continue
			best = trial
			crossings = n
			fastest = eta
	for i in _sent.size():
		if _sent[i].target!=best[i]: _bind(i,best[i],front,plan,now)

func _duration(posts: Array[Vector2]) -> float:
	var total := 0.
	for i in _sent.size():
		if not _routes[_sent[i]].has(posts[i]): return INF
		total += _routes[_sent[i]][posts[i]].x
	return total

func _crossings(posts: Array[Vector2], offset: Vector2) -> int:
	var count := 0
	for i in _sent.size():
		for j in range(i+1,_sent.size()):
			if Geometry2D.segment_intersects_segment(_sent[i].centre,posts[i]+offset,_sent[j].centre,posts[j]+offset)!=null:
				count += 1
	return count

func _bind(i: int, point: Vector2, front: Front, plan: Pool.Plan, now: float) -> void:
	var s := _sent[i]
	var route: Vector2 = _routes[s][point]
	s.target = point
	s.expiry = now+clampf(route.x+plan.commitment,4.,32.)
	_receipts[i].eta = route.x
	_receipts[i].score = route.y*plan.commitment/(plan.commitment+route.x)
	_receipts[i].band = front.band(point.y)
