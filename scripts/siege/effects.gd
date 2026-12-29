extends Node3D
## 只消费战斗轨迹、命中点和模拟时钟，不从特效反推伤害或通行状态。
const Fight := preload("res://scripts/siege/combat.gd")
const Fracture := preload("res://scripts/siege/fracture.gd")
const TOON := preload("res://scripts/march_toon.gdshader")
const DUST := preload("res://scripts/siege/siege_dust.gdshader")
const FLASH := .165
const STONE := Color("544951")
const GOLD := Color("ffad41")
const LIGHT := Color("fffbd4")
const INK_PRIORITY := 50 # east_march.tscn 的全屏描边。先勾实体轮廓，再合成带深度的烟尘。
enum Hit { ARROW, MELEE, GATE, STONE_FALL, WALL, COLLAPSE }

class Batch extends MultiMeshInstance3D:
	var count := 0
	var _bounds: AABB
	var _extent: AABB

	func _init(label: String, shape: Mesh, capacity: int, custom := false) -> void:
		name = label
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = custom
		multimesh.mesh = shape
		_extent = shape.get_aabb()
		multimesh.instance_count = capacity
		multimesh.visible_instance_count = 0

	func put(at: Vector3, size: Vector3, tint: Color, rot := Basis.IDENTITY) -> void:
		if count>=multimesh.instance_count: return
		var pose := Transform3D(rot.scaled_local(size),at)
		multimesh.set_instance_transform(count,pose)
		var box := pose*_extent
		_bounds = box if count==0 else _bounds.merge(box)
		multimesh.set_instance_color(count,tint)
		count += 1

	func flush() -> void:
		# 南北两侧可相隔 76 米。录制跳帧或切机位时按这一帧的位置做剔除。
		if count>0: multimesh.custom_aabb = _bounds.grow(.04)
		multimesh.visible_instance_count = count
		count = 0

class Burst:
	var at: Vector3
	var kind: Hit
	var force: float
	var age := -1.
	var duration: float
	var angle: float

class Puff:
	var at: Vector3
	var radius: Vector3
	var tint: Color
	var data: Color
	var depth: float

var _fight: Fight
var _bursts: Array[Burst] = []
var _eye := Basis.IDENTITY
var _arrows: Batch
var _rocks: Batch
var _chips: Batch
var _streaks: Batch
var _clouds: Batch
var _puffs: Array[Puff] = []
var _pool: Array[Puff] = []

func _init() -> void:
	# 场景已有深度描边。只有石弹、实心箭与碎块写入深度，闪光和尘烟不画黑边。
	var solid := ShaderMaterial.new()
	solid.shader = TOON
	var stone := SphereMesh.new()
	stone.radius = 1.
	stone.height = 2.
	stone.radial_segments = 8
	stone.rings = 3
	stone.material = solid
	_rocks = Batch.new("Stones",stone,16)
	_arrows = Batch.new("Arrows",_arrow(solid),96)
	_chips = Batch.new("Fragments",_splinter(solid),320)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.vertex_color_use_as_albedo = true
	glow.render_priority = INK_PRIORITY+2
	_streaks = Batch.new("SparksAndTrails",_needle(glow),1024)
	var haze := ShaderMaterial.new()
	haze.shader = DUST
	haze.render_priority = INK_PRIORITY+1
	var patch := QuadMesh.new()
	patch.size = Vector2(2,2)
	patch.material = haze
	_clouds = Batch.new("Dust",patch,192,true)
	for batch in [_rocks,_arrows,_chips,_streaks,_clouds]:
		add_child(batch)

# 箭头的尖点是轨迹采样点，箭尾沿切线落后，不改变真实命中时刻。
func _arrow(mat: Material) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bands := [Vector4(0.,0.,-.31,.145),Vector4(-.26,.055,-1.40,.045),
			Vector4(-1.11,.052,-1.47,.149)]
	for j in bands.size():
		var v: Vector4 = bands[j]
		var tint: Color = [Color("c6d8ef"),Color("5f342a"),Color("fff0ba")][j]
		for i in 6:
			var l := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/6.)
			var r := Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+1)/6.)
			var p := Vector3.UP*v.x
			var q := Vector3.UP*v.z
			_face(s,p+l*v.y,q+r*v.w,q+l*v.w,tint)
			if j>0: _face(s,p+l*v.y,p+r*v.y,q+r*v.w,tint)
			_face(s,q,q+l*v.w,q+r*v.w,tint.darkened(.17))
	s.set_material(mat)
	return s.commit()

func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	s.set_color(tint)
	s.set_normal((c-a).cross(b-a).normalized())
	s.add_vertex(a)
	s.add_vertex(b)
	s.add_vertex(c)

# 不规则切口让碎石和长木刺翻滚时有明确的受光面。
func _splinter(mat: Material) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := [Vector3(-.79,.14,.84), Vector3(1.,-.23,.62),
			Vector3(.59,.21,-.95),Vector3(-1.,-.45,-.57)]
	for i in 4:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i+1)%4]
		_face(s,Vector3(-.4,1.,-.32),b,a,Color.WHITE)
		_face(s,Vector3(.33,-1.,.24),a,b,Color("d6c9bf"))
	s.set_material(mat)
	return s.commit()

# 局部 Y 轴从 0 到 1，衰减拖尾与尖角命中闪共用同一批。
func _needle(mat: Material) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	_face(s,Vector3.ZERO,Vector3(-1,.28,0),Vector3(1,.28,0),Color.WHITE)
	_face(s,Vector3(-1,.28,0),Vector3.UP,Vector3(1,.28,0),Color.WHITE)
	s.set_material(mat)
	return s.commit()

func attach(fight: Fight) -> void:
	if _fight!=null:
		_fight.impact.disconnect(_impact)
	_bursts.clear()
	_fight = fight
	if fight!=null:
		fight.impact.connect(_impact)
	refresh(0.)

func _impact(point: Vector3, power: float) -> void:
	var b := Burst.new()
	b.at = point
	b.angle = point.x*1.59+point.z*2.37+power
	b.force = power
	if power<1.:
		b.kind = Hit.ARROW if power<.6 else Hit.MELEE
		b.duration = FLASH
	elif power>=4.:
		b.kind = Hit.COLLAPSE
		b.duration = 2.32 if power>=4.5 else 1.47
	elif power>=3.:
		b.kind = Hit.WALL
		b.duration = 1.6
	elif is_equal_approx(power,2.):
		b.kind = Hit.STONE_FALL
		b.duration = 1.08
	else:
		b.kind = Hit.GATE
		b.duration = 1.42 if power>2. else .82
	_bursts.append(b)

func refresh(delta: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	_eye = cam.global_basis if cam else Basis.IDENTITY
	if _fight!=null:
		for shot in _fight.missiles:
			_flight(shot)
	for i in range(_bursts.size()-1,-1,-1):
		var b := _bursts[i]
		b.age = 0. if b.age<0. else b.age+delta
		if b.age>=b.duration:
			_bursts.remove_at(i)
			continue
		if b.age<FLASH and b.kind!=Hit.COLLAPSE:
			_flash(b)
		if b.kind>=Hit.GATE:
			_breakage(b)
			_dust(b)
	# 同一透明批内手动从远到近排序，侧看时烟尘仍在对应墙段。
	_puffs.sort_custom(func(a: Puff, b: Puff) -> bool: return a.depth<b.depth)
	for puff in _puffs:
		_clouds.multimesh.set_instance_custom_data(_clouds.count,puff.data)
		_clouds.put(puff.at,puff.radius,puff.tint,_eye)
		_pool.append(puff)
	_puffs.clear()
	_clouds.flush()
	_streaks.flush()
	_rocks.flush()
	_arrows.flush()
	_chips.flush()

func _line(p: Vector3, q: Vector3, width: float, tint: Color) -> void:
	var v := q-p
	var length := v.length()
	if length<.001: return
	var axis := v/length
	var right := axis.cross(_eye.z)
	if right.length_squared()<.0001: return
	right = right.normalized()
	_streaks.put(p,Vector3(width,length,1.),tint,Basis(right,axis,right.cross(axis)))

func _flight(shot: Fight.Flight) -> void:
	var p := shot.point()
	var dir := (shot.point(.008)-shot.point(-.008)).normalized()
	if shot.stone:
		_rocks.put(p,Vector3.ONE*(.438 if shot.owner==0 else .30),STONE)
	else:
		_arrows.put(p,Vector3.ONE,Color.WHITE,Basis(Quaternion(Vector3.UP,dir)))
	# 只从已经过的弹道采样。远景中用平滑渐窄的弧带显示速度，尾端不穿过发射器。
	var step := .037 if shot.stone else .023
	var tail := .012 if shot.stone else .039
	var count := 6 if shot.stone else 3
	var start := shot.point(-tail)
	for i in count:
		var delay := tail+(i+1)*step
		if shot.age<=delay-step: break
		var end := shot.point(-delay)
		var weight := 1.-float(i)/count
		var tint := Color("ffe0ae") if shot.stone else LIGHT
		tint.a = (.58 if shot.stone else .73)*weight
		var w := (.24 if shot.stone else .068)*weight
		_line(start+(start-end)*.22,end+(end-start)*.26,w,tint)
		start = end

func _flash(b: Burst) -> void:
	var t := b.age/FLASH
	var center := b.at+_eye.z*.23
	var span := .56 if b.kind==Hit.ARROW else (.94 if b.kind==Hit.MELEE else 1.52)
	var count := 5 if b.kind<Hit.GATE else 9
	for i in count:
		var a := b.angle+i*TAU/count+.22*sin(4.*i)
		var axis := _eye.x*cos(a)+_eye.y*sin(a)
		var distance := span*(1.+.32*cos(3.*i))*(.65+.61*t)
		var width := span*.123*(1.-t*t)
		var start := center+axis*distance*.82*t*t
		_line(start,center+axis*distance,width,GOLD)
		if t<.61:
			_line(start,center+axis*distance*.76,width*.63,LIGHT)

func _breakage(b: Burst) -> void:
	var wood := b.kind==Hit.GATE
	var collapse := b.kind==Hit.COLLAPSE
	var settling := collapse and b.force<4.5
	var ground_y := b.at.y if b.kind==Hit.STONE_FALL else 0.
	var count := 24 if collapse else (15 if not wood or b.force>2. else 9)
	var speed := 1.22 if b.kind>=Hit.WALL else 1.
	if settling:
		count = 11
		speed = .76
	for i in count:
		var angle := b.angle+2.4*i
		var k := .5+.5*sin(6.72*i+b.angle)
		var t := b.age-k*(.25 if collapse else .056)
		if t<=0.: continue
		var at := b.at
		var heading := Vector3(cos(angle),0.,sin(angle))
		if collapse:
			at.z += sin(1.75*i)*1.76
			if settling:
				at.y = Fracture.height_at(at.x)+.28
				heading.x = -absf(heading.x)
			else:
				at.y += 2.4*k
		elif wood or b.kind==Hit.WALL:
			heading.x = .34+.67*absf(heading.x)
		var v := heading*(2.9+4.1*k)*speed
		v.y = (2.2+4.4*absf(cos(angle*2.4)))*speed
		var p := at+v*t-Vector3.UP*11.*t*t
		if collapse: ground_y = Fracture.height_at(p.x)
		if p.y<ground_y: continue
		# 棱角分明的材质碎片先飞过尘雾，木片更狭长。翻滚随模拟时间冻结。
		var size := Vector3(.087,.34,.076) if wood else Vector3(.18,.205,.145)
		var tint := Color("7f3922").lerp(Color("e79a55"),k) if wood else Color("615462").lerp(Color("ddba94"),k)
		var spin := Basis(Vector3.UP,angle+3.*t)*Basis(Vector3.BACK,(7.+5.*k)*t+angle)
		var fade := 1.-smoothstep(.64,1.,b.age/b.duration)
		_chips.put(p,size*(.6+k)*speed*fade,tint,spin)
		if t<.31:
			var trailing := p-(v-Vector3.UP*22.*t)*.077
			var ray := LIGHT.lerp(GOLD,t/.31) if wood else Color("ffdfac")
			ray.a = (1.-t/.31)*(.96 if wood else .57)
			_line(p,trailing,.066,ray)
		if wood and t<.39:
			var spark := at+v*(1.28*t)-Vector3.UP*15.*t*t
			_line(spark,spark-(v-Vector3.UP*23.*t)*.069,.055*(1.-t/.39),GOLD)

func _dust(b: Burst) -> void:
	var gate := b.kind==Hit.GATE
	var collapse := b.kind==Hit.COLLAPSE
	var settling := collapse and b.force<4.5
	var wall := b.kind==Hit.WALL
	var power := 1.25 if wall else 1.
	if gate: power = .92 if b.force>2. else .59
	if collapse: power = 1.44+.35*(b.force-4.)
	var count := 16 if collapse and not settling else 9
	for i in count:
		# 首波贴地横向滚开，后波从落点和裂口向上翻卷。每处有独立的起始时差。
		var high := i%3==0 and not settling
		var angle := b.angle+2.4*i
		var k := .5+.5*sin(1.97*i+b.angle)
		var delay := .19*k if i else 0.
		if collapse and not high and not settling: delay += .12
		if gate and not high: delay += .17
		var t := (b.age-delay)/(b.duration*(.74+.26*k)-delay)
		if t<0. or t>=1.: continue
		var origin := b.at
		var dir := Vector3(cos(angle),0.,sin(angle))
		if collapse:
			origin.z += 1.46*sin(i*3.7)
			if settling: dir.x = -absf(dir.x)
		elif gate or wall:
			dir.x = .28+absf(dir.x)*.82
			if gate and not high: origin.y = .16
		var travel := 1.-pow(1.-t,3.)
		var offset := dir*travel*power*(.73+k)*(1.13 if high else 2.26)
		offset.y = power*(.12+travel*(1.32 if high else .15)+t*(1.38 if high else .52))
		# 第二次扬尘来自石块落在斜坡的瞬间。沿真实瓦砾面移动，开口处及时让出视线。
		if collapse and not high: origin.y = Fracture.height_at(origin.x+offset.x)
		var radius := (.41+.9*travel+.56*sqrt(t))*(.73+k*.44)*power
		var extent := Vector3(1.,1.22,.68) if high else Vector3(1.24,.68,.8)
		var color := Color("ce9259") if gate else Color("e3bf96")
		color.a = (.78 if high else .66)*(1.-smoothstep(.17,1.,t))
		if collapse: color.a *= .65 if settling else .82
		_puff(origin+offset,extent*radius,color,t,k)

func _puff(at: Vector3, radius: Vector3, tint: Color, phase: float, seed_phase: float) -> void:
	if _puffs.size()>=_clouds.multimesh.instance_count or tint.a<.01: return
	var puff: Puff = _pool.pop_back() if not _pool.is_empty() else Puff.new()
	puff.at = at
	puff.radius = radius
	puff.depth = _eye.z.dot(at)
	puff.tint = tint
	puff.data = Color(phase,seed_phase,radius.z*.25,0.)
	_puffs.append(puff)
