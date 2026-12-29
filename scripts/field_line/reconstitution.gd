extends RefCounted
## 接敌者就地守住。脱战残队就近靠向友军，只有两边主群真正相连才转交指挥权。
const Sector := preload("res://scripts/field_line/sector.gd")
const Doctrine := preload("res://scripts/field_line/doctrine.gd")
const Incursion := preload("res://scripts/field_line/incursion.gd")
var events: Array[Dictionary] = []
var _links := {}

func _eligible(s: Sector, ops: Array[Incursion], book: Doctrine) -> bool:
	if s.controlled() or not book.plans[s.team].consolidate or s.merged_from>=0 or s.members.size()<4: return false
	if not s.fought or s.standby or s.column or not s.breach_order.is_empty() or s.thrust.is_finite() or s.assigned>=0 or s.request>=0: return false
	if s.nerve.unavailable() or s.nerve.escort>=0 or s.nerve.cohesion<65.: return false
	if s.members.size()*5>s.strength*3 or s.members.size()*4<=s.strength: return false
	for op in ops:
		if op.source==s: return false
	return true

func _compatible(a: Sector,b: Sector) -> bool:
	# 两个正面都被牵制时保留各自的指挥，避免整片防区跟着邻队撤走。
	if a.engaged>=2 and b.engaged>=2: return false
	if a.team!=b.team or a.members.size()+b.members.size()>maxi(a.strength,b.strength): return false
	return a.members[0].man.profile==b.members[0].man.profile

func combine(groups: Array[Sector],ops: Array[Incursion],book: Doctrine,now: float,pitch: float,sides: Array) -> void:
	var pool: Array[int] = []
	for i in groups.size():
		# 集结和合编不能在同一指挥拍互相覆盖；恢复期先让原主群执行新命令。
		if now>=groups[i].nerve.immunity and _eligible(groups[i],ops,book): pool.append(i)
	while not pool.is_empty():
		var i: int = pool.pop_front()
		var a := groups[i]
		var best := 4.25*pitch
		var mate := -1
		for j in pool:
			var b := groups[j]
			if not _compatible(a,b): continue
			var d := a.centre.distance_to(b.centre)
			if d>=best: continue
			var both := a.members+b.members
			var cluster := Sector.Resolve.largest_cluster(both,1.82*pitch)
			if cluster.size()*4<both.size()*3: continue
			var own := 0
			for soldier in cluster:
				if soldier.company==i: own += 1
			if own*2<=a.members.size() or (cluster.size()-own)*2<=b.members.size(): continue
			best = d
			mate = j
		if mate<0: continue
		pool.erase(mate)
		_join(groups,i,mate,now,pitch,sides)

func _join(groups: Array[Sector],i: int,j: int,now: float,pitch: float,sides: Array) -> void:
	var a := groups[i]
	var b := groups[j]
	var n := a.nerve
	var other := b.nerve
	var share := float(b.members.size())/(a.members.size()+b.members.size())
	events.append({"t":now,"team":a.team,"to":i,"from":j,"counts":[a.members.size(),b.members.size()],"distance":a.centre.distance_to(b.centre)/pitch})
	n.morale = lerpf(n.morale,other.morale,share)
	n.shock = lerpf(n.shock,other.shock,share)
	n.front_time = maxf(n.front_time,other.front_time)
	n.rotate_after = maxf(n.rotate_after,other.rotate_after)
	n.breaks = maxi(n.breaks,other.breaks)
	n.immunity = minf(n.immunity,other.immunity)
	n.safe = minf(n.safe,other.safe)
	n.last += other.last
	a.strength += b.strength
	a.merged_from = j
	a.merged_at = now
	a.clear_since = now
	a.rally_end = 0.
	a.peak_contact = maxi(a.peak_contact,b.peak_contact)
	b.absorbed_by = i
	for soldier in b.members:
		soldier.company = i
		a.members.append(soldier)
	for soldier in a.members: soldier.reserve = false
	b.members.clear()
	b.free.clear()
	b.engaged = 0
	b.discipline = ""
	b.stance = Sector.Field.Stance.FREE
	a.observe(sides[1-a.team],pitch,0.)
	# 两队当拍士气都已结算，零时长只重采邻域和主群，不叠加伤亡。
	n.sense(a,pitch,_fleeing(groups),0.)

func _fleeing(groups: Array[Sector]) -> Dictionary:
	var result := {}
	for i in groups.size():
		if groups[i].nerve.phase in [Sector.Resolve.Phase.ROUT,Sector.Resolve.Phase.LOST]: result[i] = true
	return result

func rendezvous(groups: Array[Sector],ops: Array[Incursion],book: Doctrine,pitch: float,armies: Array) -> void:
	var pool: Array[int] = []
	for i in groups.size():
		var s := groups[i]
		if not _eligible(s,ops,book) or armies[s.team].scattered: continue
		if s.discipline in ["护翼","归列","补线"] or s.pursuit_target.is_finite(): continue
		pool.append(i)
	var next := {}
	for i in pool:
		var s := groups[i]
		if next.has(i) or s.engaged>0 or s.distance<2.4: continue
		var best := 8.
		var mate := -1
		for j in pool:
			if i==j or next.has(j) or not _compatible(s,groups[j]): continue
			var other := groups[j]
			var delta := (other.centre-s.centre)/pitch
			if absf(delta.x)>5. or delta.length()>8.: continue
			var cost := delta.length()-(2. if _links.get(i,-1)==j else 0.)
			if cost<best:
				best = cost
				mate = j
		if mate<0: continue
		next[i] = mate
		next[mate] = i
		var anchor := groups[mate]
		var z := 1. if s.centre.y>=anchor.centre.y else -1.
		var dir := s.members[0].dir
		s.discipline = "会合"
		if anchor.engaged>0 or anchor.distance<2.4:
			s.bearing = anchor.centre+Vector2(-dir*2.2,z)*pitch
		else:
			var mid := s.centre.lerp(anchor.centre,.5)
			s.bearing = mid+Vector2(0.,z*1.35*pitch)
			anchor.discipline = "会合"
			anchor.bearing = mid-Vector2(0.,z*1.35*pitch)
	_links = next
