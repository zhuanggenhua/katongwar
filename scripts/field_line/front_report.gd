extends RefCounted
## 五段只用于读数，分队与士兵都能跨段。用近战线附近的有效兵力估计压力，
## 并把已经进入己方纵深的敌队计入威胁，避免门槛由单个游兵触发。
const Field := preload("res://scripts/field_line/open_contact.gd")
const Sector := preload("res://scripts/field_line/sector.gd")
const BANDS := 5
const PRESSURE_UNITS := 10.
const NAMES := ["北翼","北段","中路","南段","南翼"]
const SPAN := 12.54
const FRONT_REACH := 2.
var friends := PackedFloat32Array()
var enemies := PackedFloat32Array()
var pressure := PackedFloat32Array()
var advantage := PackedFloat32Array()
var line := PackedFloat32Array()
var edge := PackedFloat32Array()
var contact := PackedInt32Array()
var hostiles := PackedInt32Array()
var danger := 2
var opening := 2
var flank := 4
var joined := 0
# 在列人数描述即时战力，在场人数用于减员，在场且未彻底溃散的人数用于判断是否还能组织抵抗。
var own_present: int = 0
var enemy_present: int = 0
var own_capable: int = 0
var enemy_capable: int = 0
var enemy_count := 0
var own_count := 0
var width: float
var dir: float
var loss := 0.
var enemy_loss := 0.
var _enemy_front := PackedVector2Array()
var _our_front := PackedVector2Array()
var _initial := 0
var _opposing := 0

func band(z: float) -> int:
	return clampi(roundi(z/(SPAN*width))+2,0,BANDS-1)

func point(i: int) -> Vector2:
	return Vector2(line[i],(i-2)*SPAN*width)

func effective(b: Field.Foot,i: int) -> float:
	return 1.-smoothstep(5.,12.,absf(b.p.x-line[i])/width)*.9

# 在尚未交锋或刚断开的阵段，使用最近两段的接触线插值。
func _bridge() -> void:
	if joined==0: return
	for i in BANDS:
		if contact[i]>0: continue
		var left := i-1
		var right := i+1
		while left>=0 and contact[left]==0: left -= 1
		while right<BANDS and contact[right]==0: right += 1
		if left<0: line[i] = line[right]
		elif right>=BANDS: line[i] = line[left]
		else: line[i] = lerpf(line[left],line[right],float(i-left)/(right-left))

func read(own: Array, other: Array, face: float, pitch: float, units: Array[Sector], side: int) -> void:
	width = pitch
	dir = face
	own_count = own.size()
	enemy_count = other.size()
	own_present = 0
	enemy_present = 0
	own_capable = 0
	enemy_capable = 0
	for s: Sector in units:
		var n: int = s.members.size()
		if s.team==side:
			own_present += n
			if s.nerve.phase!=Sector.Resolve.Phase.LOST: own_capable += n
		else:
			enemy_present += n
			if s.nerve.phase!=Sector.Resolve.Phase.LOST: enemy_capable += n
	_initial = maxi(_initial,own_present)
	_opposing = maxi(_opposing,enemy_present)
	loss = 1.-float(own_present)/maxi(1,_initial)
	enemy_loss = 1.-float(enemy_present)/maxi(1,_opposing)
	joined = 0
	_enemy_front.clear()
	_our_front.clear()
	for v in [friends,enemies,pressure,advantage,line,edge,contact,hostiles]:
		v.resize(BANDS)
		v.fill(0)
	var penetration := PackedFloat32Array([0.,0.,0.,0.,0.])
	for b: Field.Foot in own:
		if not b.active: continue
		var i := band(b.p.y)
		if b.contact:
			line[i] += b.p.x
			contact[i] += 1
			joined += 1
	# 军团压力随实际接触线移动。全线未接战时以初始交锋区为参照。
	for i in BANDS:
		if contact[i]>0: line[i] /= contact[i]
	_bridge()
	for b: Field.Foot in own:
		if not b.active: continue
		var i := band(b.p.y)
		friends[i] += effective(b,i)
		if b.contact: _our_front.append(b.p)
	for b: Field.Foot in other:
		if not b.active: continue
		var i := band(b.p.y)
		hostiles[i] += 1
		if b.contact or (b.p.x-line[i])*dir<FRONT_REACH*width: _enemy_front.append(b.p)
		edge[i] = maxf(edge[i],absf(b.p.y))
		var reach := -dir*(b.p.x-line[i])/width
		enemies[i] += 1.-smoothstep(5.,12.,-reach)*.9
		penetration[i] += smoothstep(1.,7.,reach)
	# 阵段总兵力不足时降低主动进攻的效用；战线中段只剩少数人时仍允许补防。
	for i in BANDS:
		pressure[i] = maxf(0.,(enemies[i]-friends[i])/PRESSURE_UNITS)+minf(3.,penetration[i]/7.)
		advantage[i] = maxf(0.,(friends[i]-enemies[i])/13.)+minf(1.,friends[i]/30.)
		if hostiles[i]==0: advantage[i] *= .25
	danger = 2
	opening = 2
	for i in BANDS:
		if pressure[i]>pressure[danger]+.05: danger = i
		if advantage[i]>advantage[opening]+.05: opening = i
	flank = 0 if advantage[0]>advantage[4] else 4
	if hostiles[flank]==0 and hostiles[4-flank]>0: flank = 4-flank

# 阵段总平均会落在弯曲战线的空地上。只用当前入口附近的接触点校正纵深。
func local_line(at: Vector2) -> Vector2:
	var sum := 0.
	var count := 0
	for point_on_line in _our_front:
		if absf(point_on_line.y-at.y)>3.*width: continue
		sum += point_on_line.x
		count += 1
	if count>=2: at.x = sum/count
	return at

# 区分同一阵段的不同入口。按一支队伍的阵面宽度检查前沿，不重复计算远处待命人员。
func local_need(post: Vector2, defend: bool) -> float:
	var enemy := 0
	var own := 0
	for at in _enemy_front:
		# 同一前沿纵深以内才向前增援。冲入我军背后的敌人仍要求接防。
		if not defend and (at.x-post.x)*dir<=-FRONT_REACH*width: continue
		if absf(at.y-post.y)<3.*width and absf(at.x-post.x)<6.*width: enemy += 1
	if enemy==0: return 0.
	for at in _our_front:
		if absf(at.y-post.y)<3.*width and absf(at.x-post.x)<6.*width: own += 1
	if defend: return clampf(float(enemy-own)/maxi(1,enemy),0.,1.)
	return minf(1.,float(enemy)/maxi(1,own))
