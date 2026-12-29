extends RefCounted
## 对同一份预测坐标作法向投影，不推送第二份速度。门两侧和穿插者参与同一轮。
const Field := preload("res://scripts/siege/contact_field.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Bank := preload("res://scripts/siege/fracture.gd")
const THROAT := 4.5
const ENTRY := 16.5
const MAX_STEP_SPEED := 5.3
var _pairs := PackedInt32Array()
var _points := PackedVector2Array()
var _gap := PackedFloat32Array()
var _weight := PackedFloat32Array()

func _prepare(count: int) -> void:
	_points.resize(count)
	_pairs.clear()
	_gap.clear()
	_weight.clear()

# 开阔地直接使用侦测时的双向邻接。速度上限同时限定本步可能新增的接触。
func solve_open(field: Field) -> void:
	var group := field.bodies
	var pitch := field._pitch
	_prepare(group.size())
	for i in group.size():
		var b := group[i]
		_points[i] = b.p.move_toward(b.goal,b.open_step_limit)
		for a in b.near:
			if a.index>=i: continue
			var horizon := pitch+(a.open_step_limit+b.open_step_limit)
			if b.p.distance_squared_to(a.p)>horizon*horizon: continue
			_pairs.append(a.index)
			_pairs.append(i)
			_gap.append(pitch)
			# 等力时各让一半。对阵方向和原始列号均不决定退让方。
			var total := a.force+b.force
			_weight.append(clampf(b.force/total,.27,.73) if total>0. else .5)
	for iteration in 10:
		if _project(iteration,pitch)<.0005: break
	for i in group.size():
		var b := group[i]
		b.goal = b.p.move_toward(_points[i],b.open_step_limit)

func solve(field: Field,ramp: bool) -> void:
	var group := field.bodies
	var pitch := field._pitch
	_prepare(group.size())
	# 短通道按纵向分桶。只为一个物理步内可能碰到的身体建边。
	var bands := {}
	var horizon := pitch+.38
	for i in group.size():
		var b := group[i]
		_points[i] = b.goal
		var k := floori(b.p.x/horizon)
		for band in range(k-1,k+2):
			if not bands.has(band): continue
			for j: int in bands[band]:
				var a := group[j]
				if b.p.distance_squared_to(a.p)>horizon*horizon: continue
				_pairs.append(j)
				_pairs.append(i)
				var opposite := a.dir!=b.dir
				_gap.append(pitch+(.085 if opposite and not ramp else 0.))
				# 接战者优先于排队者。受击与失去后援会降低其抗推能力。
				var share := .5
				if opposite:
					share = clampf(b.force/maxf(.01,b.force+a.force),.27,.73)
				elif absf(b.p.x-a.p.x)>.4:
					share = .09 if (a.p.x-b.p.x)*a.dir>0. else .91
				_weight.append(share)
		if not bands.has(k): bands[k] = []
		bands[k].append(i)
	for iteration in 40:
		var overlap := _project(iteration,pitch)
		var constrained := false
		for i in group.size():
			var b := group[i]
			var q := _points[i]
			var p := q
			if ramp:
				var outer := Bank.GAP-pitch*.5+maxf(0.,absf(p.x)-Bank.FOOT)*1.6
				p.y = field._centre+clampf(p.y-field._centre,-outer,outer)
				p.x = maxf(p.x,b.stop)
			else:
				p = _gate(q,pitch*.5)
			_points[i] = b.p.move_toward(p,field._dt*(4.65 if ramp else MAX_STEP_SPEED))
			if _points[i].distance_squared_to(q)>.00000001: constrained = true
		if overlap<.0001 and not constrained: break
	for i in group.size(): group[i].goal = _points[i]

# 只修正接触法线上的重叠，保留沿肩侧的位移。正反交替减小遍历顺序的影响。
func _project(iteration: int,pitch: float) -> float:
	var overlap := 0.
	for n in _gap.size():
		var k := n if iteration%2==0 else _gap.size()-1-n
		var i := _pairs[2*k]
		var j := _pairs[2*k+1]
		var d := _points[j]-_points[i]
		var gap := _gap[k] if iteration<10 else pitch
		var sq := d.length_squared()
		if sq>=gap*gap: continue
		var dist := sqrt(sq)
		overlap = maxf(overlap,gap-dist)
		var offset := d*((gap-dist)/dist) if dist>.00001 else Vector2.RIGHT*gap
		var share := _weight[k] if iteration<6 else .5
		_points[i] -= offset*share
		_points[j] += offset*(1.-share)
	return overlap

func _gate(p: Vector2,half: float) -> Vector2:
	var z := absf(p.y)
	var outer := Wall.HALF_GATE-half
	if p.x>THROAT: outer += (p.x-THROAT)*1.6
	elif p.x<-THROAT: outer += minf(1.8,-THROAT-p.x)
	var slope := (5.-half)/3.
	var inner := 5.*clampf((p.x-ENTRY+half/slope)/(3.+half/slope),0.,1.)
	if p.x>THROAT and z>outer:
		p += Vector2(1.6,-signf(p.y))*((z-outer)/3.56)
	elif z<inner and inner<5.:
		p += Vector2(-slope,signf(p.y))*((inner-z)/(1.+slope*slope))
	else:
		p.y = signf(p.y)*clampf(z,inner,outer)
	return p
