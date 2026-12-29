extends RefCounted
## 持久的分队局部坐标系。阵型转弯时阵位随轴旋转，成员改变时按实际脚点重新补列。
const Field := preload("res://scripts/field_line/open_contact.gd")
var ready := false
var forward := Vector2.ZERO
var lateral := Vector2.ZERO
var centre := Vector2.ZERO
var width := 0.
var depth := 0.
var columns := 0
var slots := {}
var _offsets: Array[Vector2] = []
var _bend := PackedFloat32Array()
var _previous := -INF

static func frontage(size: int, wing: bool) -> int:
	return mini(size,mini(6 if wing else 5,ceili(sqrt(size*1.4))))

static func extent(size: int, span: int, pitch: float) -> Vector2:
	if span<=0: return Vector2.ZERO
	return Vector2((ceili(float(size)/span)-1)*1.16*pitch,(span-1)*1.045*pitch)

# 自由冲锋只有朝向和编制范围。回到列阵时按新位置重新分配，不能拿冲锋前的队列掉头。
func track_charge(s: Variant, now: float, face: Vector2, pitch: float) -> void:
	if s.members.is_empty(): return
	if not face.is_zero_approx(): forward = face.normalized()
	elif forward.is_zero_approx(): forward = Vector2(s.members[0].dir,0.)
	lateral = Vector2(-forward.y,forward.x)
	centre = s.centre
	_previous = now
	ready = true
	columns = 0
	slots.clear()
	_offsets.clear()
	_bend.clear()
	var size: int = s.members.size()
	var bounds := extent(size,frontage(size,s.wing),pitch)
	width = bounds.y
	depth = bounds.x

func update(s,p: float,now: float,face: Vector2) -> void:
	if s.members.is_empty(): return
	var dt := clampf(now-_previous,0.,.25)
	_previous = now
	if not ready:
		forward = Vector2(s.members[0].dir,0.)
		centre = s.centre
		ready = true
	if face.length_squared()>.01:
		var turn := (1.7 if s.engaged>0 else 2.65)*dt
		forward = forward.rotated(clampf(forward.angle_to(face),-turn,turn)).normalized()
	lateral = Vector2(-forward.y,forward.x)
	centre = centre.move_toward(s.centre,dt*6.)
	if centre.distance_to(s.centre)>p: centre = s.centre.move_toward(centre,p)
	var size: int = s.members.size()
	var span := frontage(size,s.wing)
	var changed := size!=slots.size() or span!=columns
	if not changed:
		for b in s.members:
			if not slots.has(b.id):
				changed = true
				break
	if changed:
		_layout(s.members,span,p)
	_deform(s.members,p,dt)
	for b in s.members:
		if b.intent>=Field.Intent.SPECIAL: continue
		b.axis = forward
		b.station = station(b.id,centre)
		# 后排沿实测接战面伸缩。只修正离位，不把正在搏斗或准备补缺的士兵拉回格点。
		if s.engaged>0 and s.fought and not b.contact and not b.reserve:
			b.weight = .52 if s.stance==Field.Stance.WALL else .34

func _layout(members: Array,span: int,p: float) -> void:
	var count := members.size()
	var bounds := extent(count,span,p)
	width = bounds.y
	depth = bounds.x
	_offsets.clear()
	for i in count:
		var rank := floori(float(i)/span)
		var across := mini(span,count-rank*span)
		_offsets.append(Vector2(depth*.5-rank*1.16*p,(i%span-(across-1)*.5)*1.045*p))
	_assign(members)
	if span!=columns:
		columns = span
		_bend.resize(span)
		_bend.fill(0.)

# 逐排填空时，多个短步比一名末排兵穿过整阵更便宜。横向沿用原有的跨列代价。
# 匈牙利算法仅在编制变化时求一次最小总移动代价。数组从 1 起，0 是本轮待分配者的入口。
func _assign(members: Array) -> void:
	var size := members.size()+1
	var local: Array[Vector2] = [Vector2.ZERO]
	for b: Field.Foot in members:
		var delta := b.p-centre
		local.append(Vector2(delta.dot(forward),delta.dot(lateral)))
	var owner := PackedInt32Array()
	var source := PackedInt32Array()
	var row_cost := PackedFloat64Array()
	var slot_cost := PackedFloat64Array()
	var slack := PackedFloat64Array()
	var visited := PackedByteArray()
	owner.resize(size)
	source.resize(size)
	row_cost.resize(size)
	slot_cost.resize(size)
	slack.resize(size)
	visited.resize(size)
	for row in range(1,size):
		owner[0] = row
		var at := 0
		slack.fill(INF)
		visited.fill(0)
		# 允许已分到位置的士兵沿空位依次前移，直到接上一个无人占用的槽位。
		while owner[at]!=0:
			visited[at] = 1
			var soldier := owner[at]
			var best := INF
			var next := 0
			for j in range(1,size):
				if visited[j]: continue
				var gap := local[soldier]-_offsets[j-1]
				var cost := gap.x*gap.x+1.8*gap.y*gap.y-row_cost[soldier]-slot_cost[j]
				if cost<slack[j]:
					slack[j] = cost
					source[j] = at
				if slack[j]<best:
					best = slack[j]
					next = j
			for j in size:
				if visited[j]:
					row_cost[owner[j]] += best
					slot_cost[j] -= best
				else: slack[j] -= best
			at = next
		while at!=0:
			owner[at] = owner[source[at]]
			at = source[at]
	slots = {}
	for j in range(1,size):
		slots[members[owner[j]-1].id] = j-1

func _deform(members: Array,p: float,dt: float) -> void:
	# 在局部横轴上采样实际交锋点。侧邻共享连续起伏，断开的阵段不跨空隙传压。
	for file in columns:
		var z := _offsets[file].y
		var sum := 0.
		var weight := 0.
		for b in members:
			if not b.contact: continue
			var d: Vector2 = b.p-centre
			var w := maxf(0.,1.-absf(d.dot(lateral)-z)/(1.8*p))
			sum += (d.dot(forward)-depth*.5)*w
			weight += w
		var target := clampf(sum/maxf(1.,weight),-p,p)
		_bend[file] = move_toward(_bend[file],target,dt*1.6*p)

func station(id: int,anchor: Vector2) -> Vector2:
	var i: int = slots[id]
	var shift := _offsets[i]
	var col := i%columns
	var bend := _bend[col]
	var remaining := _offsets.size()-(i-col)
	if remaining<columns:
		# 短排居中，跟随正前方的列。恰好位于两列中间时取平均。
		var file := col+(columns-remaining)*.5
		bend = (_bend[floori(file)]+_bend[ceili(file)])*.5
	return anchor+forward*(shift.x+bend)+lateral*shift.y

func order(s,goal: Vector2,direct: bool,step_limit: float = INF,face_step := false) -> void:
	s.movement_goal = goal
	var step := goal
	if is_finite(step_limit):
		var origin: Vector2 = s.centre
		step = origin+forward*step_limit if face_step else origin.move_toward(goal,step_limit)
	for b in s.members:
		if b.man.swing>=0. or (b.foe and not direct): continue
		if b.contact and (not b.foe or not b.leaving_contact(b.foe)): continue
		b.offer(Field.Intent.FORM,station(b.id,step),forward,direct)
