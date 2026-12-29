extends Node3D
## 每段墙独立受击。残墙、断芯、行军坡与大块落石共用实测墙宽和同一坡面。
const Wall := preload("res://scripts/march_masonry.gd")
const FOOT := 5.8
const RIDGE := 1.26
const DURATION := 1.64
const CORE := Color("9b7b6b")
const BREAK := Color("c0997c")
const CUT := Color("f0d5b4")
const GAP := 3.27
var _st := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
var _material: Material
var _cracks: Array[MeshInstance3D] = []
var _ruin: MeshInstance3D
var _ramp: MeshInstance3D
var _talus: MeshInstance3D
var _falling: MultiMeshInstance3D
var _tints: Array[Color] = []
var _ashlars: Array[Transform3D] = []
var _final: Array[Vector3] = []
var _sway: Array[Vector3] = []
var _lag: Array[float] = []
var _stage := 0

static func height_at(x: float) -> float:
	return RIDGE*clampf((FOOT-absf(x))/(FOOT-.68),0.,1.)

func build(wall: Wall,side: float) -> void:
	position.z = side*Wall.BAY_CENTER
	_rng.seed = 4933 if side>0 else 8319
	_material = wall.get_node("Ramparts").mesh.surface_get_material(0)
	for i in 3:
		_begin()
		_crater(Vector3(2.032,4.6-i*.84,side*(1.35 if i==1 else -1.)),i)
		_cracks.append(_finish())
	_begin()
	_banks()
	_ruin = _finish()
	_begin()
	_deck()
	_ramp = _finish()
	_begin()
	_debris()
	_talus = _finish()
	_blocks(wall,side)

func show_damage(hits: int,elapsed: float) -> void:
	if hits!=_stage:
		_stage = hits
		for i in _cracks.size(): _cracks[i].visible = hits>i and elapsed<0.
	_ruin.visible = elapsed>=0.
	_falling.visible = elapsed>=0. and elapsed<DURATION
	_ramp.visible = elapsed>.31
	_talus.visible = elapsed>.42
	if elapsed<0.: return
	# 墙脚先压垮，边坡稍后堆起。可通行时间和 height_at 不随演出改变。
	_ramp.position.y = -(RIDGE+.16)*(1.-smoothstep(.31,1.23,elapsed))
	_talus.position.y = -2.72*(1.-smoothstep(.42,1.48,elapsed))
	if elapsed>=DURATION: return
	for j in _ashlars.size():
		var mat := _ashlars[j]
		var t := clampf((elapsed-_lag[j])/(.67+mat.origin.y*.066),0.,1.)
		var v := _final[j]-mat.origin
		var y := mat.origin.y
		mat.origin += v*t
		mat.origin.y = lerpf(y,_final[j].y,t*t)+(.6+absf(v.x)*.32)*t*(1.-t)
		mat.basis = Basis.from_euler(_sway[j]*t)*mat.basis
		if t>.79:
			# 落石沉进碎石堆，只在末段收掉埋下去的体积。
			var sink := smoothstep(.79,1.,t)
			mat.origin.y -= 1.64*sink
			mat.basis = mat.basis.scaled(Vector3.ONE*(1.-.66*sink))
		_falling.multimesh.set_instance_transform(j,mat)

func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st.set_material(_material)

func _finish() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	_st.index()
	node.mesh = _st.commit()
	add_child(node)
	node.hide()
	return node

func _tri(a: Vector3,b: Vector3,c: Vector3,tint: Color,outside: Vector3) -> void:
	var n := (c-a).cross(b-a)
	if n.length_squared()<.0000001: return
	if n.dot(outside)<0.:
		var swap := c
		c = b
		b = swap
		n = -n
	_st.set_normal(n.normalized())
	_st.set_color(tint)
	for p in [a,b,c]: _st.add_vertex(p)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,outside: Vector3) -> void:
	_tri(a,b,c,tint,outside)
	_tri(a,c,d,tint,outside)

# 石料外皮先破，裂纹沿灰缝向两端和垛口延伸。
func _crater(p: Vector3,index: int) -> void:
	var prev := Vector3.UP*.46
	for j in 12:
		var u := Vector3.UP.rotated(Vector3.RIGHT,(j+1)*TAU/12.)
		var radius := .46 if j==11 else _rng.randf_range(.32,.63)
		var e := u*radius
		_tri(p,p+prev,p+e,Color("523740").lightened(.04*(j%3)),Vector3.RIGHT)
		_quad(p+prev,p+e,p+e*1.36,p+prev*1.36,CORE.lerp(CUT,.3*(j%3)),Vector3.RIGHT)
		prev = e
		if j%2: continue
		var at := p+u*(radius+.02)+Vector3.RIGHT*.008*index
		for k in 5:
			var tangent := u.rotated(Vector3.RIGHT,_rng.randf_range(-.74,.74))
			var end := at+tangent*_rng.randf_range(.22,.61)
			if end.y<1.32 or end.y>6.2 or absf(end.z)>3.34: break
			var w := Vector3.RIGHT.cross(tangent)*(.068-k*.011)
			_quad(at-w,at+w,end+w*.45,end-w*.45,Color("62413d"),Vector3.RIGHT)
			at = end

func _rock(at: Vector3,size: Vector3,tint: Color,roll := .0) -> void:
	var basis := Basis.from_euler(Vector3(roll*.46,roll,roll*.2))
	var ring: Array[Vector3] = []
	var top: Array[Vector3] = []
	for v: Vector2 in [Vector2(-.82,-1),Vector2(.84,-1),Vector2(1,-.7),Vector2(1,.9),Vector2(.62,1),Vector2(-1,.83),Vector2(-1,-.57)]:
		ring.append(at+basis*(Vector3(v.x,-1,v.y)*size)*.5)
		top.append(at+basis*(Vector3(v.x*.9,_rng.randf_range(.81,1.),v.y*.94)*size)*.5)
	for j in ring.size():
		var k := (j+1)%ring.size()
		_quad(ring[j],ring[k],top[k],top[j],tint,(ring[j]+top[k])*.5-at)
		if j>0 and j<ring.size()-1:
			_tri(top[0],top[j],top[k],tint.lightened(.09),basis.y)
			_tri(ring[0],ring[j],ring[k],tint,-basis.y)

func _banks() -> void:
	# 外皮、毛石芯和内皮分别沿灰缝错断，裂面上窄下宽，根部始终给四列让路。
	for side: float in [-1.,1.]:
		var profile := _rng.randf_range(.12,.68)
		for row in 10:
			var u := row/9.
			var y := .32+row*.646
			for i in 4:
				var inset := .44*sin(i*2.41+row*.86+profile)
				var edge := clampf(GAP+.32+u*1.88+inset+_rng.randf_range(-.22,.21),3.48,5.68)
				var length := Wall.BAY_EDGE-edge+.22
				var x := i*1.02-1.53
				var tint := Wall.STONE.lerp(CORE,_rng.randf_range(.08,.26))
				if i in [1,2]: tint = CORE.lerp(BREAK,_rng.randf())
				elif row==1: tint = Wall.BELT
				var p := Vector3(x,y,side*(edge+length*.5))
				_rock(p,Vector3(1.18,.79,length),tint,_rng.randf_range(-.11,.11))
				# 零散石块咬合在茬口，外露断面打破重复的等高台阶。
				if _rng.randf()<.68:
					var r := minf(edge-3.14,_rng.randf_range(.34,.81))
					_rock(Vector3(x,y+.06,side*edge),Vector3(r,r*.92,r),BREAK.lerp(CUT,_rng.randf()),_rng.randf_range(-.7,.7))

func _bank_height(x: float,dz: float) -> float:
	var crest := smoothstep(3.28,4.32,dz)*(1.-smoothstep(1.85,5.9,absf(x)))
	return (height_at(x)+.84*crest)*(1.-smoothstep(4.32,5.9,dz))

func _debris() -> void:
	# 两侧倒下的石堆以断墙根为中心。块体最大半径小于到通行带的距离。
	for side: float in [-1.,1.]:
		for face: float in [-1.,1.]:
			# 侧坡承托散石，内沿嵌进原行军面，外沿收回地面。
			var previous := PackedVector3Array()
			for offset: float in [1.54,2.,2.8,3.6,4.4,5.1,FOOT,6.4]:
				var strip := PackedVector3Array()
				for dz: float in [3.28,3.78,4.32,4.86,5.38,5.9]:
					var p := Vector3(face*offset,_bank_height(offset,dz),side*dz)
					var j := strip.size()
					if not previous.is_empty() and j>0:
						_quad(previous[j-1],previous[j],p,strip[j-1],CORE,Vector3.UP)
					strip.append(p)
				previous = strip
			for i in 43:
				var x := face*_rng.randf_range(1.88,6.24)
				var dz := _rng.randf_range(3.36,5.73)
				var k := (1.-smoothstep(2.,6.4,absf(x)))*(1.-smoothstep(4.1,5.9,dz))
				var r := minf(dz-3.11,_rng.randf_range(.21,.72+.91*k))
				var y := _bank_height(x,dz)+r*_rng.randf_range(-.08,.22)
				var tint := CORE.lerp(CUT,_rng.randf())
				if i==2 and k>.62: tint = Wall.BELT
				_rock(Vector3(x,y,side*dz),Vector3(r,r*.83,r*.87),tint,_rng.randf_range(-1.,1.))

func _deck() -> void:
	# 用错位的三角碎石面连接斜坡。所有顶点及小石片贴合原有行军截面。
	var previous := PackedVector3Array()
	for x: float in [-FOOT,-.68,.68]:
		var until := -.68 if x< -1. else (.68 if x<0. else FOOT)
		var steps := 2 if absf(until-x)<2. else 7
		for i in range(0 if previous.is_empty() else 1,steps+1):
			var row := PackedVector3Array()
			for j in 13:
				var shift := _rng.randf_range(-.36,.36) if i>0 and i<steps else 0.
				var px := lerpf(x,until,(i+shift)/steps)
				var pz := (j-6)*.68+_rng.randf_range(-.26,.26)
				var p := Vector3(px,height_at(px)+.015,pz)
				row.append(p)
				if previous.is_empty(): continue
				var q := previous[j]
				if j==0 or j==12:
					_quad(p,q,Vector3(q.x,0,q.z),Vector3(p.x,0,p.z),CORE,Vector3.BACK*pz)
				if j>0:
					var tone := CORE.lerp(CUT,_rng.randf_range(.26,.62))
					_tri(p,q,row[j-1],tone,Vector3.UP)
					_tri(previous[j-1],q,row[j-1],tone.lerp(CORE,.13),Vector3.UP)
			previous = row
	for i in 204:
		var x := _rng.randf_range(-6.6,6.9)
		var z := _rng.randf_range(-3.7,3.7)
		var r := _rng.randf_range(.06,.41)
		var h := .045 if absf(z)<3.12 else .14
		_rock(Vector3(x,height_at(x)+.015,z),Vector3(r,h,r*.69),CORE.lerp(CUT,_rng.randf()),_rng.randf_range(-.24,.24))

func _piece(pos: Vector3,size: Vector3,tint: Color) -> void:
	var face := signf(pos.x)
	_ashlars.append(Transform3D(Basis.IDENTITY.scaled(size),pos))
	_tints.append(tint)
	var x := face*_rng.randf_range(1.28,5.56)
	_final.append(Vector3(x,height_at(x)*.88,pos.z+_rng.randf_range(-1.4,1.4)))
	_sway.append(Vector3(_rng.randf_range(-1.,1.),_rng.randf(),-face*_rng.randf_range(.4,2.)))
	_lag.append(.035+minf(absf(pos.z),5.8)*.045+_rng.randf_range(0.,.102))

func _blocks(wall: Wall,side: float) -> void:
	_begin()
	_rock(Vector3.ZERO,Vector3.ONE,Color.WHITE)
	_falling = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _st.commit()
	for row in 10:
		var bottom := 0. if row==0 else (.88 if row==1 else 1.2+(row-2)*.65625)
		var h := .88 if row==0 else (.32 if row==1 else .65625)
		var radius := 2.21 if row==0 else (2.12 if row==1 else 2.)
		var limit := minf(Wall.BAY_EDGE,GAP+.70+.22*row)
		var count := ceili(limit*2./1.34)
		for i in count:
			var z := limit*((i+.5)*2./count-1.)
			for face: float in [-1.,1.]:
				var size := Vector3(radius,h+.085,limit*2./count+.08)
				var tint := Wall.PLINTH if row==0 else (Wall.BELT if row==1 else Wall.STONE.lerp(CORE,.10*_rng.randf()))
				_piece(Vector3(face*radius*.5,bottom+h*.5,z),size,tint)
	# 读取实际墙段顶面中心。两面垛口的间距不同，背面的楼梯口也必须保留。
	var whole := wall.get_node("Ramparts").mesh as ArrayMesh
	var tops: Array[Vector3] = []
	for surface in range(1,whole.get_surface_count()):
		var vertices: PackedVector3Array = whole.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for p in vertices:
			if p.z*side<=0. or not is_equal_approx(p.y,Wall.WALK+.95): continue
			if not is_equal_approx(absf(p.x),1.88) or p in tops: continue
			tops.append(p)
			_piece(Vector3(p.x,Wall.WALK+.60,p.z-position.z),Vector3(.68,.70,1.06),Wall.RIM)
	for face: float in [-1.,1.]:
		for i in 9:
			var pitch := 2.*Wall.BAY_EDGE/9.
			var z := (i-4)*pitch
			if face<0. and absf(z-4.*side)<1.06: continue
			_piece(Vector3(face*1.88,Wall.WALK+.135,z),Vector3(.62,.32,pitch+.05),Wall.LIMESTONE)
	# 两根斜扶壁和后方楼梯也随墙体倒下，避免命中帧直接消失。
	for dz: float in [-4.,4.]:
		for j in 6:
			var x := 2.34-.044*j
			_piece(Vector3(x,.5+j,dz),Vector3(.85-.07*j,1.08,1.13),Wall.PLINTH if j==0 else Wall.STONE)
	for i in 12:
		var h := Wall.WALK*(1.-maxf(0.,i-1.5)/10.8)
		var stacks := ceili(h/1.37)
		for j in stacks:
			_piece(Vector3(-3.65,h*(j+.5)/stacks,side*(4.55-i*1.04)),
					Vector3(3.18,h/stacks+.06,1.10),Wall.PAVERS if j==stacks-1 else Wall.STONE)
	mm.instance_count = _tints.size()
	for j in _tints.size(): mm.set_instance_color(j,_tints[j])
	_falling.multimesh = mm
	_falling.hide()
	add_child(_falling)
