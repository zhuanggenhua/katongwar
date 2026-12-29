extends RefCounted
## 持久的分队局部坐标系。槽位由士兵 ID 持有，阵型转弯时随轴旋转，伤亡只补空位。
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
	var span := mini(size,mini(6 if s.wing else 5,ceili(sqrt(size*1.4))))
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
	var rows := ceili(float(count)/span)
	width = (span-1)*1.045*p
	depth = (rows-1)*1.16*p
	_offsets.clear()
	for i in count:
		var rank := floori(float(i)/span)
		var across := mini(span,count-rank*span)
		_offsets.append(Vector2(depth*.5-rank*1.16*p,(i%span-(across-1)*.5)*1.045*p))
	var previous := slots
	slots = {}
	var pool := members.duplicate()
	var taken := {}
	# 保留仍然有效的阵位。前排出现伤亡时从最近空闲士兵中重新竞选。
	if columns==span:
		for b in members:
			var slot: int = previous.get(b.id,-1)
			if slot<0 or slot>=count: continue
			slots[b.id] = slot
			taken[slot] = true
			pool.erase(b)
	for index in count:
		if taken.has(index): continue
		var best := INF
		var choice := 0
		var point := centre+forward*_offsets[index].x+lateral*_offsets[index].y
		for i in pool.size():
			var delta: Vector2 = pool[i].p-point
			var score := delta.length_squared()+.8*pow(delta.dot(lateral),2.)
			if score<best:
				best = score
				choice = i
		slots[pool[choice].id] = index
		pool.remove_at(choice)
	if span!=columns:
		columns = span
		_bend.resize(span)
		_bend.fill(0.)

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
	return anchor+forward*(shift.x+_bend[i%columns])+lateral*shift.y

func order(s,goal: Vector2,direct: bool,step_limit: float = INF,face_step := false) -> void:
	s.movement_goal = goal
	var step := goal
	if is_finite(step_limit):
		var origin: Vector2 = s.centre
		step = origin+forward*step_limit if face_step else origin.move_toward(goal,step_limit)
	for b in s.members:
		if b.contact or b.man.swing>=0. or (b.foe and not direct): continue
		b.offer(Field.Intent.FORM,station(b.id,step),forward,direct)
