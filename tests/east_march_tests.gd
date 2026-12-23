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
	# Deck is 3.14 wide. The bastion stairs run from 3.09 to 5.99 on each side.
	for soldier in level.units.get_children():
		var p: Vector3 = soldier.position
		if not is_equal_approx(p.y,4.51):
			continue
		check(absf(p.x)+1.25<1.57,"parapet at "+str(p))
		check(absf(p.z)>level.wall.TOWER_Z+2.82+1.25,"gate tower at "+str(p))
		for z in [26,50,74,98]:
			check(absf(absf(p.z)-z)>5.99+1.25,"bastion stairs at "+str(p))
	# Exercise the actual placement path before MultiMesh upload (also works headless).
	var tex: Texture2D = level.bushes[0]
	for z: float in [level.wall.TOWER_Z,-17,19,26,-50]:
		level._plant(tex,2.26,z,0.85)
		var plants: Array = level._batch.get(tex,[])
		if absf(z)<20:
			check(plants.size()==1,"missing plant at "+str(z))
		for item in plants:
			var t: Transform3D = item[0]
			var edge := 3.85 if absf(z)>=26 else (3.88 if z==level.wall.TOWER_Z else 2.17)
			var radius := Vector2(t.basis.x.x*0.511,t.basis.y.y*0.75).length()
			check(t.origin.x-radius>=edge,"wall foliage at "+str(t.origin))
		level._batch.clear()

# 查实际网格的下沿和净宽，行军脚本自行更新坐标，不能单凭终点证明没有穿墙。
func _check_gate(level) -> void:
	var gate = level.wall
	var troops: Array = level.column
	check(troops.size()==48 and level.FILES==8 and level.RANKS==6,"expected six ranks of eight")
	check(level.INNER_LIMIT+level._depth < -level.WAIT_AT, "rear rank cannot clear gate")
	var gap: float = 2.0*level.units.guard.stats.march_radius/level.Session.Battle.PX
	var pitch: Vector2 = level.units.guard.stats.march_spacing/level.Session.Battle.PX
	var spacing: Vector2 = level.units.guard.stats.march_spacing
	check(minf(spacing.x, spacing.y) >= 2.0 * level.units.guard.stats.march_radius, "intersecting gate formation")
	var outer := 0.0
	for i in troops.size():
		var p: Vector3 = troops[i].position
		outer = maxf(outer,absf(p.z)+gap*.5)
		if i>=8:
			var other: Vector3 = troops[i-8].position
			check(is_equal_approx(p.z,other.z) and is_equal_approx(p.x-other.x,pitch.y),"rank spacing")
		if i%8!=0:
			var prev: Vector3 = troops[i-1].position
			check(is_equal_approx(prev.x,p.x) and is_equal_approx(p.z-prev.z,pitch.x),"file spacing")
	var passage := Rect2(level.INNER_LIMIT-gap*.5,-outer,
			level.OUTER_LIMIT+level._depth-level.INNER_LIMIT+gap,2*outer)
	var width := INF
	for body: MeshInstance3D in [gate.get_node("Ramparts"),level.get_node("Borough/BoroughMesh")]:
		var faces := _nearby(body.mesh.get_faces(),passage)
		for v in faces:
			if v.y<2.1:
				check(false,"low obstacle in formation corridor "+str(v))
				break
		if body.name=="Ramparts":
			for v in body.mesh.get_faces():
				if absf(v.x)<3.0 and v.y<2.1:
					width = minf(width,2.0*absf(v.z))
	var margin := width*.5 - outer
	check(is_equal_approx(width,2.0*gate.HALF_GATE) and margin>=1.0 and margin<=2.0,"gate opening "+str(width))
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
	print("EastMarch: gate=",width," files=8 ranks=6 formation envelope=",2*outer," side clearance=",width*.5-outer)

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

func _floor_at(faces: PackedVector3Array,x: float,z: float) -> float:
	var y := -INF
	var p := Vector3(x,16,z)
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
		for row: float in [-23.9,-19.,-15.1,-9.9,-5.1]:
			var y := _floor_at(plain,x,row)
			var expected := River.CREST_Y if row< -12. else 0.
			check(absf(y-expected)<.02 and absf(ground.surface_y(x,row)-y)<.002,"bluff height "+str(Vector3(x,y,row)))
		for row: float in [-15.5,-7.5]:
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
		for z in range(-36,-30):
			for x in range(29,44):
				if map.get_pixel(int((x-b.x)/b.z*map.get_width()),int((z-b.y)/b.w*map.get_height())).r>.5:
					wooded+=1
		check(wooded>36,"forest floor coverage")
		check(map.get_pixel(int((39.-b.x)/b.z*map.get_width()),int((-8.-b.y)/b.w*map.get_height())).r<.01,"forest on landing")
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
	var clusters := [Rect2(20,-56,33,30),Rect2(20,22,21,25),
		Rect2(70,-56,18,23),Rect2(64,20,23,36)]
	var cover := {}
	var count := 0
	var study := Rect2(8,-56,100,112)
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
	_check_valley(level,_nearby(plain,Rect2(26,-36,70,70)))
	_check_highland(level,_nearby(plain,Rect2(18,-28,36,26)))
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
	var east := Rect2(74,-24,25,44)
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
				for opening: Rect2 in [Rect2(34.4,-56,9.2,12),Rect2(80,36.4,10,9.2),
						Rect2(87,-48,12,96)]:
					check(not opening.grow(radius).has_point(point),"blocked forest exit "+str(p))
				check(point.distance_to(Vector2(39,-44))>=5.2+radius,"north clearing "+str(p))
				check(point.distance_to(Vector2(80,41))>=4.6+radius,"south clearing "+str(p))
				var nearest := Vector2(clampf(p.x,40.,84.),River.CROSSING.y)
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
	_check_projection(level)
	_check_approach(level)
	_check_water(level)
	check(level.units.get_child_count()==67+level.column.size(),"garrison count")
	check(level.get_node("Borough/BoroughMesh").mesh.get_surface_count()==1,"borough geometry")
	check(level.get_node("EastWall/Ramparts").mesh.get_aabb().size.z>=207.9,"wall length")
	var places: Array[Vector3] = []
	for i in 9:
		_press(KEY_1+i)
		var eye := root.get_camera_3d()
		check(eye.is_position_in_frustum(level.target),"ground anchor offscreen")
		check(not places.has(eye.position),"duplicate view")
		places.append(eye.position)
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
			for frame in 2200:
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
