extends Node3D
## East curtain, local X points out into the meadow. All static sections share a mesh.
const River := preload("res://scripts/march_river.gd")
const LIMESTONE := Color("ffebd8")
const CAP := Color("fff3dd")
const SLATE := Color("aea1ba")
const TIMBER := Color("70402b")
const GOLD := Color("ffbb17")
const DARK := Color("46303b")

# Ground footprints of the curtain, towers, stairways and props along the wall.
# Gather these from mesh dimensions, before geometry is batched into Ramparts.
var _bases: Array[Rect2] = []
var _record_bases := true
# XZ, horizontal radius at water level, octagonal corner cut.
var water_contacts: Array[Vector4] = []
# 每个登墙口对应一段前垛墙。生成砌体时记录实际垛口和侧台站位。
var curtain_bays: Dictionary[float, PackedVector3Array] = {}
var platform_posts := PackedVector3Array()
var _mesh := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()
# 石墙和门洞采用固定尺度。中心净宽容纳六列，街道在出洞后放宽。
const HALF_GATE := 4.95
const ROAD_HALF := preload("res://scripts/march_streets.gd").HALF_STREET
const SPRING := 2.48
const CROWN := 6.05
const DECK := 9.30
const LIFT := 2.86
const TOP := 10.56
const WALK := 6.45
const TOWER_X := .63
const FLANK_X := .72
const GRILLE_X := 1.18
const RAIL_THICKNESS := .415
const IMPACT_X := GRILLE_X+RAIL_THICKNESS*.5
const GateBreak := preload("res://scripts/march_gate_break.gd")
const GATE_IRON := Color("494257")
const GATE_BARS := 13
const GATE_PITCH := (2.*HALF_GATE-.28)/(GATE_BARS-1)
const PASSAGE_HALF := 2.24
const TOWER_Z := HALF_GATE + 3.93
const FOOT_R := 3.65
const CROWN_R := 3.78
# 前沿贯通两塔，后侧单列阶梯接塔顶。垛口的中心线也是守军站位。
const DECK_HALF := TOWER_Z-CROWN_R
const REAR_STAIR := 3.12
const INNER_RIM_WIDTH := .56
const BAYS := 6
const MERLON := .84
const BAY_PITCH := (2.*DECK_HALF-MERLON)/BAYS
const BATTERY_Z := -26.0
const BATTERY_X := 1.35
const BATTERY_R := 4.35
const FLANK_R := 3.65
const OUTSIDE_LIMIT := BATTERY_X + BATTERY_R
const STONE := Color("f6dfbc")
const PLINTH := Color("918798")
const BELT := Color("4875bc")
const PAVERS := Color("f6d9b3")
const RIM := Color("fff0d4")
const SHADE := Color("ab9190")
var _grille := Node3D.new()
var _cloth: ShaderMaterial
var _hinge := 0.0
# 两处攻城墙段各有独立表面。游览和未受损时仍提供完整的 Ramparts 地面。
const BAY_CENTER := preload("res://scripts/march_approach.gd").WALL_GAP
const BAY_EDGE := 5.80
var _pieces: Array[SurfaceTool] = []
var _wall_shapes: Dictionary[int,ArrayMesh] = {}
var _removed := 0
var _ramparts: MeshInstance3D
var _intact: MeshInstance3D
var _broken: GateBreak
var _damage := 0.
var _bar_colors: Array[Color] = []

var open := false
var crossing := false
@export var silk: Shader
@export var stone: Shader
@export var toon: Shader

func _ready() -> void:
	_rng.seed = 983
	_cloth = ShaderMaterial.new()
	_cloth.shader = silk
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0,1.0]:
		_curtain(side)
		for z: float in [26,50,74,98]:
			_flank_platform(z*side)
		_gate_tower(TOWER_Z*side)
		_wall_access(side)
	_arch()
	_detail()
	_wildflowers()
	_ramparts = _finish(self,"Ramparts")
	var whole := _ramparts.mesh as ArrayMesh
	for part in _pieces:
		part.set_material(whole.surface_get_material(0))
		part.index()
		part.commit(whole)
	_pieces.clear()
	_wall_shapes[0] = whole
	$Trebuchet.position = Vector3(BATTERY_X,WALK,BATTERY_Z)
	_portcullis()
	_crossing()
	_finish(self,"RiverBridge")
	# 破门复用闸条的网格生成逻辑，但不能再登记一次静态占地。
	_record_bases = false

# 只在发生改变时切换实体网格，碰到两段同时被打穿也不重新生成整座城。
func detach_bay(index: int) -> void:
	var mask := _removed | (1<<index)
	if mask==_removed: return
	_removed = mask
	if not _wall_shapes.has(mask):
		var mesh := ArrayMesh.new()
		var original := _wall_shapes[0]
		for j in original.get_surface_count():
			if j>0 and (mask & (1<<(j-1)))!=0: continue
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,original.surface_get_arrays(j))
			mesh.surface_set_material(mesh.get_surface_count()-1,original.surface_get_material(j))
		_wall_shapes[mask] = mesh
	_ramparts.mesh = _wall_shapes[mask]

func restore_bays() -> void:
	_removed = 0
	_ramparts.mesh = _wall_shapes[0]

func bind_ground(material: ShaderMaterial) -> void:
	material.set_shader_parameter("half_gate",HALF_GATE)
	material.set_shader_parameter("road_half",ROAD_HALF)
	material.set_shader_parameter("tower",Vector3(TOWER_X,TOWER_Z,FOOT_R))
	material.set_shader_parameter("battery",Vector3(BATTERY_X,BATTERY_Z,BATTERY_R-.18))
	material.set_shader_parameter("flank",Vector2(FLANK_X,FLANK_R-.18))
	material.set_shader_parameter("grille_x",GRILLE_X)

func is_clear() -> bool:
	if _damage>0.:
		return _damage>=1.
	return open and _hinge >= 1.0

# 破门只暂时接管显示与通行；保留原有升降值，交还时不更改开关与过门队伍状态。
func set_breach(progress: float) -> void:
	var next := clampf(progress,0.,1.)
	if _damage==next:
		return
	_damage = next
	if _broken==null:
		_fracture()
	_intact.visible = _damage==0.
	_broken.visible = not _intact.visible
	_grille.position.y = smoothstep(0.,1.,_hinge)*LIFT if _intact.visible else 0.
	if _broken.visible:
		_broken.pose(_damage)

func _process(delta: float) -> void:
	var desired := 1.0 if open or crossing else 0.0
	if _hinge == desired:
		return
	_hinge = move_toward(_hinge,desired,delta*0.74)
	_grille.position.y = smoothstep(0.0,1.0,_hinge)*LIFT

func _finish(parent: Node3D, label: String) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	var mat := ShaderMaterial.new()
	if label=="Ramparts":
		mat.shader = stone
		mat.set_shader_parameter("gate",Vector3(TOWER_X,TOWER_Z,TOP))
		mat.set_shader_parameter("walk",WALK)
		mat.set_shader_parameter("deck",DECK)
	else:
		mat.shader = toon
	_mesh.set_material(mat)
	_mesh.index()
	item.mesh = _mesh.commit()
	parent.add_child(item)
	_mesh = SurfaceTool.new()
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	return item

# Winding is clockwise looking at the outer surface.
func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,arc := Vector2.ZERO) -> void:
	var normal := (c-a).cross(b-a).normalized()
	_mesh.set_normal(normal)
	_mesh.set_color(tint)
	# UV stores metres along a course. Avoid stretching the joints around the drums.
	var paving := tint==PAVERS and normal.y>.95
	var brick := (tint==STONE or tint==PLINTH or tint==BELT) and absf(normal.y)<.5
	_mesh.set_uv2(Vector2(1. if brick else 0.,1. if paving else 0.))
	for v: Vector3 in [a,b,c,a,c,d]:
		var uv := Vector2.ZERO
		if paving:
			uv = Vector2(v.x,v.z)
		elif brick:
			var run := v.z if absf(normal.x)>.7 else v.x
			if arc!=Vector2.ZERO:
				run = arc.x if v==a or v==d else arc.y
			uv = Vector2(run,v.y)
		_mesh.set_uv(uv)
		_mesh.add_vertex(v)

func _base(p: Vector3, half_size: Vector2) -> void:
	if _record_bases and absf(p.x)<5.0:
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

# Straight sections end inside each drum. The walkway stays level through every battery.
func _stone_span(side: float,last: float,end: float) -> void:
	var mid := Vector3(0,0,side*(last+end)*.5)
	var length := end-last
	_box(mid+Vector3.UP*(WALK*.5-.045),Vector3(4,WALK-.09,length),STONE)
	_box(mid+Vector3.UP*(WALK-.05),Vector3(4.3,.10,length),PAVERS)
	_box(mid+Vector3.UP*.44,Vector3(4.42,.88,length),PLINTH)
	_box(mid+Vector3.UP*1.04,Vector3(4.24,.32,length),BELT)
	_box(mid+Vector3.UP*1.23,Vector3(4.19,.10,length),LIMESTONE)
	_box(mid+Vector3.UP*(WALK-.35),Vector3(4.19,.21,length),SHADE)
	_box(mid+Vector3.UP*(WALK-.19),Vector3(4.36,.17,length),RIM)
	_base(mid,Vector2(2.49,length*.5))

func _curtain(side: float) -> void:
	var fixed := _mesh
	var bay := SurfaceTool.new()
	bay.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pieces.append(bay)
	var last := TOWER_Z+1.55
	for z: float in [26,50,74,98,106]:
		var end := z-2.
		if z==50.:
			_stone_span(side,last,BAY_CENTER-BAY_EDGE)
			_mesh = bay
			_stone_span(side,BAY_CENTER-BAY_EDGE,BAY_CENTER+BAY_EDGE)
			_mesh = fixed
			_stone_span(side,BAY_CENTER+BAY_EDGE,end)
		else:
			_stone_span(side,last,end)
		last = z+2.
	# The parapet is split at landings, not allowed to continue through the stairs.
	for face: float in [-1,1]:
		var flank := _rim_end(FLANK_X,FLANK_R,face)
		var first := _rim_end(BATTERY_X,BATTERY_R,face) if side<0. else flank
		_parapet(face,side,18.90 if face>0 else 21.1,26.-first,19.94)
		for z: float in [26,50,74]:
			var start := z+(first if z==26. else flank)
			var stop := z+24.-flank
			if face<0:
				_parapet(face,side,start,z+14.9,0.,bay if z==26. else null)
				_parapet(face,side,z+17.1,stop,0.,bay if z==26. else null)
			else:
				_parapet(face,side,start,stop,z+16.,bay if z==26. else null)
		_parapet(face,side,98.+flank,104)
	for z: float in [20,34,42,58,66,82,90]:
		_mesh = bay if z in [34.,42.] else fixed
		_buttress(side*z)
	for z: float in [19.94,42,66,90]:
		_mesh = bay if z==42. else fixed
		_town_stair(side,z)
	_mesh = fixed

func _parapet(face: float,side: float,start: float,end: float,landing := 0.,bay: SurfaceTool = null) -> void:
	var x := face*1.88
	var fixed := _mesh
	var from := start
	for edge: float in [BAY_CENTER-BAY_EDGE,BAY_CENTER+BAY_EDGE,end]:
		var until := minf(edge,end) if bay!=null else end
		if until<=from: continue
		var mid := (from+until)*.5
		_mesh = bay if bay!=null and absf(mid-BAY_CENTER)<BAY_EDGE else fixed
		_box(Vector3(x,WALK+.135,side*mid),Vector3(.62,.30,until-from),LIMESTONE)
		from = until
		if from>=end: break
	var manned := face>0. and landing>0.
	var n := maxi(2 if manned else 1,roundi((end-start)/1.94))
	for i in n:
		var p := Vector3(x,WALK+.60,side*lerpf(start,end,(i+.5)/n))
		_mesh = bay if bay!=null and absf(absf(p.z)-BAY_CENTER)<BAY_EDGE else fixed
		_block(p,Vector3(.68,.70,1.06),RIM,.055)
	_mesh = fixed
	if manned:
		var gaps := PackedVector3Array()
		for i in range(1,n):
			gaps.append(Vector3(.77,WALK,side*lerpf(start,end,float(i)/n)))
		curtain_bays[side*landing] = gaps

func _buttress(z: float) -> void:
	# Broad splayed foot, sloping face and a single dressed head below the string course.
	var p := Vector3(2.0,0,z)
	_base(p,Vector2(.90,.68))
	_block(p+Vector3(.34,.47,0),Vector3(1.06,.94,1.32),PLINTH,.055)
	_block(p+Vector3(.34,.995,0),Vector3(1.01,.17,1.29),LIMESTONE,.045)
	var a := p+Vector3(.73,1.04,-.53)
	var b := p+Vector3(.28,WALK-.51,-.53)
	var dz := Vector3.BACK*1.06
	_quad(a,a+dz,b+dz,b,STONE)
	for off: Vector3 in [Vector3.ZERO,dz]:
		_quad(a+off,b+off,b+off-Vector3.RIGHT*.31,a+off-Vector3.RIGHT*.76,STONE)
	_block(p+Vector3(.12,WALK-.49,0),Vector3(.60,.25,1.28),CAP,.04)

func _town_stair(side: float,landing: float) -> void:
	var p := Vector3(-3.65,0,landing*side)
	_box(p+Vector3.UP*(WALK*.5-.06),Vector3(3.34,WALK-.12,2.18),STONE)
	_box(p+Vector3.UP*(WALK-.065),Vector3(3.34,.13,2.18),PAVERS)
	_box(p+Vector3(-1.48,WALK+.22,0),Vector3(.38,.48,2.22),CAP)
	_box(p+Vector3(0,WALK+.22,1.0*side),Vector3(2.96,.48,.24),CAP)
	const COUNT := 30
	for i in COUNT:
		var h := WALK*(COUNT-i)/COUNT
		var step := p+Vector3(0,0,-side*(1.09+(i+.5)*.36))
		_box(step+Vector3.UP*(h*.5-.05),Vector3(3.17,h-.1,.36),STONE)
		_box(step+Vector3.UP*(h-.05),Vector3(3.19,.1,.36),PAVERS)
	_cheek(-5.13,side*(landing-11.89),side*(landing-1.09),0.,WALK,.36)
	# A paved landing on the inner side links the first step to the patrol street.
	for i in 6:
		_block(Vector3(-3.69-i*1.05,.003,side*(landing-12.88)),Vector3(1.045,.04,1.93),PAVERS,.018)

# The parapet runs continuously up the flight, with a raised cap above the infill.
func _cheek(x: float,z0: float,z1: float,y0: float,y1: float,width: float) -> void:
	var a := Vector3(x-width*.5,y0-.20,z0)
	var b := Vector3(x-width*.5,y1-.20,z1)
	var across := Vector3.RIGHT*width
	var up := Vector3.UP*.54
	_quad(a,b,b+up,a+up,LIMESTONE)
	_quad(b+across,a+across,a+across+up,b+across+up,LIMESTONE)
	for v: Vector3 in [a,b]:
		_quad(v,v+across,v+across+up,v+up,LIMESTONE)
	a += up-Vector3.RIGHT*.03
	b += up-Vector3.RIGHT*.03
	across.x += .06
	up = Vector3.UP*.14
	_quad(a,b,b+up,a+up,RIM)
	_quad(b+across,a+across,a+across+up,b+across+up,RIM)
	_quad(a+up,b+up,b+across+up,a+across+up,RIM)
	for v: Vector3 in [a,b]:
		_quad(v,v+across,v+across+up,v+up,RIM)

# 与门顶垛口、塔冠共享几何尺寸。返回站位地面坐标，后方留出贯通的楼梯和墙道。
func gate_posts(body_radius: float) -> PackedVector3Array:
	var posts := PackedVector3Array()
	for i in BAYS:
		var z := (i-(BAYS-1)*.5)*BAY_PITCH
		posts.append(Vector3(.86,DECK,z))
	# 塔顶沿前弧布防，相邻站位的直线距离取门楼垛口间距。
	var radius := CROWN_R-INNER_RIM_WIDTH-body_radius-.18
	var step := 2.*asin(BAY_PITCH/(2.*radius))
	for side: float in [-1.,1.]:
		var center := Vector3(TOWER_X,TOP,side*TOWER_Z)
		for i in range(-2,3):
			posts.append(center+Vector3(cos(i*step),0,sin(i*step))*radius)
	return posts

func _wall_access(side: float) -> void:
	# Stepped access at either end of each drum, linked by a clear level deck.
	var outer := TOWER_Z+CROWN_R
	_flight(side,REAR_STAIR,DECK_HALF,DECK,TOP,6,-2.03,0.)
	_cheek(-1.98,side*REAR_STAIR,side*DECK_HALF,DECK,TOP,.50)
	_cheek(0.,side*REAR_STAIR,side*DECK_HALF,DECK,TOP,.10)
	# 半幅梯以外是塔台落差，用矮墙收住边缘。
	_box(Vector3(.81,TOP+.14,side*(DECK_HALF+.15)),Vector3(1.64,.36,.30),CAP)
	_flight(side,outer,18.90,TOP,WALK,19,-2.03,2.03)
	for face: float in [-1.,1.]:
		_cheek(face*1.88,side*outer,side*18.90,TOP,WALK,.50)
		var reach := _rim_end(TOWER_X,CROWN_R,face)
		for sign_z: float in [-1.,1.]:
			var middle := TOWER_Z+sign_z*(CROWN_R+reach)*.5
			_box(Vector3(face*1.88,TOP+.14,side*middle),Vector3(.56,.34,CROWN_R-reach+.035),CAP)
	for i in 4:
		_block(Vector3(4.41+i*1.26,.036,side*(ROAD_HALF+.16)),Vector3(1.246,.11,.33),CAP,.035)

func _flight(side: float,start: float,end: float,y0: float,y1: float,count: int,x0: float,x1: float) -> void:
	var x := (x0+x1)*.5
	var width := x1-x0
	var rise := (y1-y0)/count
	var pitch := (end-start)/count
	var bottom := minf(y0,y1)-.16
	for i in count:
		var h := y0+rise*i+maxf(rise,0.)
		var z := side*(start+(i+.5)*pitch)
		_box(Vector3(x,(bottom+h-.09)*.5,z),Vector3(width-.03,h-bottom-.09,pitch),STONE)
		_box(Vector3(x,h-.05,z),Vector3(width,.10,pitch),PAVERS)

# Intersection of straight parapet axis and the centreline of the curved cap.
func _rim_end(x: float,radius: float,face: float) -> float:
	var r := radius-.285
	var dx := 1.88-x*face
	return sqrt(r*r-dx*dx)

func _gate_tower(z: float) -> void:
	var p := Vector3(TOWER_X,0,z)
	_drum(p,3.26,FOOT_R,CROWN_R,TOP)
	# Keep clear landings under the two cut-outs in the crown.
	for side: float in [-1,1]:
		var base := WALK-.16 if side*signf(z)>0. else DECK-.11
		var joint := p+Vector3(-TOWER_X,0,side*(CROWN_R-1.24))
		_box(joint+Vector3.UP*((TOP+base-.17)*.5),Vector3(4.03,TOP-base-.17,2.48),STONE)
		_box(joint+Vector3.UP*(TOP-.10),Vector3(4.04,.186,2.48),PAVERS)
	for angle: float in [-.76,.76]:
		var slot := p+Vector3(cos(angle)*3.26,6.46,sin(angle)*3.26)
		_block(slot,Vector3(.13,1.48,.52),SHADE,.03,-angle)
		_box(slot+Vector3(cos(angle),0,sin(angle))*.071,Vector3(.087,1.15,.22),DARK,-angle)
		_block(slot-Vector3.UP*.73,Vector3(.29,.16,.63),RIM,.037,-angle)
	_banner(p+Vector3(3.38,TOP-1.52,0),1.80,3.90)

func _flank_platform(z: float) -> void:
	var battery := z==BATTERY_Z
	var r := BATTERY_R if battery else FLANK_R
	var p := Vector3(BATTERY_X if battery else FLANK_X,0,z)
	_drum(p,r-.55,r-.18,r,WALK)

func _drum(p: Vector3,body: float,foot: float,rim: float,height: float) -> void:
	_base(p,Vector2.ONE*foot)
	_lathe(p,[Vector2(foot,0),Vector2(foot,.68),Vector2(foot-.10,.88),
			Vector2(body+.13,.88)],PLINTH)
	_lathe(p,[Vector2(body+.13,.88),Vector2(body+.13,1.20)],BELT)
	_lathe(p,[Vector2(body+.13,1.2),Vector2(body+.13,1.29),Vector2(body,1.36)],LIMESTONE)
	_lathe(p,[Vector2(body,1.36),Vector2(body,height-.89)],STONE)
	_lathe(p,[Vector2(body,height-.89),Vector2(body+.12,height-.81),
			Vector2(rim-.08,height-.43),Vector2(rim-.08,height-.34)],SHADE)
	_lathe(p,[Vector2(rim-.08,height-.34),Vector2(rim,height-.26),
			Vector2(rim,height-.04),Vector2(rim-.05,height)],CAP)
	_lathe(p,[Vector2(rim-.05,height),Vector2(0,height)],PAVERS)
	# Corbels and parapets remain off the two axial approaches.
	for i in 20:
		var a := TAU*(i+.5)/20.
		var u := Vector3(cos(a),0,sin(a))
		if absf(p.x+u.x*body)>2.16:
			_block(p+u*(body+.136)+Vector3.UP*(height-.83),Vector3(.45,.67,.45),LIMESTONE,.05,-a)
	for face: float in [-1.,1.]:
		var axis := 0. if face>0 else PI
		var radius := rim-.285
		var half_angle := acos((1.88-p.x*face)/radius)
		var n := maxi(2,roundi(2.*half_angle*radius/1.93))
		if height==WALK and face>0.:
			# 两侧外垛口之间留出器械轴线。普通侧台三人按弧线展开，后侧留给通行。
			var battery := p.z==BATTERY_Z
			var angle := half_angle*(1.-2./n)
			var distance := rim-INNER_RIM_WIDTH-.88
			if not battery:
				angle = maxf(angle,.70)
				platform_posts.append(p+Vector3(distance,WALK,0))
			for side: float in [-1.,1.]:
				platform_posts.append(p+Vector3(distance*cos(angle),WALK,side*distance*sin(angle)))
		for i in n:
			var mid := axis+lerpf(-half_angle,half_angle,(i+.5)/n)
			var u := Vector3(cos(mid),0,sin(mid))
			_block(p+u*radius+Vector3.UP*(height+.60),Vector3(.64,.7,1.04),RIM,.054,-mid)
		for i in n*4:
			var a := axis+lerpf(-half_angle,half_angle,i/(n*4.))
			var b := axis+lerpf(-half_angle,half_angle,(i+1)/(n*4.))
			var u := Vector3(cos(a),0,sin(a))
			var v := Vector3(cos(b),0,sin(b))
			var deck := p+Vector3.UP*(height-.035)
			var up := Vector3.UP*.34
			var l := deck+u*rim
			var m := deck+v*rim
			var j := deck+u*(rim-INNER_RIM_WIDTH)
			var k := deck+v*(rim-INNER_RIM_WIDTH)
			_quad(l,m,m+up,l+up,LIMESTONE)
			_quad(k,j,j+up,k+up,LIMESTONE)
			_quad(l+up,m+up,k+up,j+up,CAP)
			if i==0:
				_quad(j,l,l+up,j+up,LIMESTONE)
			if i==n*4-1:
				_quad(m,k,k+up,m+up,LIMESTONE)

# Y axis lathe. All profile points are (radius,height), from bottom to top.
func _lathe(p: Vector3, profile: Array[Vector2], col: Color, count := 40) -> void:
	for i in count:
		var angle := TAU*i/count
		var next := TAU*((i+1)%count)/count
		var u := Vector3(cos(angle),0,sin(angle))
		var v := Vector3(cos(next),0,sin(next))
		for j in range(1,profile.size()):
			var a := profile[j-1]
			var b := profile[j]
			var low := p+Vector3.UP*a.y
			var high := p+Vector3.UP*b.y
			var span := roundf(a.x*TAU/1.34)*1.34/count
			_quad(low+u*a.x,low+v*a.x,high+v*b.x,high+u*b.x,col,Vector2(i*span,(i+1)*span))

# Elliptic intrados and radial voussoirs. The central slot carries a single vertical grille.
func _arch_point(angle: float,x: float,band := 0.) -> Vector3:
	return Vector3(x,SPRING+(CROWN-SPRING+band)*cos(angle),(HALF_GATE+band)*sin(angle))

func _arch() -> void:
	const BLOCKS := 15
	for s: float in [-1,1]:
		_box(Vector3(0,DECK*.5-.125,s*(HALF_GATE+1.99)),Vector3(PASSAGE_HALF*2.,DECK-.25,3.98),STONE)
	for face: float in [-1,1]:
		for s: float in [-1,1]:
			for i in 4:
				var h := SPRING/4
				_block(Vector3(face*2.4,h*(i+.5),s*(HALF_GATE+.37)),Vector3(.48,h-.012,.74),CAP,.031)
			_block(Vector3(face*2.4,SPRING-.04,s*(HALF_GATE+.44)),Vector3(.60,.22,.88),RIM,.042)
			_block(Vector3(face*2.4,.32,s*(HALF_GATE+.47)),Vector3(.68,.64,.94),PLINTH,.042)
		for i in BLOCKS:
			var a := PI*(float(i)/BLOCKS-.5)
			var b := PI*(float(i+1)/BLOCKS-.5)
			var l := _arch_point(a,face*PASSAGE_HALF)
			var r := _arch_point(b,face*2.24)
			var u := _arch_point(a,GRILLE_X+face*.34)
			var v := _arch_point(b,GRILLE_X+face*.34)
			_quad(l,r,Vector3(r.x,DECK-.26,r.z),Vector3(l.x,DECK-.26,l.z),STONE)
			_quad(l,u,v,r,SHADE)
			_quad(v,u,Vector3(u.x,DECK-.26,u.z),Vector3(v.x,DECK-.26,v.z),PLINTH)
			var key := 2*i+1==BLOCKS
			var lip := face*(2.79 if key else 2.61)
			var band := 1.03 if key else .74
			var p := _arch_point(a+.002,lip)
			var q := _arch_point(b-.002,lip)
			var m := _arch_point(a+.002,lip,band)
			var n := _arch_point(b-.002,lip,band)
			var back := Vector3.RIGHT*(face*2.23-lip)
			_quad(p,q,n,m,RIM if key else _tint(CAP,.057))
			_quad(p,p+back,q+back,q,LIMESTONE)
			_quad(m,n,n+back,m+back,CAP)
			_quad(p,m,m+back,p+back,SHADE)
			_quad(n,q,q+back,n+back,SHADE)
		_box(Vector3(face*2.26,DECK-.47,0),Vector3(.23,.22,2*HALF_GATE+2.1),SHADE)
		for i in range(-4,5):
			_block(Vector3(face*2.29,DECK-.68,i*1.32),Vector3(.38,.55,.42),LIMESTONE,.035)
		var span := DECK_HALF if face>0 else REAR_STAIR
		_box(Vector3(face*1.98,DECK+.14,0),Vector3(.58,.30,2.*span),LIMESTONE)
		var count := BAYS+1 if face>0 else 3
		var pitch := BAY_PITCH if face>0 else REAR_STAIR*2./count
		for i in count:
			var z := (i-(count-1)*.5)*pitch
			_block(Vector3(face*1.98,DECK+.60,z),Vector3(.65,.7,MERLON if face>0 else 1.11),RIM,.06)
	_box(Vector3(0,DECK-.135,0),Vector3(4.79,.27,2*HALF_GATE+3.55),PAVERS)

func _portcullis() -> void:
	_grille.name = "Portcullis"
	_grille.position.x = GRILLE_X
	add_child(_grille)
	for i in GATE_BARS:
		_bar_colors.append(_tint(Color("d48748"),.08))
		_gate_bar(i,.18,6.14)
	_gate_rails(0,7,-HALF_GATE,HALF_GATE)
	_intact = _finish(_grille,"OakAndIron")

func _gate_bar(i: int, bottom: float, top: float) -> void:
	var p := Vector3(0,0,(i-6)*GATE_PITCH)
	_block(p+Vector3.UP*((bottom+top)*.5),Vector3(.29,top-bottom,.20),_bar_colors[i],.027)
	if bottom<.2:
		_block(p+Vector3.UP*.42,Vector3(.35,.40,.27),GATE_IRON,.025)
		_ring(p,.024,.26,.132,GATE_IRON)
	else:
		_box(p+Vector3.UP*bottom,Vector3(.27,.022,.18),TIMBER)
	for face: float in [-1,1]:
		for h: float in [.81,2.5,4.19]:
			if bottom<h and h<top:
				_box(p+Vector3(.23*face,h,0),Vector3(.08,.104,.108),Color("d89d5c"))

func _gate_rails(start: int, end: int, left: float, right: float) -> void:
	for i in range(start,end):
		var h := .81+.845*i
		var tint := GATE_IRON if i%2==0 else Color("d48748")
		_block(Vector3(0,h,(left+right)*.5),Vector3(RAIL_THICKNESS,.16,right-left),tint,.023)

func _fracture() -> void:
	_broken = GateBreak.new()
	_broken.name = "Break"
	_grille.add_child(_broken)
	# 不重新抽取材质。断口位于第三、四根横撑之间，端柱保留在门洞的两侧。
	var cuts := PackedFloat32Array()
	for i in GATE_BARS:
		var cutoff := .18 if i==0 or i==GATE_BARS-1 else 2.94+.223*sin(i*2.39)
		cuts.append(cutoff)
		_gate_bar(i,cutoff,6.14)
	_gate_rails(3,7,-HALF_GATE,HALF_GATE)
	var margin := HALF_GATE-.29
	_gate_rails(0,3,-HALF_GATE,-margin)
	_gate_rails(0,3,margin,HALF_GATE)
	_finish(_broken,"Header")
	for section: Vector2i in GateBreak.SECTIONS:
		for i in range(section.x,section.y+1):
			_gate_bar(i,.18,cuts[i])
		var left := -margin if section.x==1 else (section.x-6.5)*GATE_PITCH
		var right := margin if section.y==GATE_BARS-2 else (section.y-5.5)*GATE_PITCH
		_gate_rails(0,3,left,right)
		_broken.attach(_finish(_broken,"Section%d"%section.x))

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

func _detail() -> void:
	for side: float in [-1.0,1.0]:
		for z: float in [46.0,67.0]:
			_lantern(Vector3(4.36,0,side*z))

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
