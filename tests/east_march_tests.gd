extends SceneTree
## Run with --headless --script res://tests/east_march_tests.gd -- --no-mcp
var errors := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func _press(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)

func _check_clearance(level) -> void:
	var wall = level.wall
	var radius: float = level.units.guard.stats.march_radius / level.Session.Battle.PX
	var fronts: PackedVector3Array = wall.get_node("Ramparts").mesh.get_faces()
	var posts: Array[Vector2] = []
	var guards: Array[float] = []
	var platforms := {}
	var archers := 0
	var machine := wall.get_node_or_null("Trebuchet") as MeshInstance3D
	check(machine != null,"missing trebuchet")
	if machine != null:
		check(absf(machine.position.x-wall.BATTERY_X)<.01 and absf(machine.position.z-wall.BATTERY_Z)<.01 and absf(machine.position.y-wall.WALK)<.01,"trebuchet platform center")
	for soldier in level.units.get_children():
		var p: Vector3 = soldier.position
		if not is_equal_approx(p.y,wall.WALK+.01):
			continue
		var at := Vector2(p.x,p.z)
		for other in posts:
			check(at.distance_to(other)>=2.*radius,"overlapping wall posts "+str([other,at]))
		posts.append(at)
		var area := _nearby(fronts,Rect2(at,Vector2.ZERO).grow(radius+.01))
		for i in 17:
			var sample := at if i==0 else at+Vector2.from_angle(i*TAU/16.)*radius
			check(absf(_floor_at(area,sample.x,sample.y)-wall.WALK)<.02,"uneven flank post "+str(sample))
		var lip := Vector2(1.88,p.z)
		if p.x>1.:
			var center := signf(p.z)*(26.+24.*roundf((absf(p.z)-26.)/24.))
			var battery: bool = center==wall.BATTERY_Z
			var origin := Vector2(wall.BATTERY_X if battery else wall.FLANK_X,center)
			var rim: float = wall.BATTERY_R if battery else wall.FLANK_R
			lip = origin+origin.direction_to(at)*(rim-.285)
			check(soldier.name.begins_with("archer") and origin.distance_to(at)+radius<rim-wall.INNER_RIM_WIDTH,"invalid side-platform post "+str(p))
			platforms[center] = platforms.get(center,0)+1
			if machine != null and battery:
				var bounds := machine.get_aabb()
				var local: Vector3 = machine.to_local(soldier.global_position)
				var nearest := Vector2(clampf(local.x,bounds.position.x,bounds.end.x),clampf(local.z,bounds.position.z,bounds.end.z))
				check(Vector2(local.x,local.z).distance_to(nearest)>=radius,"archer overlaps trebuchet "+str(p))
		else:
			check(p.x>0. and p.x+radius<=1.54,"parapet at "+str(p))
			for z: float in [26,50,74,98]:
				var center := signf(p.z)*z
				var battery: bool = center==wall.BATTERY_Z
				var origin := Vector2(wall.BATTERY_X if battery else wall.FLANK_X,center)
				var rim: float = wall.BATTERY_R if battery else wall.FLANK_R
				check(at.distance_to(origin)>rim+radius,"wall post overlaps side tower "+str(p))
			if soldier.name.begins_with("guard"):
				guards.append(p.z)
			else:
				archers += 1
		var ledge: float = _floor_at(fronts,lip.x,lip.y)-wall.WALK
		check(ledge>.25 and ledge<.35,"flank post facing merlon "+str(p))
	for side: float in [-1.,1.]:
		for z: float in [26,50,74,98]:
			check(platforms.get(z*side,0)==(2 if z*side==wall.BATTERY_Z else 3),"side platform archers "+str(z*side))
		for z: float in [19.94,42,66,90]:
			var found := false
			for post in guards:
				found = found or absf(post-z*side)<1.1
			check(found,"missing guard at stair "+str(z*side))
	check(guards.size()==8 and archers==18 and posts.size()==49,"flank count "+str([guards.size(),archers,posts.size()]))
	print("EastMarch: flank posts=",posts.size()," guards=",guards.size()," straight archers=",archers," platform archers=",platforms)
	# Exercise actual placement, including legitimate rejections near the enlarged bases.
	var tex: Texture2D = level.bushes[0]
	var h := .85
	var w: float = h*tex.get_width()/tex.get_height()
	var swept := Vector2(w*.512,h*.8).length()+.05
	var accepted := 0
	var rejected := 0
	for z: float in [wall.TOWER_Z,-wall.TOWER_Z,-17.,19.,26.,-26.,50.,-50.]:
		for x: float in [2.26,7.0]:
			var placed: bool = level._plant(tex,x,z,h)
			var plants: Array = level._batch.get(tex,[])
			check(plants.size()==int(placed),"plant result mismatch at "+str(Vector2(x,z)))
			if placed:
				accepted += 1
				var transform: Transform3D = plants[0][0]
				var p := transform.origin
				for base: Rect2 in wall._bases:
					var near := Vector2(clampf(p.x,base.position.x,base.end.x),clampf(p.z,base.position.y,base.end.y))
					check(Vector2(p.x,p.z).distance_to(near)>=swept-.001,"wall foliage at "+str(p))
			else:
				rejected += 1
			level._batch.clear()
	check(accepted>0 and rejected>0,"foliage probes must cover placement and rejection")

# 查实际网格的下沿和净宽，行军脚本自行更新坐标，不能单凭终点证明没有穿墙。
func _check_gate(level) -> void:
	var gate = level.wall
	var troops: Array = level.column
	check(troops.size()==48 and level.FILES==6 and level.RANKS==8,"expected eight ranks of six")
	check(level.INNER_LIMIT+level._depth < -level.WAIT_AT, "rear rank cannot clear gate")
	var gap: float = 2.0*level.units.guard.stats.march_radius/level.Session.Battle.PX
	var pitch: Vector2 = level.units.guard.stats.march_spacing/level.Session.Battle.PX
	var spacing: Vector2 = level.units.guard.stats.march_spacing
	check(minf(spacing.x, spacing.y) >= 2.0 * level.units.guard.stats.march_radius, "intersecting gate formation")
	var outer := 0.0
	for i in troops.size():
		var p: Vector3 = troops[i].position
		outer = maxf(outer,absf(p.z)+gap*.5)
		if i>=level.FILES:
			var other: Vector3 = troops[i-level.FILES].position
			check(is_equal_approx(p.z,other.z) and is_equal_approx(p.x-other.x,pitch.y),"rank spacing")
		if i%level.FILES!=0:
			var prev: Vector3 = troops[i-1].position
			check(is_equal_approx(prev.x,p.x) and is_equal_approx(p.z-prev.z,pitch.x),"file spacing")
	var passage := Rect2(level.INNER_LIMIT-gap*.5,-outer,
			level.OUTER_LIMIT+level._depth-level.INNER_LIMIT+gap,2*outer)
	var width := INF
	for body: MeshInstance3D in [gate.get_node("Ramparts"),level.get_node("Borough/BoroughMesh")]:
		var faces := _nearby(body.global_transform*body.mesh.get_faces(),passage)
		for v in faces:
			if v.y<2.1:
				check(false,"low obstacle in formation corridor "+str(v))
				break
		if body.name=="Ramparts":
			for v in body.mesh.get_faces():
				if absf(v.x)<3.0 and v.y<2.1:
					width = minf(width,2.0*absf(v.z))
	var margin := width*.5 - outer
	check(is_equal_approx(gate.HALF_GATE,4.95) and is_equal_approx(width,2.0*gate.HALF_GATE),"gate opening "+str(width))
	check(margin>0.0 and absf(margin-.555)<.02,"six-file side clearance "+str(margin))
	check(3.0*pitch.x+gap*.5>gate.HALF_GATE,"seven files should not fit")
	var grille: MeshInstance3D = gate.get_node("Portcullis/OakAndIron")
	var panel := grille.get_aabb()
	check(panel.position.y<=.01 and panel.size.z>=width-.01,"closed gate coverage")
	check(panel.end.y+gate.LIFT<gate.DECK-.26,"raised gate pierces deck")
	for i in 120:
		level._patrol(.05)
		gate._process(.05)
	check(not gate.crossing and is_equal_approx(level.lead,level.WAIT_AT),"closed gate")
	for unit in troops:
		check(unit.poses==level._idle,"walking in place at closed gate")
	print("EastMarch: gate=",width," files=6 ranks=8 formation envelope=",2*outer," side clearance=",width*.5-outer)

func _check_projection(level) -> void:
	var camera: Camera3D = level.lens
	level.visit(3)
	for angle in range(0,360,30):
		level.yaw = angle
		level._camera()
		level.units._process(0.0)
		for soldier in level.units.get_children():
			var foot: Vector3 = soldier.global_position
			if foot.y<=0 or not camera.is_position_in_frustum(foot):
				continue
			var up: Vector3 = soldier.body.global_basis.y
			check(is_equal_approx(up.y,1.0),"unit tipped into parapet")
			var dx := camera.unproject_position(foot+up).x-camera.unproject_position(foot).x
			check(absf(dx)<0.01,"unit leans at edge of screen")

const River := preload("res://scripts/march_river.gd")

# Intersect actual bridge triangles, including the outermost planks and the landings.
func _nearby(faces: PackedVector3Array,area: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for j in range(0,faces.size(),3):
		var a := faces[j]
		var b := faces[j+1]
		var c := faces[j+2]
		if maxf(a.z,maxf(b.z,c.z))<area.position.y or minf(a.z,minf(b.z,c.z))>area.end.y:
			continue
		if maxf(a.x,maxf(b.x,c.x))<area.position.x or minf(a.x,minf(b.x,c.x))>area.end.x:
			continue
		out.append(a)
		out.append(b)
		out.append(c)
	return out

func _floor_at(faces: PackedVector3Array,x: float,z: float,from_y := 16.) -> float:
	var y := -INF
	var p := Vector3(x,from_y,z)
	for j in range(0,faces.size(),3):
		var a := faces[j]
		var b := faces[j+1]
		var c := faces[j+2]
		if x < minf(a.x,minf(b.x,c.x)) or x > maxf(a.x,maxf(b.x,c.x)):
			continue
		if z < minf(a.z,minf(b.z,c.z)) or z > maxf(a.z,maxf(b.z,c.z)):
			continue
		var hit = Geometry3D.ray_intersects_triangle(p,Vector3.DOWN,a,b,c)
		if hit != null:
			y = maxf(y,hit.y)
	return y

# 弓手的站位必须有平地支撑，不能骑在台阶或垛墙上；后方还要能过一名盾卫。
func _check_gate_archers(level,all_faces: PackedVector3Array) -> void:
	var wall = level.wall
	var radius: float = level.units.archer.stats.march_radius/level.Session.Battle.PX
	var posts: Array[Vector2] = []
	var counts := [0,0,0]
	var at_landing := 0
	for unit in level.units.get_children():
		var p: Vector3 = unit.position
		if p.y<wall.WALK or absf(p.z)>21.:
			continue
		if is_equal_approx(p.y,wall.WALK+.01):
			at_landing += 1
			continue
		var at := Vector2(p.x,p.z)
		var floor_y: float = wall.DECK if absf(p.z)<wall.DECK_HALF else wall.TOP
		var zone := 1 if floor_y==wall.DECK else (0 if p.z<0. else 2)
		counts[zone] += 1
		check(unit.name.begins_with("archer") and is_equal_approx(p.y,floor_y+.01),"invalid gate defender "+str(p))
		for other in posts:
			check(at.distance_to(other)>=2.*radius,"overlapping gate archers "+str([at,other]))
		posts.append(at)
		var faces := _nearby(all_faces,Rect2(at,Vector2.ZERO).grow(radius+.01))
		for i in 25:
			var sample := at if i==0 else at+Vector2.from_angle(i*TAU/24.)*radius
			var y := _floor_at(faces,sample.x,sample.y)
			check(absf(y-floor_y)<.02,"uneven archer post "+str([p,sample,y]))
		if zone==1:
			var lip := _floor_at(all_faces,1.98,p.z)-floor_y
			check(lip>.25 and lip<.35,"archer not aligned to an embrasure "+str(p))
	check(at_landing==2,"approach sentries")
	check(counts==[5,6,5],"gate archers by section "+str(counts))
	print("EastMarch: gate archers=",counts," footprint probes=",posts.size()*25)

# Sample the finished surface at both edges and centre of a guard's footprint.
# A ray reports the highest solid surface, including unintended merlons or holes.
func _check_walkway(level) -> void:
	var wall = level.wall
	var all_faces: PackedVector3Array = wall.get_node("Ramparts").mesh.get_faces()
	var radius: float = level.units.guard.stats.march_radius/level.Session.Battle.PX
	_check_gate_archers(level,all_faces)
	# 投石机单独成批，检测枕木和绳索时也要计入它的网格。
	var machine := wall.get_node("Trebuchet") as MeshInstance3D
	all_faces.append_array(machine.transform*machine.mesh.get_faces())
	var samples := 0
	var defenders: Array[Vector2] = []
	for unit in level.units.get_children():
		var foot: Vector3 = unit.position
		if foot.y>=wall.WALK:
			defenders.append(Vector2(foot.x,foot.z))
	var clear: float = radius+level.units.archer.stats.march_radius/level.Session.Battle.PX
	var nearest := INF
	var outer: float = wall.TOWER_Z+wall.CROWN_R
	for side: float in [-1,1]:
		# 每段只检查附近三角形，避免每条射线重复遍历整片墙。
		var spans: Array[PackedVector3Array] = []
		for start in range(0,103,20):
			var lower := float(start if side>0. else -start-20)
			spans.append(_nearby(all_faces,Rect2(-2.25,lower,2.3,20.)))
		for offset: float in [-radius,0.,radius]:
			# 靠内侧单列通过短梯和登墙口，一直走过最外侧圆台。
			var last: float = wall.DECK
			for i in 1030:
				var z := (i+.37)*.1
				var track := offset+lerpf(-.83,-.77,smoothstep(wall.DECK_HALF,outer,z))
				var battery_dz := absf(z*side-wall.BATTERY_Z)
				track -= .54*(1.-smoothstep(1.3,2.24,battery_dz))
				if is_zero_approx(offset):
					var point := Vector2(track,z*side)
					for defender in defenders:
						nearest = minf(nearest,point.distance_to(defender))
				# 侧台从盾卫头顶向下探测，区分架空的抛臂和挡路的底座。
				var y := _floor_at(spans[floori(z/20.)],track,z*side,wall.WALK+2. if battery_dz<wall.BATTERY_R else 16.)
				var flat: bool = (z<wall.REAR_STAIR or (z>wall.DECK_HALF and z<outer) or z>18.91)
				var expected: float = wall.DECK if z<wall.REAR_STAIR else (wall.TOP if z<outer else wall.WALK)
				if absf(y-last)>.222 or (flat and absf(y-expected)>.02):
					check(false,"wall walk interrupted at "+str(Vector3(track,y,side*z))+" previous "+str(last))
					break
				last = y
				samples += 1
			for landing: float in [19.94,42.,66.,90.]:
				var x := -3.96+offset
				var steps := _nearby(all_faces,Rect2(x-.01,minf(landing*side,(landing-12.2)*side),.02,12.2))
				last = 0.
				for i in 122:
					var z := (landing-12.2+(i+.37)*.1)*side
					var y := _floor_at(steps,x,z)
					if y<last-.025 or y>last+.222:
						check(false,"stair obstacle at "+str(Vector3(x,y,z))+" previous "+str(last))
						break
					last = y
					samples += 1
				check(is_equal_approx(last,wall.WALK),"stair landing height")
				var z := (landing+offset)*side
				var turn := _nearby(all_faces,Rect2(-4.0,z-.01,4.,.02))
				for i in 40:
					var y := _floor_at(turn,-3.97+i*.1,z)
					if absf(y-wall.WALK)>.015:
						check(false,"blocked stair turn at "+str(Vector3(-3.97+i*.1,y,z)))
						break
					samples += 1
	check(nearest>=clear,"reinforcement lane blocked by a defender")
	print("EastMarch: rampart surface probes=",samples," nearest defender=",nearest," required=",clear)

func _check_water(level) -> void:
	var ground: River = level.get_node("Ground")
	var stream := ground.get_node("Current") as MeshInstance3D
	var arrays := stream.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var stride := River.COLUMNS+1
	check(vertices.size()==stride*(2*River.SEGMENTS+1),"water grid size")
	check(uv.size()==vertices.size(),"missing flow UV")
	if uv.size()!=vertices.size():
		return
	for i in vertices.size():
		var p := vertices[i]
		if i>=stride and uv[i].y<=uv[i-stride].y:
			check(false,"flow reversed "+str(p))
			break
		if i%stride==0 or i%stride==River.COLUMNS:
			check(is_equal_approx(absf(uv[i].x),1.0),"bank vertex unpinned")
			check(absf(River.clearance(p.x,p.z)+River.SHORE_INSET)<.001,"waterline gap")
	var contacts: Array[Vector4] = level.wall.water_contacts
	var lookup := ground.contact_table(contacts)
	var piles := 0
	for hit in contacts:
		if absf(hit.y-River.CROSSING.y)<River.LANDING:
			piles += 1
		for offset: float in [-.75,0.0,1.5]:
			var row := floori(hit.y+offset)+lookup.get_height()/2
			var count := int(lookup.get_pixel(0,row).r)
			var found := false
			for i in count:
				var record := lookup.get_pixel(i+1,row)
				if record.is_equal_approx(Color(hit.x,hit.y,hit.z,hit.w)):
					found = true
					break
			check(found,"missing foam footprint "+str(hit))
	check(piles==10 and contacts.size()>piles,"bridge piles and stones")
	var water_mat := stream.mesh.surface_get_material(0) as ShaderMaterial
	check(water_mat.get_shader_parameter("contacts") is Texture2D,"contact table binding")
	print("EastMarch: water vertices=",vertices.size()," contacts=",contacts.size()," piles=",piles)

func _check_highland(level,plain: PackedVector3Array) -> void:
	var ground: River = level.terrain
	var slope := 0.
	var span := River.FILE_SPAN+.92*2.
	check(minf(River.CREST.size.x,River.DROP_ZONE.size.x)>span and River.RAMP.size.y>span,"formation width")
	# Sweep the six files and both outer shoulders up the actual mesh.
	for i in range(-1,River.FILES+1):
		var offset := clampf(i,0.,River.FILES-1)*River.SPACING-River.FILE_SPAN*.5
		if i<0 or i==River.FILES:
			offset = signf(offset)*span*.5
		var z := River.RAMP.get_center().y+offset
		var last := ground.surface_y(19.,z)
		for step in range(1,61):
			var x := 19.+step*.25
			var y := ground.surface_y(x,z)
			if step%5==1:
				check(absf(y-_floor_at(plain,x,z))<.002,"ramp mesh mismatch")
			slope = maxf(slope,absf(y-last)*4.)
			check(y>=last-.01,"reversed ramp "+str(Vector2(x,z)))
			last = y
		check(absf(last-River.CREST_Y)<.01,"ramp misses top")
		var x := River.CREST.get_center().x+offset
		for offset_z: float in [-23.9,-19.,-15.1,-9.9,-5.1]:
			var row := River.RIDGE_Z+offset_z
			var y := _floor_at(plain,x,row)
			var expected := River.CREST_Y if offset_z< -12. else 0.
			check(absf(y-expected)<.02 and absf(ground.surface_y(x,row)-y)<.002,"bluff height "+str(Vector3(x,y,row)))
		for row: float in [River.RIDGE_Z-15.5,River.RIDGE_Z-7.5]:
			var p := Vector2(x,row)
			check(level._reserved(x,row,.92) and River.clearance(x,row)>1.,"formation space "+str(p))
	check(slope<.51,"ramp too steep "+str(slope))
	var rock := ground.get_node("Outcrop") as MeshInstance3D
	for v in rock.mesh.get_faces():
		check(v.z<River.DROP_ZONE.position.y,"rock in landing")
		check(not River.CREST.has_point(Vector2(v.x,v.z)) or v.y<ground.surface_y(v.x,v.z),"rock in crest")
	var field := ground.material_override as ShaderMaterial
	var cover := field.get_shader_parameter("canopy") as Texture2D
	check(cover!=null,"missing canopy map")
	var map := cover.get_image()
	if map!=null:
		var b: Vector4 = field.get_shader_parameter("shade_bounds")
		var wooded := 0
		for z in range(-69,-63):
			for x in range(29,44):
				if map.get_pixel(int((x-b.x)/b.z*map.get_width()),int((z-b.y)/b.w*map.get_height())).r>.5:
					wooded+=1
		check(wooded>36,"forest floor coverage")
		check(map.get_pixel(int((39.-b.x)/b.z*map.get_width()),int((River.DROP_ZONE.get_center().y-b.y)/b.w*map.get_height())).r<.01,"forest on landing")
	print("EastMarch: climb probes=480 max slope=",slope," deck/landing probes=40")

func _check_valley(level,plain: PackedVector3Array) -> void:
	var ground: River = level.terrain
	# Independent mesh probes on both sides of the diagonal and at the narrow shelves.
	var raised := 0
	var low := 0
	var count := 0
	for z: float in [-32.71,-18.13,8.38,15.14,28.32]:
		for side: float in [-1.,1.]:
			for d: float in [.25,1.32,4.82,9.38,13.75]:
				var x := River.center(z)+side*(River.width_at(z)+d)
				var y := _floor_at(plain,x,z)
				check(absf(ground.surface_y(x,z)-y)<.002,"slope sampling "+str(Vector3(x,y,z)))
				if y>1.:
					raised+=1
				if y<-.15:
					low+=1
				count+=1
	check(raised>0 and low>0,"missing relief or shallows")
	for unit in level.units.get_children():
		var p: Vector3 = unit.position
		if p.y==0.0:
			check(absf(ground.surface_y(p.x,p.z))<.01,"uneven deployment area "+str(p))
	var field := ground.material_override as ShaderMaterial
	check(field.get_shader_parameter("footprints") is Texture2D,"missing ground shade")
	print("EastMarch: slope probes=",count," high=",raised," low=",low)

const Woodland := preload("res://scripts/march_woodland.gd")

func _check_woodland(level) -> void:
	var mask := Woodland.new()
	var grove := preload("res://scripts/march_groves.gd").new()
	var census := [0,0,0,0]
	var clusters := [Rect2(20,-74,33,14),Rect2(20,43,21,20),
		Rect2(112,-56,18,23),Rect2(106,20,23,36)]
	var cover := {}
	var count := 0
	var study := Rect2(8,-65,142,130)
	var roots: Array[Vector2] = []
	for tex in level.trees:
		# Rasterize the union of projected mesh hulls on a one-metre grid.
		var shape := PackedVector2Array()
		for v: Vector3 in grove.make(tex).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			shape.append(Vector2(v.x,v.z))
		var hull := Geometry2D.convex_hull(shape)
		for item: Array in level._batch.get(tex,[]):
			var t: Transform3D = item[0]
			var p := Vector2(t.origin.x,t.origin.z)
			if not Woodland.REGION.has_point(p):
				continue
			check(mask.depth(p)>0.,"unplanned tree "+str(p))
			for prior in roots:
				if prior.distance_squared_to(p)<3.239:
					check(false,"overlapping trunks "+str(p))
			roots.append(p)
			for i in clusters.size():
				if clusters[i].has_point(p):
					census[i]+=1
			if study.has_point(p):
				count+=1
			var poly := PackedVector2Array()
			var box := Rect2(p,Vector2.ZERO)
			for q in hull:
				var vertex := t*Vector3(q.x,0,q.y)
				var point := Vector2(vertex.x,vertex.z)
				box = box.expand(point)
				poly.append(point)
			for x in range(floori(box.position.x),ceili(box.end.x)):
				for z in range(floori(box.position.y),ceili(box.end.y)):
					var sample := Vector2(x+.5,z+.5)
					if study.has_point(sample) and Geometry2D.is_point_in_polygon(sample,poly):
						cover[sample] = true
	for n in census:
		check(n>=10,"lost a major forest belt "+str(census))
	print("EastMarch: woodland roots=",count," belt census=",census,
		" projected hulls (1m grid)=",cover.size(),"/",study.get_area())

func _check_approach(level) -> void:
	var crossing := River.CROSSING
	var bridge := level.get_node("EastWall/RiverBridge") as MeshInstance3D
	var ground := level.get_node("Ground") as MeshInstance3D
	var stream := ground.get_node("Current") as MeshInstance3D
	var deck := bridge.mesh.get_faces()
	var plain := ground.mesh.get_faces()
	_check_valley(level,_nearby(plain,Rect2(26,-36,112,70)))
	_check_highland(level,_nearby(plain,Rect2(18,River.RIDGE_Z-28,36,26)))
	plain = _nearby(plain,Rect2(crossing-Vector2(10.,8.),Vector2(20.,16.)))
	check(_floor_at(plain,crossing.x,crossing.y)==-INF,"terrain covers water")
	check(is_equal_approx(_floor_at(stream.mesh.get_faces(),crossing.x,crossing.y+.1),River.WATER_Y),"stream height")
	var shoulder := (River.FILES-1)*River.SPACING*.5+.92
	check(River.RAIL-River.POST_RADIUS>shoulder,"six files cannot pass between bridge lamps")
	var lanes: Array[float] = [-shoulder,0.,shoulder]
	for file in River.FILES:
		lanes.append(file*River.SPACING-River.FILE_SPAN*.5)
	for lane: float in lanes:
		for i in range(-15,16):
			var x := crossing.x+i*.5+.03
			var z := River.road_z(x)+lane
			var y := maxf(_floor_at(deck,x,z),_floor_at(plain,x,z))
			check(y>=-.1 and y<=.06,"bridge step or hole "+str(Vector3(x,y,z)))
	var solid_models := {}
	var rooted := 0
	var total := 0
	var uploaded := 0
	var field := Rect2(8,-26,42,48)
	var east := Rect2(115,-23,24,43)
	for node in level.get_node("Woodland").get_children():
		if not node is MultiMeshInstance3D:
			continue
		var batch: MultiMesh = node.multimesh
		if not batch.mesh is ArrayMesh:
			continue
		solid_models[batch.mesh] = true
		uploaded += batch.instance_count
	# The dummy renderer returns identity for every MultiMesh transform.
	# Check the exact seeded placement list before upload and compare total counts.
	level._seed_plants()
	_check_woodland(level)
	for tex: Texture2D in level._batch:
		for item: Array in level._batch[tex]:
			var t: Transform3D = item[0]
			var p := t.origin
			var y: float = level.terrain.surface_y(p.x,p.z)
			if tex in level.grasses:
				var offset: float = t.basis.y.length()*level._feet[tex]
				check(absf(p.y-offset-y)<.001,"misplaced grass "+str(p))
				continue
			total += 1
			if absf(y)>.25:
				rooted+=1
			var depth: float = level.root_depth(tex,y,t.basis.get_scale())
			check(absf(p.y+depth-y)<.001,"floating solid foliage "+str(p))
			if p.x>0.:
				var scale_3d := t.basis.get_scale()
				var radius := maxf(scale_3d.x,scale_3d.z)*.53
				var point := Vector2(p.x,p.z)
				check(not field.grow(radius).has_point(point) and not east.grow(radius).has_point(point),"blocked field "+str(p))
				check(not Rect2(8,-56,12,112).grow(radius).has_point(point),"blocked flank "+str(p))
				for opening: Rect2 in [Rect2(34,-58,10,18),Rect2(122,37,12,10),
						Rect2(128,-44,12,88)]:
					check(not opening.grow(radius).has_point(point),"blocked forest exit "+str(p))
				check(point.distance_to(Vector2(39,-55))>=6.+radius,"north clearing "+str(p))
				check(point.distance_to(Vector2(122,42))>=6.+radius,"south clearing "+str(p))
				var nearest := Vector2(clampf(p.x,82.,126.),River.CROSSING.y)
				check(point.distance_to(nearest)>radius+shoulder,"blocked crossing "+str(p))
			check(River.clearance(p.x,p.z)>.3,"riverbank "+str(p))
			if p.x>9.0:
				check(absf(p.z-River.road_z(p.x))>3.0,"blocked main road "+str(p))
	level._batch.clear()
	check(rooted>100,"missing hillside plants")
	check(total==uploaded and total>0,"seeded foliage count vs instances")
	check(solid_models.size()==10,"3D tree, shrub and stone variants")
	for model: ArrayMesh in solid_models:
		check(is_zero_approx(model.get_aabb().position.y),"mesh origin")
	print("EastMarch: solid variants=",solid_models.size()," instances=",total," bridge probes=",lanes.size()*31)

func _run() -> void:
	var level = load("res://scenes/east_march.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	await process_frame
	var gate = level.wall
	_check_clearance(level)
	_check_walkway(level)
	_check_projection(level)
	_check_approach(level)
	_check_water(level)
	check(level.units.get_child_count()==71+level.column.size()+4*48+16,"garrison count")
	check(level.get_node("Borough/BoroughMesh").mesh.get_surface_count()==1,"borough geometry")
	check(level.get_node("EastWall/Ramparts").mesh.get_aabb().size.z>=207.9,"wall length")
	var places: Array[Vector3] = []
	for i in 9:
		_press(KEY_1+i)
		var eye := root.get_camera_3d()
		check(eye.is_position_in_frustum(level.target),"ground anchor offscreen")
		check(not places.has(eye.position),"duplicate view")
		places.append(eye.position)
	for at: Vector3 in [Vector3.ZERO,Vector3(111,0,-4),Vector3(11,0,38),Vector3(11,0,-38)]:
		check(level.lens.is_position_in_frustum(at),"overview missed "+str(at))
	for model: MeshInstance3D in level.get_node("SiegeTrain").get_children():
		var bounds := model.global_transform*model.mesh.get_aabb()
		for corner in 8:
			check(level.lens.is_position_in_frustum(bounds.get_endpoint(corner)),"overview missed "+model.name)
	_press(KEY_0)
	check(level.target.x==River.CREST.get_center().x and level.target.z==River.CREST.end.y,"bluff camera")
	for area: Rect2 in [River.CREST,River.DROP_ZONE]:
		var p := area.get_center()
		check(level.lens.is_position_in_frustum(Vector3(p.x,level.terrain.surface_y(p.x,p.y),p.y)),"bluff out of frame")
	_press(KEY_HOME)
	check(root.get_camera_3d().position.is_equal_approx(places[0]),"Home")
	_check_gate(level)
	# Close during transit in both directions. The full column has to clear the door.
	for step in [0.01,0.033,0.05]:
		for back in [false,true]:
			var passed := false
			var travel: float = 2.*(level.OUTER_LIMIT-level.INNER_LIMIT)/level.PATROL_SPEED
			for frame in ceili((travel+5.)/step):
				if frame==20:
					_press(KEY_G)
				level._patrol(step)
				gate._process(step)
				if gate.crossing and not passed:
					_press(KEY_G)
					passed = true
				var moving_panel: Node3D = gate.get_node("Portcullis")
				if gate.crossing and (gate._hinge<1.0 or moving_panel.position.y<2.1):
					errors.append("door hit a guard")
					break
				if passed and gate._hinge==0.0:
					break
			check(passed and not gate.open and gate._hinge==0.0,"gate not closed")
			for unit in level.column:
				check(unit.position.x>3.9 if back else unit.position.x< -3.9,"wrong side")
				check(is_equal_approx(unit.position.z,unit.start.z),"file changed during crossing")
	print("EastMarch: presets=",places.size()," patrol crossings=6 failures=",errors)
	quit(0 if errors.is_empty() else 1)
