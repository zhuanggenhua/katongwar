extends Node3D
## East curtain, local X points out into the meadow. All static sections share a mesh.
const River := preload("res://scripts/march_river.gd")
const LIMESTONE := Color("ffebd8")
const CAP := Color("fff3dd")
const SLATE := Color("aea1ba")
const TIMBER := Color("70402b")
const GOLD := Color("ffbb17")
const AZURE := Color("123cb8")
const DARK := Color("46303b")

# Ground footprints of the curtain, towers, stairways and props along the wall.
# Gather these from mesh dimensions, before geometry is batched into Ramparts.
var _bases: Array[Rect2] = []
# XZ, horizontal radius at water level, octagonal corner cut.
var water_contacts: Array[Vector4] = []
var _mesh := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
# 八列盾卫按作战中心距排列，额外留出两侧净空。建筑尺寸不随当前兵种改变。
const HALF_GATE := 7.25
const TOWER_Z := HALF_GATE + 3.18
const DECK := 9.30
const LIFT := 3.45
const SPRING := 3.75
const CROWN := 5.40
var _grille := Node3D.new()
var _cloth: ShaderMaterial
var _hinge := 0.0

var open := false
var crossing := false
@export var silk: Shader

func _ready() -> void:
	_rng.seed = 983
	_cloth = ShaderMaterial.new()
	_cloth.shader = silk
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for i in range(1,8):
			_curtain(side*(14.0+12*i))
		for z: float in [26,50,74,98]:
			_bastion(z*side)
		for z: float in [42,66,90]:
			_stairs(z*side,-side)
		_gate_tower(TOWER_Z*side)
		_gate_landing(side)
	_arch()
	_detail()
	_wildflowers()
	_finish(self,"Ramparts")
	_portcullis()
	_crossing()
	_finish(self,"RiverBridge")

func is_clear() -> bool:
	return open and _hinge >= 1.0

func _process(delta: float) -> void:
	var desired := 1.0 if open or crossing else 0.0
	if _hinge == desired:
		return
	_hinge = move_toward(_hinge,desired,delta*0.74)
	_grille.position.y = smoothstep(0.0,1.0,_hinge)*LIFT

func _finish(parent: Node3D, label: String) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/march_toon.gdshader")
	_mesh.set_material(mat)
	_mesh.index()
	item.mesh = _mesh.commit()
	parent.add_child(item)
	_mesh = SurfaceTool.new()
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)

# Winding is clockwise looking at the outer surface.
func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	_mesh.set_normal(normal)
	_mesh.set_color(tint)
	for v: Vector3 in [a,b,c,a,c,d]:
		_mesh.add_vertex(v)

func _base(p: Vector3, half_size: Vector2) -> void:
	if absf(p.x)<5.0:
		_bases.append(Rect2(Vector2(p.x,p.z)-half_size,2.0*half_size))

func planting_limit(z: float, radius: float, side: float) -> float:
	var limit := -INF
	for base in _bases:
		var dz := absf(z-clampf(z,base.position.y,base.end.y))
		if dz<radius:
			var edge := base.end.x if side>0 else -base.position.x
			limit = maxf(limit,edge+sqrt(radius*radius-dz*dz))
	return limit

func _box(p: Vector3,s: Vector3,col: Color,turn := 0.0) -> void:
	var basis := Basis(Vector3.UP,turn)
	var u := basis.x*s.x*0.5
	var v := Vector3.UP*s.y*0.5
	var w := basis.z*s.z*0.5
	if p.y-v.y<=0.01:
		_base(p,Vector2(absf(u.x)+absf(w.x),absf(u.z)+absf(w.z)))
	_quad(p+u-v-w,p+u-v+w,p+u+v+w,p+u+v-w,col)
	_quad(p-u-v+w,p-u-v-w,p-u+v-w,p-u+v+w,col)
	_quad(p-u-v-w,p+u-v-w,p+u+v-w,p-u+v-w,col)
	_quad(p+u-v+w,p-u-v+w,p-u+v+w,p+u+v+w,col)
	_quad(p-u+v-w,p+u+v-w,p+u+v+w,p-u+v+w,col)
	_quad(p-u-v+w,p+u-v+w,p+u-v-w,p-u-v-w,col)

func _tint(c: Color,amount := 0.085) -> Color:
	var a := _rng.randf_range(-amount,amount)
	return c.lightened(a) if a>=0 else c.darkened(-a)

# Chamfered sections. Sizes are half-widths measured perpendicular to the faces.
func _ring(p: Vector3, r: float, h: float, top: float, col: Color, corner := 0.23) -> void:
	if p.y<=0.01:
		_base(p,Vector2.ONE*maxf(r,top))
	var k := 1.0-corner
	var path := [Vector3(1,0,-k),Vector3(1,0,k),Vector3(k,0,1),Vector3(-k,0,1),
		Vector3(-1,0,k),Vector3(-1,0,-k),Vector3(-k,0,-1),Vector3(k,0,-1)]
	var peak := p+Vector3.UP*h
	for i in 8:
		var a: Vector3 = path[i]
		var b: Vector3 = path[(i+1)%8]
		_quad(p+a*r,p+b*r,peak+b*top,peak+a*top,col)
		_quad(peak+a*top,peak+b*top,peak,peak,col)

# Bevel sun-facing rims without adding separate boxes between adjacent courses.
func _block(p: Vector3, size: Vector3, col: Color, bevel: float, turn := 0.0) -> void:
	var b := Basis(Vector3.UP,turn)
	var w := size.x*0.5
	var d := size.z*0.5
	var h := size.y*0.5
	var corners: Array[Vector3] = []
	for v: Vector3 in [Vector3(w,0,-d+bevel),Vector3(w,0,d-bevel),Vector3(w-bevel,0,d),
			Vector3(-w+bevel,0,d),Vector3(-w,0,d-bevel),Vector3(-w,0,-d+bevel),
			Vector3(-w+bevel,0,-d),Vector3(w-bevel,0,-d)]:
		corners.append(b*v)
	var top := p+Vector3.UP*h
	for i in 8:
		var a := corners[i]
		var c := corners[(i+1)%8]
		var u := top+a-Vector3.UP*bevel
		var v := top+c-Vector3.UP*bevel
		var e := top+a-a.normalized()*bevel
		var f := top+c-c.normalized()*bevel
		_quad(p+a-Vector3.UP*h,p+c-Vector3.UP*h,v,u,col)
		_quad(u,v,f,e,col.lightened(0.045))
		_quad(e,f,top,top,col)

func _curtain(z: float) -> void:
	var p := Vector3(0,0,z)
	_box(p+Vector3.UP*2.24,Vector3(4.0,4.48,12.0),LIMESTONE)
	# Include sway clearance over the 2.17 m footing.
	_base(p,Vector2(2.17+0.26,6.0))
	for side: float in [1.0,-1.0]:
		_box(p+Vector3(side*2.0,0.24,0),Vector3(0.34,0.49,12),SLATE)
		# Cap and shadow course below the wall walk.
		_box(p+Vector3(side*2.015,4.29,0),Vector3(0.17,0.18,12.0),SLATE)
		_box(p+Vector3(side*2.054,4.40,0),Vector3(0.22,0.11,12.0),CAP)
		_box(p+Vector3(side*2.055,0.54,0),Vector3(0.26,0.11,12.0),LIMESTONE)
		# Occasional exposed ashlar, leaving large plain areas around the silhouettes.
		for i in 3:
			var seed := int(absf(z))*7+i*29+int(side*13)
			var start := p+Vector3(side*2.0,1.01+float(seed%6)*0.48,-4.28+i*3.79+sin(float(seed))*.48)
			var tint := LIMESTONE.lerp(SLATE,.28 if i%2==0 else .16)
			_block(start,Vector3(.058,.41,1.02),tint,.018)
			if i!=1:
				_block(start+Vector3(0,.44,0.56),Vector3(.055,.40,.88),tint.lightened(.048),.018)
				_block(start+Vector3(0,0,1.04),Vector3(.054,.41,.95),tint.darkened(.033),.018)
		_box(p+Vector3(side*1.88,4.57,0),Vector3(0.60,0.28,12),LIMESTONE)
		for j in 6:
			var post := p+Vector3(side*1.88,5.02,-5+j*2)
			if side < 0.0 and absf(post.z)<22.0:
				continue
			if side<0 and absf(fposmod(absf(post.z)-6.0,24.0)-12.0)<1.1:
				continue
			_block(post,Vector3(0.67,0.71,1.08),CAP,0.088)
	for i in 6:
		for j in 2:
			_box(p+Vector3((j-0.5)*1.58,4.47,-5+i*2),Vector3(1.57,0.06,1.984),_tint(Color("e0ccd3"),0.028))

# 城内一侧折返梯。下段从地面到墙道，上段沿塔背上闸楼。
func _gate_landing(side: float) -> void:
	var start := TOWER_Z + 2.30
	var run := 20.0 - start
	var center := (20.0 + start) * .5 * side
	_box(Vector3(0,2.24,center),Vector3(4.0,4.48,run),LIMESTONE)
	_box(Vector3(2.01,.24,center),Vector3(.34,.49,run),SLATE)
	_box(Vector3(1.88,4.57,center),Vector3(.6,.28,run),LIMESTONE)
	_box(Vector3(2.015,4.29,center),Vector3(.17,.18,run),SLATE)
	_box(Vector3(2.054,4.40,center),Vector3(.22,.11,run),CAP)
	for z: float in [15,17,19]:
		_block(Vector3(1.88,5.02,side*z),Vector3(.67,.71,1.08),CAP,.088)
	# 上平台避开圆塔的背面。
	_box(Vector3(-3.06,DECK*.5,side*(HALF_GATE+.95)),Vector3(2.10,DECK,1.90),LIMESTONE)
	_box(Vector3(-4.03,DECK+.2,side*(HALF_GATE+.95)),Vector3(.28,.45,1.90),CAP)
	_box(Vector3(-3.12,DECK+.2,side*(HALF_GATE+.14)),Vector3(2.06,.45,.28),CAP)
	for i in 22:
		var top := DECK-(i+1)*(DECK-4.50)/22.0
		var z := side*(HALF_GATE+1.90+.32*(i+.5))
		_box(Vector3(-3.06,(top-.08)*.5,z),Vector3(2.10,top-.08,.32),SLATE)
		_box(Vector3(-3.06,top-.045,z),Vector3(2.13,.09,.32),CAP)
		_box(Vector3(-4.01,top+.16,z),Vector3(.19,.39,.32),LIMESTONE)
	_box(Vector3(-3.87,2.25,side*(HALF_GATE+9.94)),Vector3(4.04,4.5,2.0),LIMESTONE)
	_box(Vector3(-3.90,4.72,side*(HALF_GATE+10.85)),Vector3(4,.44,.24),CAP)
	for i in 20:
		var top := (20-i)*.225
		var p := Vector3(-5.06,0,side*(HALF_GATE+8.94-.35*(i+.5)))
		_box(p+Vector3.UP*(top-.08)*.5,Vector3(1.66,top-.08,.35),SLATE)
		_box(p+Vector3.UP*(top-.045),Vector3(1.69,.09,.35),CAP)
	# Mark the turn at the top of each stair, clear of the landing.
	var pier := Vector3(-4.12,0,side*(HALF_GATE+.95))
	_block(pier+Vector3.UP*.39,Vector3(.36,.78,1.98),SLATE,.055)
	_block(pier+Vector3.UP*.80,Vector3(.43,.15,2.05),CAP,.045)
	_block(pier+Vector3.UP*(DECK-.44),Vector3(.38,.32,2.02),SLATE,.045)
	_block(pier+Vector3.UP*(DECK-.17),Vector3(.47,.25,2.10),CAP,.045)
	_banner(pier+Vector3(-.15,DECK-.90,0),1.45,3.5,-1)
	_lantern(Vector3(-5.25,0,side*(HALF_GATE+.57)))
	# Stones framing the road stay outside the clear opening.
	for i in 5:
		_block(Vector3(3.15+i*1.26,.047,side*(HALF_GATE+.22)),Vector3(1.247,.13,.36),CAP,.035)

func _stairs(z: float, side: float) -> void:
	_box(Vector3(-3.08,2.25,z),Vector3(2.3,4.5,2.15),SLATE)
	for i in 20:
		var y := (20-i)*0.225
		var p := Vector3(-3.17,0,z+side*(1.27+0.35*i))
		_box(p+Vector3.UP*(y*0.5),Vector3(2.08,y,0.4),_tint(SLATE))
		_box(p+Vector3.UP*(y-0.05),Vector3(2.16,0.1,0.408),CAP)

func _bastion(z: float) -> void:
	var p := Vector3(0.55,0,z)
	_ring(p,3.3,0.85,3.04,SLATE)
	for i in 9:
		_ring(p+Vector3.UP*(0.85+i*0.57),3.0,0.57,3.0,_tint(LIMESTONE.darkened(0.13-0.015*i),0.023))
	_ring(p+Vector3.UP*.85,3.11,.15,3.07,CAP)
	_ring(p+Vector3.UP*5.61,3.07,.16,3.07,LIMESTONE)
	_ring(p+Vector3.UP*5.75,3.02,0.55,3.37,SLATE)
	_ring(p+Vector3.UP*6.3,3.41,0.24,3.41,CAP)
	for j in 4:
		var b := Basis(Vector3.UP,j*PI/2)
		for i in range(-1,2):
			var v := p+b*Vector3(3.035,3.62,i*1.48)
			_box(v,Vector3(0.09,1.05,0.18),DARK,j*PI/2)
			_box(v-Vector3.UP*0.56,Vector3(0.22,0.11,0.43),CAP,j*PI/2)
		for i in range(-2,3):
			if j%2 != 0 and i == 0:
				continue
			var v := p+b*Vector3(3.07,6.52,i*1.18)
			if absi(i)==2:
				v -= b.x*0.26
			_box(v+Vector3.UP*0.41,Vector3(0.62,0.87,0.66),LIMESTONE,j*PI/2)
			_box(v+Vector3.UP*0.88,Vector3(0.73,0.15,0.79),CAP,j*PI/2)
	for side: float in [-1,1]:
		for i in 9:
			var step := p+Vector3(-0.55,4.5,side*(3.26+i*0.32))
			var h := (9-i)*0.227
			_box(step+Vector3.UP*h*0.5,Vector3(1.2,h,0.34),SLATE)
			_box(step+Vector3.UP*(h-0.04),Vector3(1.24,0.08,0.32),CAP)
	# Keep both landings clear and frame the flag with a raised stone socket.
	_ring(p+Vector3(-1.8,6.54,0),.47,.24,.34,SLATE)
	_ring(p+Vector3(-1.8,6.78,0),.35,.19,.22,GOLD)
	for j in [-1,1]:
		for k in [-1,1]:
			_block(p+Vector3(j*2.72,5.64,k*2.72),Vector3(.58,.92,.58),LIMESTONE,.08)
	_banner(p+Vector3(3.49,6.44,0),1.48,2.81)
	_standard(p+Vector3(-1.8,6.5,0),1.0)

# Y axis lathe. All profile points are (radius,height), from bottom to top.
func _lathe(p: Vector3, profile: Array[Vector2], col: Color, count := 40) -> void:
	for i in count:
		var angle := TAU*i/count
		var u := Vector3(cos(angle),0,sin(angle))
		var v := Vector3(cos(angle+TAU/count),0,sin(angle+TAU/count))
		for j in range(1,profile.size()):
			var a := profile[j-1]
			var b := profile[j]
			var low := p+Vector3.UP*a.y
			var high := p+Vector3.UP*b.y
			_quad(low+u*a.x,low+v*a.x,high+v*b.x,high+u*b.x,col)

func _roof_course(p: Vector3, width: float, crown: float, rise: float, count: int) -> void:
	# Each flared shingle curls at the lip and casts a shadow over the next tier.
	for i in count:
		var color := AZURE.lightened(0.015*float(i%3))
		for j in 6:
			var s := j/6.0
			var t := (j+1.0)/6.0
			var u := Vector3(cos(TAU*(i+s)/count),0,sin(TAU*(i+s)/count))
			var v := Vector3(cos(TAU*(i+t)/count),0,sin(TAU*(i+t)/count))
			var a := sin(s*PI)
			var b := sin(t*PI)
			var l := p+u*(width+0.08*a)-Vector3.UP*a*0.085
			var r := p+v*(width+0.08*b)-Vector3.UP*b*0.085
			var m := p+u*(lerpf(width,crown,0.49)+0.033*a)+Vector3.UP*(rise*0.36)
			var n := p+v*(lerpf(width,crown,0.49)+0.033*b)+Vector3.UP*(rise*0.36)
			var top := p+Vector3.UP*rise
			# The outer bevel catches a short highlight along each scalloped edge.
			var bevel_l := l.lerp(m,.072)
			var bevel_r := r.lerp(n,.072)
			_quad(l,r,bevel_r,bevel_l,color.lightened(.078))
			_quad(bevel_l,bevel_r,n,m,color)
			# Recessed line defining the edge of a shingle.
			if j==0:
				var offset := Vector3.UP*.009+u*.009
				var apex := top+u*crown
				_quad(l+offset,l.lerp(r,.17)+offset,m.lerp(n,.17)+offset,m+offset,color.darkened(.32))
				_quad(m+offset,m.lerp(n,.17)+offset,apex.lerp(top+v*crown,.17)+offset,apex+offset,color.darkened(.29))
			_quad(m,n,top+v*crown,top+u*crown,color.darkened(.115))
			var e := l-Vector3.UP*0.13-u*0.04
			var f := r-Vector3.UP*0.13-v*0.04
			_quad(e,f,r,l,color.darkened(0.29))
			_quad(f,e,p,p,Color("14204e"))

func _gate_tower(z: float) -> void:
	var p := Vector3(1.06,0,z)
	var extra := DECK-6.2
	_base(p,Vector2.ONE*2.82)
	_lathe(p,[Vector2(2.78,0),Vector2(2.78,0.12),Vector2(2.68,0.71),Vector2(2.62,0.78),
			Vector2(2.37,0.78),Vector2(2.37,5.26+extra),Vector2(2.60,5.47+extra),Vector2(2.60,6.12+extra),
			Vector2(0,6.12+extra)],LIMESTONE)
	_lathe(p,[Vector2(2.77,0.11),Vector2(2.82,.19),Vector2(2.81,.27),Vector2(2.75,.33)],SLATE)
	_lathe(p,[Vector2(2.68,0.65),Vector2(2.73,.72),Vector2(2.70,.79),Vector2(2.37,.84)],CAP)
	p.y += extra
	_lathe(p,[Vector2(2.37,5.11),Vector2(2.47,5.19),Vector2(2.47,5.27),Vector2(2.38,5.31)],SLATE)
	_lathe(p,[Vector2(2.08,6.1),Vector2(2.08,7.2)],Color("352439"))
	for i in 10:
		var a := TAU*i/10
		var u := Vector3(cos(a),0,sin(a))
		_block(p+u*2.24+Vector3.UP*6.61,Vector3(0.68,1.09,0.89),CAP,0.065,-a)
	_roof_course(p+Vector3.UP*7.14,2.92,1.56,1.30,16)
	_roof_course(p+Vector3.UP*8.05,2.32,0.18,1.92,14)
	_lathe(p,[Vector2(0.18,9.59),Vector2(0.42,9.89),Vector2(0.42,9.98),Vector2(0.20,10.12),Vector2(0.13,10.34)],GOLD)
	_banner(p+Vector3(2.49,5.28,0),2.35,4.83)
	_standard(p+Vector3.UP*10.04,0.84)

# 浅拱前后各一道，中间留贯通的升降槽。门体完全升起时仍在楼板以下。
func _arch_point(t: float, x: float, band := 0.0) -> Vector3:
	return Vector3(x,lerpf(CROWN,SPRING,t*t)+band,HALF_GATE*t)

func _arch() -> void:
	const BLOCKS := 17
	for s: float in [-1,1]:
		_box(Vector3(0,DECK*.5,s*(HALF_GATE+1.60)),Vector3(4.48,DECK,3.20),LIMESTONE)
	for face: float in [-1,1]:
		for s: float in [-1,1]:
			for i in 5:
				_block(Vector3(face*2.42,.375+i*.75,s*(HALF_GATE+.42)),Vector3(.43,.745,.84),CAP,.042)
			_block(Vector3(face*2.45,SPRING,s*(HALF_GATE+.51)),Vector3(.49,.24,1.02),CAP,.05)
			_banner(Vector3(face*2.44,DECK-.76,s*(HALF_GATE-1.9)),1.75,2.83,face)
			for slot: float in [2.23,4.16]:
				var p := Vector3(face*2.25,7.54,s*slot)
				_block(p,Vector3(.19,1.67,.76),SLATE,.056)
				_box(p+Vector3(face*.11,0,0),Vector3(.056,1.20,.23),DARK)
				for y: float in [-.76,.76]:
					_block(p+Vector3(face*.06,y,0),Vector3(.29,.19,.91),CAP,.05)
		for i in BLOCKS:
			var a := 2.0*i/BLOCKS-1.0
			var b := 2.0*(i+1)/BLOCKS-1.0
			var l := _arch_point(a,face*2.24)
			var r := _arch_point(b,face*2.24)
			var u := _arch_point(a,face*.39)
			var v := _arch_point(b,face*.39)
			_quad(l,r,Vector3(r.x,DECK,r.z),Vector3(l.x,DECK,l.z),LIMESTONE)
			_quad(l,u,v,r,SLATE)
			_quad(v,u,Vector3(u.x,DECK,u.z),Vector3(v.x,DECK,v.z),SLATE)
			var key := i*2+1==BLOCKS
			var lip := face*(2.78 if key else 2.60)
			var h := 1.84 if key else .81
			a+=.0016
			b-=.0016
			var p := _arch_point(a,lip)
			var q := _arch_point(b,lip)
			var rise := Vector3.UP*h
			var back := Vector3.RIGHT*(face*2.23-lip)
			_quad(p,q,q+rise,p+rise,CAP if key else _tint(CAP,.04))
			_quad(p,p+back,q+back,q,LIMESTONE)
			_quad(p+rise,q+rise,q+rise+back,p+rise+back,CAP)
			for edge: Vector3 in [p,q]:
				_quad(edge,edge+rise,edge+rise+back,edge+back,SLATE)
		_box(Vector3(face*2.29,DECK-.42,0),Vector3(.23,.29,2*HALF_GATE+2.4),SLATE)
		_box(Vector3(face*2.16,DECK+.17,0),Vector3(.60,.35,2*HALF_GATE+(0.0 if face<0 else 2.0)),LIMESTONE)
		for i in range(-3,4):
			_block(Vector3(face*2.15,DECK+.69,i*2.18),Vector3(.72,.84,1.19),CAP,.09)
		_crest(face)
	_box(Vector3(0,DECK-.13,0),Vector3(5.03,.26,2*HALF_GATE+2.60),CAP)

# Iron-shod oak portcullis. All bars, pins and braces share one moving mesh.
func _portcullis() -> void:
	_grille.name = "Portcullis"
	add_child(_grille)
	const IRON := Color("46425b")
	const OAK := Color("cb662d")
	const COUNT := 20
	var pitch := HALF_GATE*2.0/COUNT
	for i in range(COUNT+1):
		var z := (i-COUNT*.5)*pitch
		if i<COUNT:
			var board := Vector3(0,1.36,z+pitch*.5)
			_box(board,Vector3(.22,2.32,pitch),_tint(OAK,.09))
			_box(board+Vector3(.12,0,0),Vector3(.04,2.25,.044),TIMBER)
		var p := Vector3(0,.40,clampf(z,-HALF_GATE+.22,HALF_GATE-.22))
		_block(p+Vector3.UP*2.54,Vector3(.36,5.16,.24),TIMBER,.036)
		_block(p,Vector3(.42,.49,.30),IRON,.045)
		_ring(Vector3(p.x,0,p.z),.04,.22,.15,IRON)
		for face: float in [-1,1]:
			for y: float in [.56,2.36,3.56]:
				if i%2==0:
					_lathe(Vector3(face*.27,y,p.z),[Vector2(0,-.11),Vector2(.094,0),Vector2(0,.11)],GOLD,8)
	for y: float in [.56,2.36,3.56,5.32]:
		_block(Vector3(0,y,0),Vector3(.53,.24,HALF_GATE*2),IRON,.045)
	_box(Vector3(0,2.58,0),Vector3(.43,.09,HALF_GATE*2),GOLD)
	_finish(_grille,"OakAndIron")

func _banner(p: Vector3,w: float,h: float,side_x := 1.0) -> void:
	_box(p,Vector3(0.14,0.13,w+0.19),GOLD)
	for side: float in [-1,1]:
		var tip := p+Vector3(0,0,(w*0.5+0.12)*side)
		_lathe(tip,[Vector2(0,-0.2),Vector2(0.16,-0.13),Vector2(0.21,0),Vector2(0.16,0.13),Vector2(0,0.2)],GOLD,16)
	var fabric := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.orientation = PlaneMesh.FACE_Z
	sheet.subdivide_width = 16
	sheet.size = Vector2(w,h)
	sheet.material = _cloth
	fabric.mesh = sheet
	fabric.position = p+Vector3(side_x*0.061,-h*0.5,0)
	fabric.rotation.y = side_x*PI/2
	add_child(fabric)

func _standard(p: Vector3,s: float) -> void:
	var mast := p+Vector3.UP*s*2.81
	_lathe(p,[Vector2(0.095,0),Vector2(0.08,2.84*s)],GOLD,12)
	_lathe(mast,[Vector2(0,-0.32),Vector2(0.23,-0.21),Vector2(0.31,0),Vector2(0.23,0.21),Vector2(0,0.32)],GOLD,20)
	var flag := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.orientation = PlaneMesh.FACE_Z
	sheet.size = Vector2(3.58*s,1.41*s)
	sheet.subdivide_width = 28
	sheet.subdivide_depth = 6
	var wind := _cloth.duplicate() as ShaderMaterial
	wind.set_shader_parameter("flag",true)
	sheet.material = wind
	flag.mesh = sheet
	flag.rotation.y = 1.0
	flag.position = p+Vector3.UP*s*1.90+flag.transform.basis.x*1.79*s
	add_child(flag)

func _crest(side_x := 1.0) -> void:
	var badge := MeshInstance3D.new()
	var mat := _cloth.duplicate() as ShaderMaterial
	mat.set_shader_parameter("badge",true)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(1.32,1.58)
	sheet.material = mat
	badge.mesh = sheet
	badge.position = Vector3(side_x*2.82,CROWN+.94,0)
	badge.rotation.y = side_x*PI/2
	add_child(badge)

func _lantern(base: Vector3) -> void:
	_box(base+Vector3.UP*0.23,Vector3(0.42,0.46,0.42),SLATE)
	_box(base+Vector3.UP*1.64,Vector3(0.22,2.86,0.22),TIMBER)
	_box(base+Vector3.UP*2.96,Vector3(1.16,0.16,0.21),TIMBER)
	_box(base+Vector3.UP*3.17,Vector3(0.28,0.14,0.28),GOLD)
	for h: float in [0.64,2.68]:
		_box(base+Vector3.UP*h,Vector3(0.246,0.14,0.246),DARK)
	var c := base+Vector3(0.44,2.42,0)
	_ring(c+Vector3.UP*0.19,0.31,0.28,0.08,DARK)
	_box(c,Vector3(0.393,0.47,0.393),Color("ffce51"))
	_box(c-Vector3.UP*0.24,Vector3(0.5,0.11,0.5),TIMBER)
	for a: float in [-0.21,0.21]:
		for b: float in [-0.21,0.21]:
			_box(c+Vector3(a,0,b),Vector3(0.04,0.45,0.04),DARK)

func _crate(p: Vector3, size: float) -> void:
	_box(p+Vector3.UP*size*0.5,Vector3.ONE*size,Color("af6532"))
	for side: float in [-1,1]:
		for i in 3:
			var offset := (i-1)*size*0.44
			_box(p+Vector3(offset,size*0.5,side*size*0.5),Vector3(0.08,size,0.056),TIMBER)
			_box(p+Vector3(side*size*0.5,size*0.5,offset),Vector3(0.056,size,0.08),TIMBER)
	for j in [0.11,0.89]:
		_box(p+Vector3.UP*size*j,Vector3(size+0.094,0.114,size+0.094),Color("dc924a"))

func _fence(x: float,z: float,count: int) -> void:
	for i in count+1:
		var p := Vector3(x,0,z+i*1.76)
		_box(p+Vector3.UP*0.51,Vector3(0.18,1.02,0.18),TIMBER)
		_ring(p+Vector3.UP*1.02,0.124,0.12,0.06,Color("d09960"))
		if i<count:
			for y: float in [0.4,0.8]:
				_box(p+Vector3(0.04,y,0.88),Vector3(0.13,0.15,1.76),Color("aa6034"))

# Street-side basin and a gilded finial echo the gate towers.
func _fountain(p: Vector3) -> void:
	_lathe(p,[Vector2(1.25,0),Vector2(1.25,.11),Vector2(1.04,.21),Vector2(1.04,.47)],SLATE,12)
	_lathe(p,[Vector2(1.04,.43),Vector2(1.17,.51),Vector2(1.17,.63),Vector2(1.09,.69),
			Vector2(.91,.69),Vector2(.90,.52)],CAP,12)
	_lathe(p,[Vector2(.95,.58),Vector2(0,.58)],Color("37cadf"),24)
	_lathe(p,[Vector2(.43,.55),Vector2(.42,.78),Vector2(.20,.97),Vector2(.20,1.27),
			Vector2(.59,1.51),Vector2(.60,1.61),Vector2(0,1.61)],LIMESTONE,12)
	_lathe(p,[Vector2(.52,1.62),Vector2(.0,1.62)],Color("42dcff"),16)
	_lathe(p,[Vector2(.20,1.61),Vector2(.11,1.82),Vector2(.21,2.0),Vector2(0,2.29)],GOLD,10)
	for i in 4:
		var u := Vector3(cos(i*PI*.5),0,sin(i*PI*.5))
		var w := u.cross(Vector3.UP)*.058
		for k in 6:
			var t := k/6.0
			var s := (k+1)/6.0
			var a := p+u*(.40+.48*t)+Vector3.UP*(1.63+.47*t-1.54*t*t)
			var b := p+u*(.40+.48*s)+Vector3.UP*(1.63+.47*s-1.54*s*s)
			_quad(a-w,b-w,b+w,a+w,Color("76e8ff"))

func _detail() -> void:
	_fountain(Vector3(-13.5,0,-8.0))
	for side: float in [-1.0,1.0]:
		for z: float in [23.0,46.0,67.0]:
			_lantern(Vector3(4.36,0,side*z))
		for x: float in [-20.5,-29.0,-42.0,-50.6]:
			_lantern(Vector3(x,0,side*3.38))
			_fence(x,4.45 if side>0 else -6.21,1)
			_crate(Vector3(x+0.92,0,side*4.29),0.91)
			_crate(Vector3(x+0.72,0.91,side*4.17),0.53)

# Curved leaves and tiny white blossoms share the ramparts surface.
func _wildflowers() -> void:
	for patch: Vector3 in [Vector3(4.9,0,14.2),Vector3(5.6,0,-13.4),Vector3(6.4,0,12.2),
			Vector3(4.7,0,-15.5),Vector3(5.8,0,15.7),Vector3(7.4,0,-12.4)]:
		var radius := _rng.randf_range(.27,.46)
		for i in 7:
			var angle := TAU*i/7.0
			var u := Vector3(cos(angle),0,sin(angle))
			var w := Vector3(-u.z,0,u.x)*radius*.23
			var mid := patch+(u*.47+Vector3.UP*.51)*radius
			var tip := patch+(u+Vector3.UP*_rng.randf_range(.42,.94))*radius
			var base := patch+Vector3.UP*.014
			var ridge := mid+Vector3.UP*.064
			_quad(base,mid-w,tip,ridge,Color("74bd24"))
			_quad(ridge,tip,mid+w,base,Color("b3dc2b"))
		if radius<.36:
			continue
		for i in 2:
			var bud := patch+Vector3(.07*i,radius*(1.08+.35*i),.23*i)
			_box(Vector3(bud.x,bud.y*.5,bud.z),Vector3(.022,bud.y,.022),Color("5a9628"))
			for k in 5:
				var a := TAU*k/5
				var dir := Vector3(.34*cos(a),.82*sin(a),cos(a))
				var petal := bud+dir*.083
				_lathe(petal,[Vector2(0,-.062),Vector2(.072,0),Vector2(0,.068)],Color.WHITE,7)
			_lathe(bud+Vector3(.06,0,0),[Vector2(0,-.06),Vector2(.069,0),Vector2(0,.062)],GOLD,7)

# 东侧木桥。中间通道与两岸道路齐平，两排桥桩延伸到水下。
func _crossing() -> void:
	var center := Vector3(River.CROSSING.x,0,River.CROSSING.y)
	var span := River.HALF_SPAN
	var rail := River.RAIL
	var ochre := Color("d68843")
	var iron := Color("54516a")
	_box(center+Vector3.DOWN*0.22,Vector3(2*span,0.28,2*rail+.22),TIMBER)
	for i in 24:
		var step := 2.0*span/24.0
		var board := center+Vector3((i+0.5)*step-span,-0.064,0.0)
		var shade := _tint(ochre,0.10)
		# Alternate the joints of the two boards spanning each widened course.
		var half := rail+.21+.032*sin(i*3.75)
		var joint := .82 if i%2==0 else -.82
		for end: float in [-1.,1.]:
			var offset := (joint+end*half)*.5
			var tint := shade if end<0. else shade.darkened(.045)
			_block(board+Vector3(0,0,offset),Vector3(step-.014,.17,half-end*joint-.016),tint,.028)
		for s: float in [-1.0,1.0]:
			_box(board+Vector3(0,0.09,s*(rail-.42)),Vector3(0.076,0.022,0.076),TIMBER)
	for s: float in [-1.0,1.0]:
		var edge := center+Vector3(0,0,s*rail)
		_box(edge+Vector3.DOWN*0.32,Vector3(2*span,0.46,0.49),Color("734333"))
		_box(edge+Vector3.UP*0.14,Vector3(2*span,0.28,0.34),TIMBER)
		for i in range(-3,4):
			var post := edge+Vector3(i*2.19,0,0)
			if absi(i)==3:
				_block(post+Vector3.DOWN*0.22,Vector3(1.27,1.77,1.18),SLATE,0.09)
				_block(post+Vector3.UP*0.74,Vector3(1.34,0.28,2*River.POST_RADIUS),CAP,0.09)
				_lantern(post+Vector3.UP*0.88)
			else:
				var pile := post-Vector3.UP*1.49
				var at_water := lerpf(.26,.22,(River.WATER_Y-pile.y)/2.68)
				water_contacts.append(Vector4(post.x,post.z,at_water,.45))
				_ring(pile,0.26,2.68,0.22,TIMBER,0.45)
				for y: float in [-0.51,0.32,1.02]:
					_ring(post+Vector3.UP*y,0.26,0.103,0.266,iron,0.46)
				_ring(post+Vector3.UP*1.19,0.25,0.105,0.19,ochre,0.46)
			if i==3:
				continue
			var mid := post+Vector3.RIGHT*1.095
			_box(mid+Vector3.UP*0.84,Vector3(2.21,0.21,0.25),Color("a85629"))
			_box(mid+Vector3.UP*0.956,Vector3(2.21,0.044,0.26),Color("efaf5f"))
			for dx: float in [-0.39,0.39]:
				_box(mid+Vector3(dx,0.50,0),Vector3(0.14,0.61,0.13),TIMBER)
	# 低矮的河卵石、浅滩芦苇，避开桥头。
	for side: float in [-1,1]:
		for i in 64:
			var z := _rng.randf_range(-86.,86.)
			if absf(z-center.z)<River.LANDING+1.2:
				continue
			var x := River.center(z)+side*(River.width_at(z)-1.16)
			var cluster := Vector3(x,River.WATER_Y,z)
			if River.shoal(z,side)>.48 or _rng.randf()<.32:
				for j in _rng.randi_range(1,3):
					var stone := cluster+Vector3(_rng.randf_range(-0.65,0.65),-0.17,_rng.randf_range(-0.62,0.62))
					var r := _rng.randf_range(0.25,0.68)
					var color := _tint(Color("8393a2"),0.20)
					var at_water := lerpf(r,r*.78,(River.WATER_Y-stone.y)/(r*.78))
					water_contacts.append(Vector4(stone.x,stone.z,at_water,.52))
					_ring(stone,r,r*0.78,r*0.78,color,0.52)
					_ring(stone+Vector3.UP*r*0.78,r*0.78,r*0.26,r*0.48,color.lightened(0.19),0.52)
			else:
				for j in 13:
					var angle := j*2.4
					var axis := Vector3(cos(angle),0,sin(angle))
					var foot := cluster+axis*(j*0.048)-Vector3.UP*0.19
					var width := Vector3(-axis.z,0,axis.x)*0.066
					var tip := foot+axis*0.24+Vector3.UP*_rng.randf_range(0.66,1.21)
					var bend := foot.lerp(tip,0.53)-axis*0.11
					var green := Color("90b441") if j%2==0 else Color("b3cb35")
					_quad(foot-width,foot+width,bend+width,bend-width,green)
					_quad(bend-width,bend+width,tip,tip,green.lightened(0.15))
					if j%5==0:
						_ring(tip-Vector3.UP*0.06,0.066,0.25,0.06,Color("af622a"))
