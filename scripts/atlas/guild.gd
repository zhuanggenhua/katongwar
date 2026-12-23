extends "res://scripts/march_borough.gd"
## 朝广场的行会门楼与北侧后勤立面。室外地坪与内景相差 G.FLOOR。

const G := preload("res://scripts/atlas/guild_plan.gd")
# 入口套件以原型门槛为局部原点，整件平移到总平面的门轴。
const PORTAL_ORIGIN := Vector3(0,.5,-1.6)
const PLASTER := Color("f2dfb8")
const OAK := Color("51332d")
const OAK_LIGHT := Color("9b603d")
const STONE := Color("7d7888")
const MORTAR := Color("564d60")
const PALE_STONE := Color("ada1a9")
const DEEP_TEAL := Color("164756")
const CLAY := Color("bf5934")
const RIDGE_TILE := Color("e38749")
const GOLD_LEAF := Color("efb04e")
const GOLD_DARK := Color("9a5b2e")
const BRASS := Color("ffd279")
const AMBER := Color("ffc57a")
const IVORY_METAL := Color("eff7df")

func _ready() -> void:
	_hall()
	_rear_frame()
	var start:=verts.size()
	_portal()
	for i in range(start,verts.size()):
		verts[i]+=Vector3(G.AXIS,G.FLOOR,G.FRONT)-PORTAL_ORIGIN
	_emit("AdventurersGuild")
	var windows:=preload("res://scripts/atlas/guild_windows.gd").new()
	windows.name="Glazing"
	$AdventurersGuild.add_child(windows)
	windows.build(true,true,true)
	var rear:=preload("res://scripts/atlas/guild_windows.gd").new()
	rear.name="CouncilWindows"
	$AdventurersGuild.add_child(rear)
	rear.council_windows(true)
	rear.upper(true)
	_chimney()
	_emit("Chimney",$AdventurersGuild)
	_steps()
	_emit("Steps")
	var delivery:=preload("res://scripts/atlas/guild_delivery.gd")
	delivery.build(_box,true)
	_emit("DeliveryDoor",$AdventurersGuild)
	delivery.steps(_box)
	_emit("DeliverySteps",$AdventurersGuild)

func _rear_frame() -> void:
	var z:=G.BACK-.084
	var middle:=G.FLOOR+G.RAIL_LEVEL
	var cap:=G.FLOOR+G.EAVES-.26
	_box(Vector3(G.AXIS,middle,z),Vector3(G.WIDTH,.24,.24),OAK)
	for x: float in [G.WEST,G.WEST+G.WIDTH/3.,G.EAST-G.WIDTH/3.,G.EAST]:
		_box(Vector3(x,G.FLOOR+G.EAVES*.5,z),Vector3(.21,G.EAVES,.22),OAK)
		_box(Vector3(x,G.FLOOR+.31,z),Vector3(.37,.62,.32),STONE)
		for s: float in [-1.,1.]:
			if x+s<G.WEST or x+s>G.EAST: continue
			_beam(Vector3(x,middle-.81,z),Vector3(x+s*1.23,middle,z),.16,.18,OAK)
			_beam(Vector3(x,cap-.37,z),Vector3(x+s*.65,cap,z),.128,.18,OAK)
	# 门顶小披檐及分别落在两侧门框的木撑。
	var p:=Vector3(G.DELIVERY_X,G.FLOOR+G.DELIVERY_HEIGHT+.48,G.BACK)
	for i in 4:
		_box(p+Vector3(0,-.067*i,-.26-i*.27),Vector3(2.86,.118,.36),CLAY.darkened(.045*i))
	for s: float in [-1.,1.]:
		var side:=p+Vector3(s*(G.DELIVERY_WIDTH*.5+.09),-.36,-.67)
		_box(side,Vector3(.145,.22,1.13),OAK)
		_box(side+Vector3(0,-.35,.32),Vector3(.149,.57,.19),OAK_LIGHT)

func _chimney() -> void:
	# 烟道在檐口标高接续室内炉罩，砖身穿过后屋坡。
	var center:=G.FLUE.get_center()
	var base:=Vector3(center.x,G.FLOOR+G.EAVES,center.y)
	var w:=G.FLUE.size.x
	var d:=G.FLUE.size.y
	var height:=G.RIDGE+.42-G.EAVES
	_box(base+Vector3.UP*height*.5,Vector3(w-.036,height,d-.036),MORTAR)
	var courses:=ceili(height/.24)
	for row in courses:
		var span:=height/courses
		var joint:=w*(.42 if row%2 else .67)
		var at:=base+Vector3.UP*(row+.5)*span
		_box(at+Vector3.LEFT*(w-joint)*.5,Vector3(joint-.019,span-.018,d),Color("a45640"))
		_box(at+Vector3.RIGHT*joint*.5,Vector3(w-joint-.019,span-.018,d),Color("b6674e"))
	var lip:=base+Vector3.UP*height
	_box(lip-Vector3.UP*.46,Vector3(w+.095,.118,d+.091),STONE)
	_box(lip,Vector3(w+.19,.165,d+.18),PALE_STONE)
	_box(lip+Vector3.UP*.103,Vector3(w+.071,.073,d+.048),MORTAR)
	_box(lip+Vector3.UP*.143,Vector3(w-.25,.011,d-.207),Color("392938"))

func _emit(label: String, parent: Node3D=self) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/march_toon.gdshader")
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	parent.add_child(instance)
	verts.clear()
	norms.clear()
	cols.clear()

func _hall() -> void:
	var center:=Vector3(G.AXIS,0,G.MID)
	var top:=G.FLOOR+G.EAVES
	var rise:=G.RIDGE-G.EAVES
	_footing(center,G.WIDTH,G.DEPTH,G.FLOOR)
	_box(center+Vector3.UP*(G.FLOOR+G.EAVES*.5),Vector3(G.WIDTH,G.EAVES,G.DEPTH),PLASTER)
	for y: float in [G.FLOOR+.19,top-.31,top-.08]:
		_box(center+Vector3.UP*y,Vector3(G.WIDTH+.24,.16,G.DEPTH+.26),OAK)
	var f:=G.FRONT+.08
	for x: float in G.BAYS:
		_box(Vector3(x,G.FLOOR+G.EAVES*.5,f),Vector3(.29,G.EAVES,.23),OAK)
		_box(Vector3(x,.87,f),Vector3(.46,.79,.37),STONE)
		for d: float in [-1,1]:
			if x+d<G.WEST or x+d>G.EAST: continue
			_beam(Vector3(x,top-1.48,f),Vector3(x+d*1.27,top-.28,f),.19,.17,OAK)
	for x: float in [G.WEST,G.EAST]:
		for z: float in G.SIDE_POSTS:
			_box(Vector3(x,G.FLOOR+G.EAVES*.5,z),Vector3(.31,G.EAVES,.26),OAK)
	var first:=verts.size()
	_guild_roof(0,0,top-.14,G.DEPTH*.5+.4,G.WIDTH*.5+.48,rise+.14,CLAY)
	for side: float in [-1.,1.]:
		_gable(0,side*G.WIDTH*.5,top,G.DEPTH*.5,rise,PLASTER)
	for i in range(first,verts.size()):
		verts[i]=center+verts[i].rotated(Vector3.UP,PI/2)
		norms[i]=norms[i].rotated(Vector3.UP,PI/2)
	# 临街山花附着在前坡，到坡面即收口，不穿过屋脊。
	var a:=G.AXIS
	var face:=f+.26
	var base:=top-.53
	_front_gable(a,face,base,3.62,2.71,5.9)
	_crest(Vector2(a,base+1.02),face+.045,1.78,false)
	for side: float in [-1.,1.]:
		_beam(Vector3(a+side*3.45,base-.11,f+.14),Vector3(a+side*3.45,.65,f+.14),.33,.32,OAK)
		_drop_banner(Vector3(a+side*2.57,base-.22,face+.015),.92,2.92)
		for dx: float in [4.13,11.20]:
			var x:=a+side*dx
			_front_gable(x,face-.084,base-.38,.837,1.76,2.74)
			_beam(Vector3(x,base-.39,face-.026),Vector3(x,base+.92,face-.026),.14,.14,OAK)
			var height:=base-.38-G.FLOOR
			_box(Vector3(x,G.FLOOR+height*.5,f+.074),Vector3(.46,height,.39),PLASTER)
			_box(Vector3(x,.86,f+.106),Vector3(.68,.95,.52),PALE_STONE)
		var mid:=a+side*7.53
		_box(Vector3(mid,G.FLOOR+G.RAIL_LEVEL+.09,face-.08),Vector3(6.93,.13,.18),OAK)
		for i in 16:
			var t:=i/16.
			var u:=(i+1)/16.
			var v:=Vector3(mid+6.24*(t-.5),base-.12-.36*sin(t*PI),face+.06)
			var w:=Vector3(mid+6.24*(u-.5),base-.12-.36*sin(u*PI),face+.06)
			_beam(v,w,.121,.09,GOLD_LEAF)
			if i%2==0:
				_tri(v,w,(v+w)*.5+Vector3.DOWN*.37,BRASS)

func _front_gable(x: float, face: float, base: float, half: float, rise: float, run: float) -> void:
	_gable(x,face,base,half,rise,PLASTER)
	_box(Vector3(x,base-.08,face-.15),Vector3(half*2+.2,.23,.45),OAK)
	for side: float in [-1.,1.]:
		var edge:=Vector3(x+side*(half+.07),base,face+.22)
		var ridge:=Vector3(x,base+rise,face+.22)
		var point:=Vector3(x,base+rise,G.FRONT-run)
		var lower:=Vector3(edge.x,base,G.FRONT-.58)
		_roof_face(ridge,edge,lower,point,CLAY)
		_beam(ridge,edge,.23,.25,OAK)
		_beam(ridge+Vector3.UP*.12,edge+Vector3.UP*.12,.12,.32,RIDGE_TILE)
		for i in 1+int(half/.39):
			var t:=float(i)/(1+int(half/.39))
			var v:=ridge.lerp(edge,t)+Vector3.UP*.033
			var w:=point.lerp(lower,t)+Vector3.UP*.033
			_box((v+w)*.5,Vector3(.066,.078,v.distance_to(w)),RIDGE_TILE)

func _steps() -> void:
	var rise:=G.FLOOR/G.RISERS
	for level in G.RISERS:
		var z:=G.STEPS.end.y-level*G.TREAD
		var depth:=z-G.FRONT
		var width:=G.STEPS.size.x-.15*level
		_box(Vector3(G.PORTAL.x,rise*(level+.5),z-depth*.5),
			Vector3(width-.02,rise,depth),PALE_STONE.darkened(.06*(G.RISERS-1-level)))
		_box(Vector3(G.PORTAL.x,rise*(level+1)-.0205,z-.023),
			Vector3(width,.041,.046),PALE_STONE.lightened(.17))

func _portal() -> void:
	var front := PORTAL_ORIGIN.z+.49
	var radius:=G.DOOR_WIDTH*.5
	var crown:=Vector2(0,PORTAL_ORIGIN.y+G.DOOR_SPRING)
	var lintel:=crown.y+G.DOOR_ARC*radius
	var jamb:=radius+.30
	_box(Vector3(0,(lintel+PORTAL_ORIGIN.y)*.5,front-.39),Vector3(G.DOOR_WIDTH+.89,lintel-PORTAL_ORIGIN.y,.55),PLASTER)
	_arch(crown,PORTAL_ORIGIN.y,radius+.105,radius+.25,front+.016,GOLD_DARK)
	_arch(crown,PORTAL_ORIGIN.y,radius,radius+.111,front+.057,BRASS)
	_door_panel(crown,PORTAL_ORIGIN.y,radius,front+.064)
	var plank:=G.DOOR_WIDTH/10.
	for i in 10:
		var wood_x:=(i-4.5)*plank
		var edge:=absf(wood_x)+plank*.5
		var height:=G.DOOR_SPRING+G.DOOR_ARC*sqrt(maxf(0.,radius*radius-edge*edge))
		_box(Vector3(wood_x,PORTAL_ORIGIN.y+height*.5,front+.102),Vector3(plank-.017,height,.075),
			Color("9f663f").lightened(.044*((i*3)%4)))
	for side: float in [-1, 1]:
		var x:=side*jamb
		_box(Vector3(x,.65,-.91),Vector3(.39,.34,.47),STONE)
		_box(Vector3(x,(lintel+.52)*.5,-.91),Vector3(.26,lintel-.52,.33),OAK)
		_box(Vector3(x,lintel-.19,-.90),Vector3(.40,.20,.43),OAK_LIGHT)
		_box(Vector3(x,lintel-.34,-.79),Vector3(.33,.062,.34),GOLD_LEAF)
		_lantern(Vector3(side*(jamb+.19),2.18,-1.0))
		for y: float in [1.18,1.96]:
			_box(Vector3(side*radius*.5,y,-.925),Vector3(radius-.12,.11,.09),OAK)
			_box(Vector3(side*(radius-.15),y,-.87),Vector3(.09,.08,.04),GOLD_LEAF)
		_box(Vector3(side*.14,1.61,-.92),Vector3(.116,.18,.10),BRASS)
	_box(Vector3(0,(lintel+PORTAL_ORIGIN.y)*.5,-.92),Vector3(.035,lintel-PORTAL_ORIGIN.y,.05),OAK)
	# 门冠和屋檐整体随门洞高度升降，拱顶与门楣不相交。
	var first:=verts.size()
	_box(Vector3(0, 3.28, -1.37), Vector3(3.20, .40, 1.17), OAK)
	_box(Vector3(0, 3.42, -.753), Vector3(2.67, .44, .105), GOLD_DARK)
	_box(Vector3(0, 3.42, -.685), Vector3(2.43, .30, .068), DEEP_TEAL)
	for x: float in [-1.04, 1.04]:
		_finial(Vector3(x, 3.29, -.64), .067, .25)
	_sword(Vector2(0, 3.415), -.628, .30, PI / 2, BRASS)
	_guild_roof(0, -1.23, 3.65, 1.83, .68, 1.07, CLAY)
	_gable(0, -.61, 3.65, 1.61, .98, PLASTER)
	_crest(Vector2(0, 4.21), -.55, .51, false)
	for i in range(first,verts.size()):
		verts[i]+=Vector3.UP*(lintel+.17-3.08)
	for side: float in [-1, 1]:
		_drop_banner(Vector3(side * 2.05, 3.0, -1.33), .52, .89)

func _footing(center: Vector3, width: float, depth: float, height: float) -> void:
	_box(center + Vector3.UP * height * .46, Vector3(width, height * .92, depth), MORTAR)
	for course in 2:
		var n := maxi(2, roundi(width / .77) + course)
		var span := width / float(n)
		for i in n:
			var x := -width * .5 + (float(i) + .5) * span
			var tone := STONE.lightened(.027 * ((i * 5 + course * 3) % 5))
			_box(center + Vector3(x, height*(.25+.5*course), depth * .5), Vector3(span -.034, height*.46, .115), tone)
		var sides := maxi(2, roundi(depth / .71) + course)
		var slab := depth / float(sides)
		for i in sides:
			var z := -depth * .5 + (float(i)+.5)*slab
			for side: float in [-1, 1]:
				_box(center + Vector3(side * width * .5, height*(.25+.5*course), z),
					Vector3(.115, height*.46, slab - .034), STONE.lightened(.024 * ((i + course * 3) % 5)))
	_box(center + Vector3.UP * (height - .05), Vector3(width + .14, .12, depth + .13), PALE_STONE)

func _guild_roof(x: float, z: float, y: float, half: float, depth: float, rise: float, tile: Color) -> void:
	var rows := maxi(3, roundi(half / .48))
	var count := maxi(3, roundi(depth * 2.0 / .44))
	var cell := depth * 2.0 / count
	for sign_x: float in [-1, 1]:
		for row in rows:
			var at := float(row) / rows
			var next := float(row + 1) / rows
			var a := Vector3(x + sign_x * at * half, y + rise * (1.0 - at), z)
			var b := Vector3(x + sign_x * next * half, y + rise * (1.0 - next), z)
			_roof_face(a - Vector3.BACK * depth, b - Vector3.BACK * depth,
				b + Vector3.BACK * depth, a + Vector3.BACK * depth, Color("663037"))
			for index in range(count + 1):
				var start := -depth + (float(index) - .5 * (row % 2)) * cell
				var left := maxf(start + .018, -depth)
				var right := minf(start + cell - .018, depth)
				if right <= left:
					continue
				var low := b + Vector3.UP * .080
				var high := a + Vector3.UP * .022
				var tint := tile.lightened(.016 * ((index * 3 + row * 2 + floori(index / 7.)) % 5))
				var lip := low.lerp(high, .13)
				_roof_face(high + Vector3.BACK * left, lip + Vector3.BACK * left,
					lip + Vector3.BACK * right, high + Vector3.BACK * right, tint)
				_roof_face(lip + Vector3.BACK * left, low + Vector3.BACK * left,
					low + Vector3.BACK * right, lip + Vector3.BACK * right, tint.lightened(.09))
			for edge: float in [-1, 1]:
				var outward := Vector3.BACK * depth * edge
				_beam(a + outward + Vector3.UP * .026, b + outward + Vector3.UP * .026, .18, .144, OAK)
				_beam(a + outward + Vector3.UP * .122, b + outward + Vector3.UP * .122, .085, .084, RIDGE_TILE)
		_box(Vector3(x + sign_x * half, y -.035, z), Vector3(.15, .21, depth * 2), OAK)
	_box(Vector3(x, y + rise+.043, z), Vector3(.245, .158, depth * 2 + .09), RIDGE_TILE)
	_box(Vector3(x, y + rise+.125, z), Vector3(.067, .065, depth * 2 + .13), GOLD_DARK)

func _roof_face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	if (b - a).cross(c - a).y > 0.0:
		_quad(a,b,c,d,tint)
	else:
		_quad(d,c,b,a,tint)

func _gable(x: float, z: float, base: float, half: float, rise: float, wall: Color) -> void:
	var left := Vector3(x - half, base, z)
	var right := Vector3(x + half, base, z)
	var peak := Vector3(x, base + rise, z)
	_tri(left, right, peak, wall)
	for point: Vector3 in [left, right]:
		_beam(point, peak, .15, .20, OAK)
	_beam(left, right, .11, .14, OAK)

func _window_panel(center: Vector3, profile: PackedVector2Array, across: Vector3, outward: Vector3, tint: Color) -> void:
	var indices := Geometry2D.triangulate_polygon(profile)
	for i in range(0, indices.size(), 3):
		var a := profile[indices[i]]
		var b := profile[indices[i+1]]
		var c := profile[indices[i+2]]
		var v := center + across*a.x + Vector3.UP*a.y
		var u := center + across*b.x + Vector3.UP*b.y
		var w := center + across*c.x + Vector3.UP*c.y
		if (u-v).cross(w-v).dot(outward) > 0:
			_tri(v,u,w,tint)
		else:
			_tri(v,w,u,tint)

func _arch_shape(center: Vector2, radius: float, floor_y: float, spring: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(center.x-radius,floor_y), Vector2(center.x+radius,floor_y)])
	for segment in 9:
		var angle := PI * float(segment) / 8
		points.append(Vector2(center.x + cos(angle)*radius, spring + sin(angle)*radius*G.DOOR_ARC))
	return points

func _arch(center: Vector2, floor_y: float, inner: float, outer: float, z: float, tint: Color) -> void:
	for segment in 9:
		var a := PI * float(segment) / 9
		var b := PI * float(segment+1) / 9
		var u := Vector2(cos(a),sin(a)*G.DOOR_ARC)
		var v := Vector2(cos(b),sin(b)*G.DOOR_ARC)
		var corners := PackedVector2Array([center+u*inner, center+u*outer, center+v*outer, center+v*inner])
		_front(corners,z,.065,tint.lightened(.045*(segment % 2)))
	for side: float in [-1, 1]:
		_box(Vector3(center.x+side*(inner+outer)*.5, (center.y+floor_y)*.5, z-.04),
			Vector3(outer-inner, center.y-floor_y,.10), tint)

func _door_panel(center: Vector2, floor_y: float, radius: float, z: float) -> void:
	_front(_arch_shape(center,radius,floor_y,center.y), z, .075, OAK)

func _front(profile: PackedVector2Array, z: float, depth: float, tint: Color) -> void:
	_window_panel(Vector3(0,0,z),profile,Vector3.RIGHT,Vector3.BACK,tint)
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i+1)%profile.size()]
		_quad(Vector3(a.x,a.y,z-depth),Vector3(b.x,b.y,z-depth),
			Vector3(b.x,b.y,z),Vector3(a.x,a.y,z),tint.darkened(.26))

func _crest(at: Vector2, z: float, size: float, with_swords: bool) -> void:
	if with_swords:
		_sword(at + Vector2(-.06,.08),z+.043,size*1.68,-.77,IVORY_METAL)
		_sword(at + Vector2(.06,.08),z+.077,size*1.68,.77,IVORY_METAL)
	var outline := PackedVector2Array([Vector2(-.43,.31),Vector2(0,.42),Vector2(.43,.31),Vector2(.40,-.16),
		Vector2(.25,-.38),Vector2(0,-.53),Vector2(-.25,-.38),Vector2(-.40,-.16)])
	var inner := PackedVector2Array()
	for i in outline.size():
		inner.append(at + outline[i]*size*.80)
		outline[i] = at + outline[i]*size
	_front(outline,z+.127,.105,BRASS)
	_front(inner,z+.164,.048,DEEP_TEAL)
	_sword(at + Vector2(0,-.03*size),z+.202,size*.65,0,BRASS)
	for side: float in [-1, 1]:
		_finial(Vector3(at.x+side*size*.26,at.y-size*.16,z+.178), size*.045, size*.16)

func _sword(center: Vector2, z: float, length: float, angle: float, blade: Color) -> void:
	var shape := PackedVector2Array([Vector2(-.068,-.17),Vector2(-.071,.42),Vector2(0,.59),
		Vector2(.071,.42),Vector2(.068,-.17)])
	_emblem_shape(shape,center,z,length,angle,blade)
	var shine := PackedVector2Array([Vector2(0,-.15),Vector2(0,.565),Vector2(.049,.42),Vector2(.049,-.15)])
	_emblem_shape(shine,center,z+.018,length,angle,blade.lightened(.22))
	var grip := PackedVector2Array([Vector2(-.035,-.44),Vector2(.035,-.44),Vector2(.035,-.20),Vector2(-.035,-.20)])
	_emblem_shape(grip,center,z+.015,length,angle,GOLD_DARK)
	var guard := PackedVector2Array([Vector2(-.22,-.15),Vector2(-.17,-.245),Vector2(.17,-.245),
		Vector2(.22,-.15),Vector2(.0,-.187)])
	_emblem_shape(guard,center,z+.028,length,angle,BRASS)
	var pommel := PackedVector2Array([Vector2(-.074,-.43),Vector2(0,-.51),Vector2(.074,-.43),Vector2(0,-.36)])
	_emblem_shape(pommel,center,z+.031,length,angle,BRASS)

func _emblem_shape(profile: PackedVector2Array, center: Vector2, z: float, length: float, angle: float, tint: Color) -> void:
	for i in profile.size():
		profile[i] = center + profile[i].rotated(angle)*length
	_front(profile,z,.027,tint)

func _lantern(at: Vector3) -> void:
	_box(at+Vector3(0,.22,.02),Vector3(.08,.083,.42),OAK)
	_box(at+Vector3(0,.09,.22),Vector3(.25,.071,.24),GOLD_DARK)
	_box(at+Vector3(0,-.08,.22),Vector3(.164,.23,.16),AMBER)
	_box(at+Vector3(0,-.22,.22),Vector3(.24,.07,.24),GOLD_DARK)
	for x: float in [-.092,.092]:
		_box(at+Vector3(x,-.08,.315), Vector3(.026,.24,.028), OAK)

func _drop_banner(at: Vector3, width: float, length: float) -> void:
	_box(at, Vector3(width+.21,.076,.088), GOLD_DARK)
	var x := at.x
	var y := at.y
	var z := at.z+.044
	var tip := PackedVector2Array([Vector2(x-width*.5,y),Vector2(x+width*.5,y),
		Vector2(x+width*.5,y-length*.73),Vector2(x,y-length),Vector2(x-width*.5,y-length*.73)])
	_front(tip,z,.049,GOLD_LEAF)
	var inset := PackedVector2Array([Vector2(x-width*.41,y-.06),Vector2(x+width*.41,y-.06),
		Vector2(x+width*.41,y-length*.72),Vector2(x,y-length*.91),Vector2(x-width*.41,y-length*.72)])
	_front(inset,z+.015,.038,DEEP_TEAL)
	_sword(Vector2(x,y-length*.38),z+.044,length*.49,0,BRASS)

func _beam(start: Vector3, end: Vector3, width: float, thickness: float, tint: Color) -> void:
	var direction := (end-start).normalized()
	var axis := direction.cross(Vector3.BACK).normalized() * (width * .5)
	var front := Vector3.BACK*thickness*.5
	_quad(start-axis+front,start+axis+front,end+axis+front,end-axis+front,tint)
	_quad(end-axis-front,end+axis-front,start+axis-front,start-axis-front,tint.darkened(.15))
	_quad(start-axis-front,start-axis+front,end-axis+front,end-axis-front,tint.darkened(.18))
	_quad(end+axis-front,end+axis+front,start+axis+front,start+axis-front,tint.lightened(.09))

func _octagon(center: Vector3, base: float, top: float, lower: float, upper: float, tint: Color) -> void:
	var corner := PI / 8
	for face in 8:
		var a := float(face)*PI/4-corner
		var b := a + PI/4
		var left := Vector3(sin(a),0,cos(a)) / cos(corner)
		var right := Vector3(sin(b),0,cos(b)) / cos(corner)
		_quad(center+left*lower+Vector3.UP*base,center+right*lower+Vector3.UP*base,
			center+right*upper+Vector3.UP*top,center+left*upper+Vector3.UP*top,tint.lightened(.035*(face%3)))

func _finial(at: Vector3, radius: float, height: float) -> void:
	_octagon(at,0,height*.29,radius*.48,radius,GOLD_DARK)
	_octagon(at,height*.29,height*.56,radius,radius*.87,GOLD_LEAF)
	_octagon(at,height*.56,height,radius*.87,.0,BRASS)
