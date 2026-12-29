extends MeshInstance3D
## 东侧河谷。地面、浅滩、水线和植被避让按同一条岸线生成。
const Approach := preload("res://scripts/march_approach.gd")
const CROSSING := Approach.CROSSING
const HALF_SPAN := 7.0
# Six files at the garrison's spacing plus a clear shoulder at each abutment.
const FILES := 6
const SPACING := 1.43
const FILE_SPAN := (FILES-1)*SPACING
const POST_RADIUS := .67
const RAIL := FILE_SPAN*.5+POST_RADIUS+1.30
const LANDING := RAIL+.8
const WATER_Y := -0.89
const STEP := 0.5
const SEGMENTS := 430
const SHORE_INSET := 1.20
const COLUMNS := 16
@export var current: ShaderMaterial
@export var bank: ShaderMaterial

static func center(z: float) -> float:
	var t := z-CROSSING.y
	return CROSSING.x + smoothstep(LANDING,20.0,absf(t)) * (sin(t*0.137)*3.3 + sin(t*0.32)*0.74)

static func width_at(z: float) -> float:
	var t := z-CROSSING.y
	return 5.8 + smoothstep(LANDING,14.0,absf(t)) * (1.14*sin(0.294*t)+0.36*sin(1.14*t))

static func lane_x(z: float) -> float:
	return 7.3+sin(z*0.25)*0.56+1.48*(1.0-smoothstep(3.0,11.0,absf(z)))

static func road_z(x: float) -> float:
	# Keep the whole landing straight and turn gradually out on the plain.
	if x>CROSSING.x:
		return CROSSING.y+7.*smoothstep(10.,40.,x-CROSSING.x)
	var bend := smoothstep(10.,27.,x)*sin((x-10.)*.113)*.94
	return lerpf(CROSSING.y,bend,smoothstep(12.,39.,CROSSING.x-x))

static func clearance(x: float,z: float) -> float:
	return absf(x-center(z))-width_at(z)

# Distance from the bank crest. More samples around the eroded shelf.
const OFFSETS := [0.,.45,.95,1.55,2.3,3.2,4.4,5.8,7.3,8.8,10.3,11.8,13.3,
	14.8,16.3,17.8,19.3,20.8,22.3,23.8,25.3,26.8,28.3,29.8,31.3,33.,35.,36.5,38.,40.,42.,44.,46.,48.,56.,66.]
# The west ramp leads to the north spur. Its south face overlooks the road.
const RIDGE_Z := Approach.RIDGE_Z
const CREST_Y := 4.6
const CREST := Rect2(34.,RIDGE_Z-24.,10.,9.)
const DROP_ZONE := Rect2(34.,RIDGE_Z-10.,10.,5.)
const RAMP := Rect2(19.,RIDGE_Z-26.,15.,9.2)

static func _headland(x: float,z: float) -> float:
	z -= RIDGE_Z
	if z < -42. or z > -9. or x>54.:
		return 0.
	# Almost linear climb, with rounded transitions at the toe and crown.
	var t := clampf((x-21.)/11.5,0.,1.)
	var climb := lerpf(t,smoothstep(0.,1.,t),.185)
	var lip := -13.95+.68*sin(x*.47)+.15*cos(x*1.53)
	var face := smoothstep(27.,33.,x)
	var shoulder := smoothstep(44.25,49.5,x)
	var run := lerpf(2.15,1.7,face)
	var front := lerpf(-16.75,lip,face)
	var rise := 1.-lerpf(smoothstep(front,front+run,z),smoothstep(-20.,-10.65,z),shoulder)
	var flank := 1.-smoothstep(44.8,50.1,x+.24*sin(z*.51))
	return CREST_Y*climb*rise*flank*smoothstep(-33.,-26.5,z)

# Ridge centres, half extents and heights. The central deployment area stays level.
const SPURS := [
	[30.,27.5,14.,10.,.85], [42.,26.,11.,11.,.38],
	[36.,-25.,14.,9.,.61], [37.,-72.,18.,12.,3.55], [66.,-52.,18.,16.,4.5],
	[42.,53.,25.,16.,4.3], [62.,64.,16.,21.,6.8], [84.,50.,19.,16.,2.95],
	[92.,-48.,14.,23.,3.3], [95.,25.,9.,15.,1.4],
	[121.,-30.,14.,16.,4.1],[131.,-38.,21.,14.,3.3],[121.,32.,15.,15.,4.2],
	[139.,24.,18.,19.,2.3], [149.,-18.,16.,24.,2.3]]
var _rows: Array[PackedFloat32Array] = []
# Half-metre cells over the west headland prevent long diagonal creases.
var _west := PackedFloat32Array()
var _east := PackedFloat32Array(OFFSETS)

# Keep the steep end of the ridge on a world-aligned lattice even as the
# bank meanders. Only the shallow strip from the water to WEST_JOIN stretches.
const WEST_JOIN := CROSSING.x-14.
const JOIN_D := 8.
const SHELF_D := 1.55

static func _west_d(rim: float,u: float) -> float:
	if u<=SHELF_D:
		return u
	if u>=JOIN_D:
		return rim-WEST_JOIN+u-JOIN_D
	return lerpf(SHELF_D,rim-WEST_JOIN,(u-SHELF_D)/(JOIN_D-SHELF_D))


static func shoal(z: float,side: float) -> float:
	var phase := side*(sin(z*.255+.9)+.39*sin(z*.62-.7))+.13*sin(1.65*z)
	return smoothstep(-.54,.84,phase)*smoothstep(LANDING,10.0,absf(z-CROSSING.y))

static func _height(x: float,z: float,d: float,bar: float) -> float:
	if x<21. or absf(z)>92. or (x>CROSSING.x and d>=56.):
		return 0.
	var cut := smoothstep(LANDING,10.0,absf(z-CROSSING.y))*(1.-smoothstep(86.,92.,absf(z)))
	var shelf := (.14-.78*bar+.09*sin(z*1.73))*cut*(1.-smoothstep(0.,1.6+bar*2.,d))
	var hill := 0.
	for spur: Array in SPURS:
		var v: float = (z-spur[1])/spur[3]
		if absf(v)>=1.0:
			continue
		var u: float = (x-spur[0])/spur[2]+v*.31
		var t := maxf(0.,1.-u*u-v*v)
		hill += t*t*spur[4]
	hill *= (1.+.055*sin(x*.47+z*.39)+.035*cos(z*.79))
	hill *= smoothstep(0.,4.,d)*smoothstep(4.,9.,absf(z-road_z(x)))
	# 预留两翼直墙下的轮道。前场起伏在轮道前缓和落地，机位与桥头在平地上。
	hill *= smoothstep(21.,29.5,x)
	if x<CROSSING.x:
		var lane := absf(absf(z)-Approach.WALL_GAP)
		hill *= smoothstep(Approach.HALF_TRACK+1.,Approach.HALF_TRACK+7.,lane)
		var apron := maxf(smoothstep(33.,45.,absf(z)),1.-smoothstep(43.,50.,x))
		hill *= apron
	else:
		hill *= (1.-smoothstep(48.,56.,d))*smoothstep(12.,22.,absf(z-CROSSING.y))
	var bluff := _headland(x,z)*smoothstep(0.,3.5,d)
	return shelf+maxf(hill,bluff)

func _edge(z: float, side: float) -> PackedVector3Array:
	var outer := center(z)+side*width_at(z)
	var bar := shoal(z,side)
	var lip := Vector3(outer,_height(outer,z,0.,bar),z)
	var cut := smoothstep(LANDING,10.0,absf(z-CROSSING.y))
	var wear := (.12*sin(z*1.6+side)+.097*sin(z*.63))*cut
	var depth := lip.y-WATER_Y
	return PackedVector3Array([lip,
			lip+Vector3((-.32+wear*.48)*side,-depth*(.19-wear*.34),0),
			lip+Vector3((-.68+wear)*side,-depth*(.67-wear),0),
			lip+Vector3(-SHORE_INSET*side,-depth,0),lip+Vector3(-1.32*side,-depth-.32,0)])

# Sample the actual triangle under each root, including the diagonal between rows.
func surface_y(x: float,z: float) -> float:
	var side := signf(x-center(z))
	var row := floori(z/STEP)+SEGMENTS
	if row<0 or row>=2*SEGMENTS or x<19.0:
		return 0.
	var f := z/STEP-floorf(z/STEP)
	var z0 := (row-SEGMENTS)*STEP
	var left := center(z0)+side*width_at(z0)
	var right := center(z0+STEP)+side*width_at(z0+STEP)
	var rim := lerpf(left,right,f)
	var d := (x-rim)*side
	var offsets := _west if side<0 else _east
	var key := d
	if side<0 and d>SHELF_D:
		if x<=WEST_JOIN:
			key = JOIN_D+WEST_JOIN-x
		else:
			key = lerpf(SHELF_D,JOIN_D,(d-SHELF_D)/(rim-WEST_JOIN-SHELF_D))
	if key>=offsets[-1]:
		return 0.
	var j := maxi(0,offsets.bsearch(key)-1)
	var u := clampf(inverse_lerp(offsets[j],offsets[j+1],key),0.,1.)
	# Barycentric weights on a strip whose two row widths may differ.
	if side<0 and key>SHELF_D and key<JOIN_D:
		var pos := u*(rim-WEST_JOIN-SHELF_D)
		var width_a := left-WEST_JOIN-SHELF_D
		var width_b := right-WEST_JOIN-SHELF_D
		var diag := (1.-f)*width_a
		u = pos/width_a if pos<=diag else 1.-f+(pos-diag)/width_b
	var k := row if side<0 else row+2*SEGMENTS+1
	var a := _rows[k]
	var b := _rows[k+1]
	if u+f<=1.:
		return a[j]+u*(a[j+1]-a[j])+f*(b[j]-a[j])
	return b[j+1]+(1.-u)*(b[j]-b[j+1])+(1.-f)*(a[j+1]-b[j+1])

func _plain(st: SurfaceTool,side: float) -> void:
	var offsets := _west if side<0 else _east
	var stride := offsets.size()+1
	var start := 0 if side<0 else (_west.size()+1)*(2*SEGMENTS+1)
	for i in range(-SEGMENTS,SEGMENTS+1):
		var z := i*STEP
		var rim := center(z)+side*width_at(z)
		var bar := shoal(z,side)
		var row := PackedFloat32Array()
		for u: float in offsets:
			var d := _west_d(rim,u) if side<0 else u
			var x := rim+side*d
			var y := _height(x,z,d,bar)
			row.append(y)
			st.set_uv(Vector2(d,bar))
			st.add_vertex(Vector3(x,y,z))
		_rows.append(row)
		st.set_uv(Vector2(170.,0.))
		st.add_vertex(Vector3(215.*side,0,z))
		if i==-SEGMENTS:
			continue
		for j in stride-1:
			var a := start+(i+SEGMENTS-1)*stride+j
			var b := a+stride
			if side<0:
				for index in [a,b,a+1,b,b+1,a+1]:
					st.add_index(index)
			else:
				for index in [a,a+1,b,b,a+1,b+1]:
					st.add_index(index)

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	st.set_normal(n)
	st.set_color(tint)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)
	if c!=d:
		st.add_vertex(a)
		st.add_vertex(d)
		st.add_vertex(c)

# Trace the actual south-facing contour. The cap returns inside the slope,
# leaving the walking surface and both takeoff and landing rectangles intact.
func _rock_section(x: float,bulge: float,split: float) -> PackedVector3Array:
	var high := surface_y(x,RIDGE_Z-18.)
	var end_fade := smoothstep(25.,29.,x)*(1.-smoothstep(43.,47.4,x))
	var points := PackedVector3Array()
	for ratio: float in [.02,split-.125,split,split+.023,.70+.27*split,.94]:
		var lo := RIDGE_Z-18.
		var hi := RIDGE_Z-10.
		for i in 11:
			var mid := (lo+hi)*.5
			if surface_y(x,mid)>high*ratio:
				lo = mid
			else:
				hi = mid
		points.append(Vector3(x,high*ratio,lo))
	var jut := PackedFloat32Array([.95,.44,.22,.025,.095,-.75])
	for i in points.size():
		points[i].z = minf(RIDGE_Z-10.28,points[i].z+bulge+jut[i]-(1.-end_fade)*1.14)
		points[i].y *= .54+.46*end_fade
	points[0].y = -.22
	points[-1].z -= bulge
	points[-1].y -= .23+.42*(1.-end_fade)
	return points

func _bluff() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1808
	var tones := [Color("787382"),Color("a29ca4"),Color("746a76"),Color("a69d98"),Color("b4ae93")]
	var prev := _rock_section(25.5,-.9,.44)
	var x := 26.
	while x<47.6:
		var width := minf(47.6-x,rng.randf_range(1.12,2.97))
		var ledge := .44+.14*sin(x*.79)+rng.randf_range(-.056,.056)
		var depth := rng.randf_range(.16,1.14)
		var tone := rng.randf_range(.85,1.11)
		for k in 3:
			var t: float = [.16,.67+.15*sin(x),1.][k]
			var face: float = [.81+.18*sin(x),1.,.46][k]
			var p := x+width*t
			var jut := lerpf(depth*face,-1.3,smoothstep(45.4,47.4,p))
			var next := _rock_section(p,jut,ledge+sin(p*1.6)*.085)
			# Wind the fractures away from vertical without shifting the rim.
			for i in range(1,4):
				next[i].x += .25*sin(p*.85+next[i].y*.72)
				next[i].z = minf(RIDGE_Z-10.3,next[i].z+.18*cos(p*1.5+i*.86))
			next[4].y -= .35*(.5+.5*sin(p*1.7))
			for j in tones.size():
				var color: Color = tones[j]*tone
				if j in [1,2] and (depth<.77 or cos(p*.85)<.05):
					color = tones[3]*tone
				if j==4 and (sin(p*.64)>.1 or depth<.4):
					color = Color("8dad4b")
				color.a = 1.
				_quad(st,prev[j],next[j],next[j+1],prev[j+1],color)
			prev = next
		x += width
	# Angular foot stones embedded in the non-walkable strip, short of the landing.
	for ledge: Vector3 in [Vector3(28.4,-14.5,.94),Vector3(29.3,-13.65,1.64),
			Vector3(30.6,-13.4,.74),Vector3(35.2,-11.5,.61),Vector3(36.3,-11.34,1.24),
			Vector3(37.3,-11.1,.48),Vector3(40.3,-11.84,1.12),
			Vector3(44.8,-11.87,.62),Vector3(45.9,-12.14,1.62),Vector3(47.,-12.81,1.16)]:
		var base := Vector3(ledge.x,0.,RIDGE_Z+ledge.y)
		var size := ledge.z
		var ring := PackedVector3Array()
		var cap := PackedVector3Array()
		for k in 6:
			var a := TAU*k/6.+ledge.x
			var r := Vector3(cos(a),0.,.59*sin(a))*size
			ring.append(base+r-Vector3.UP*.19)
			cap.append(base+r*.68+size*Vector3(.11,.78+.17*cos(a),-.15))
		var top := base+Vector3(.08,.94,-.22)*size
		for k in 6:
			var n := (k+1)%6
			_quad(st,ring[n],ring[k],cap[k],cap[n],Color("908b91"))
			_quad(st,cap[n],cap[k],top,top,Color("bdb2a2"))
	st.index()
	_attach(st,"Outcrop",bank,true)

func _attach(st: SurfaceTool,label: String,mat: ShaderMaterial,casts: bool) -> void:
	st.set_material(mat)
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = st.commit()
	if not casts:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)

# One row per metre along the river, one record per nearby solid.
# Packing the actual waterline footprints keeps foam independent of camera angle.
func contact_table(contacts: Array[Vector4]) -> Image:
	var rows := {}
	var capacity := 0
	for hit in contacts:
		for z in range(floori(hit.y-1.8),ceili(hit.y+3.2)):
			if not rows.has(z):
				rows[z] = []
			rows[z].append(hit)
			capacity = maxi(capacity,rows[z].size())
	var half := ceili(SEGMENTS*STEP)
	var data := Image.create(capacity+1,2*half,false,Image.FORMAT_RGBAF)
	for z: int in rows:
		if z < -half or z >= half:
			continue
		var items: Array = rows[z]
		data.set_pixel(0,z+half,Color(float(items.size()),0,0,1))
		for i in items.size():
			var hit: Vector4 = items[i]
			data.set_pixel(i+1,z+half,Color(hit.x,hit.y,hit.z,hit.w))
	return data

func bind_contacts(contacts: Array[Vector4]) -> void:
	current.set_shader_parameter("contacts",ImageTexture.create_from_image(contact_table(contacts)))

# Longitudinal UV follows the centreline. Equal UV speed carries ripples through bends.
func _water_row(st: SurfaceTool,z: float,length_along: float) -> void:
	var x := center(z)
	var half_width := width_at(z)-SHORE_INSET
	# Smooth the tangent over a channel width so crests turn across a bend
	# without folding the shorter inside bank back on itself.
	var tangent := Vector2(center(z+4.5)-center(z-4.5),9.0).normalized()
	for j in COLUMNS+1:
		var lateral := 2.0*j/COLUMNS-1.0
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(lateral,length_along+half_width*lateral*tangent.x*.78))
		st.set_uv2(Vector2(half_width,tangent.x))
		st.add_vertex(Vector3(x+half_width*lateral,WATER_Y,z))

func _channel(st: SurfaceTool) -> void:
	var length_along := 0.0
	_water_row(st,-SEGMENTS*STEP,length_along)
	for i in range(-SEGMENTS,SEGMENTS):
		var z := i*STEP
		length_along += Vector2(center(z+STEP)-center(z),STEP).length()
		_water_row(st,z+STEP,length_along)
		for j in COLUMNS:
			var a := (i+SEGMENTS)*(COLUMNS+1)+j
			var b := a+COLUMNS+1
			for index in [a,a+1,b,b,a+1,b+1]:
				st.add_index(index)

func _ready() -> void:
	_west = PackedFloat32Array([0.,.45,.95,1.55,2.3,3.2,4.,4.8,5.6,6.4,7.2])
	# 河桥后移后，仍在北坡和岩壁保留半米采样，其余展开面用一米网格。
	for x in range(int(WEST_JOIN),49,-1):
		_west.append(JOIN_D+WEST_JOIN-x)
	for step in range(99,35,-1):
		_west.append(JOIN_D+WEST_JOIN-step*.5)
	_west.append(JOIN_D+WEST_JOIN)
	var plain := SurfaceTool.new()
	var slope := SurfaceTool.new()
	var water := SurfaceTool.new()
	for st: SurfaceTool in [plain,slope,water]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.,1.]:
		_plain(plain,side)
	plain.generate_normals()
	var steep := [Color("92b644"),Color("b78357"),Color("d3a36a"),Color("568884")]
	var beach := [Color("f8d18c"),Color("ffdc9a"),Color("f2c785"),Color("568884")]
	for i in range(-SEGMENTS,SEGMENTS):
		var z := i*STEP
		for side: float in [-1.0,1.0]:
			var a := _edge(z,side)
			var b := _edge(z+STEP,side)
			if side<0:
				var temp := a
				a = b
				b = temp
			var bar := shoal(z+STEP*.5,side)
			for j in 4:
				_quad(slope,a[j],a[j+1],b[j+1],b[j],steep[j].lerp(beach[j],bar))
	_channel(water)
	slope.index()
	mesh = plain.commit()
	_bluff()
	_attach(slope,"Banks",bank,true)
	current = current.duplicate() as ShaderMaterial
	current.set_shader_parameter("bridge_z",CROSSING.y)
	current.set_shader_parameter("rail",RAIL)
	current.set_shader_parameter("reference_width",width_at(CROSSING.y)-SHORE_INSET)
	_attach(water,"Current",current,false)
	material_override = material_override.duplicate()
	var field := material_override as ShaderMaterial
	Approach.bind_ground(field)
	field.set_shader_parameter("crossing",CROSSING)
	field.set_shader_parameter("rail",RAIL)
