extends SceneTree
## Godot --headless --script res://tests/march_approach_tests.gd -- --no-mcp
## 从成品脚点、器械网格和实例变换验收，保留独立于生成器的战术净空尺寸。
const Scene := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
const Guard := preload("res://scripts/march_garrison.gd")
const Groves := preload("res://scripts/march_groves.gd")
const PX := preload("res://scripts/march_battle.gd").PX
const FRONTS := [Vector2(51.5,-12.8),Vector2(51.5,12.8),Vector2(54.5,-26),Vector2(54.5,26)]
const EPS := .015
var level: March
var errors: Array[String] = []
var reserves: Dictionary[String,Rect2] = {"冲车":Rect2(4,-4.5,60,9)}
var stations: Dictionary[Vector2,String] = {Vector2(45,0):"Ram"}

func _initialize() -> void:
	call_deferred("_run")

func _reserve(label: String, box: Rect2) -> void:
	for other: String in reserves:
		if reserves[other].intersects(box.grow(-EPS)):
			errors.append("%s 与 %s 占地重叠" % [label,other])
	reserves[label] = box

func _plan() -> void:
	for s: float in [-1.,1.]:
		var z := s*38.
		_reserve("梯车%d" % s,Rect2(5,z-4.,57,8))
		_reserve("登墙%d" % s,Rect2(3,z-3.,2,6))
		stations[Vector2(48,z)] = "Ladder"
		for center: Vector2 in [Vector2(72,s*17.8),Vector2(75,s*28.2)]:
			stations[center] = "Trebuchet"
			_reserve(str(center),Rect2(center-Vector2(6,4.5),Vector2(12,9)))
		# 从桥头向两边分流，绕过两排投石机，接上梯车道。
		_reserve("后方车道%d" % s,Rect2(62,z-4.,19,8))
		_reserve("阵后横移%d" % s,Rect2(81,-42. if s<0 else 4.,11,30. if s<0 else 38.))
	_reserve("中央补给",Rect2(64,-4.5,16,8.5))
	_reserve("高地落点",level.terrain.DROP_ZONE)
	for x: float in [88.,121.]:
		_reserve("桥头%d" % x,Rect2(x-8.,-12,16,16))

func _formations() -> bool:
	var radius: float = level.units.raider.stats.march_radius/PX
	var pitch := 31.5/PX
	var slots := {}
	var bounds: Dictionary[Vector2,Rect2] = {}
	for unit: Guard.Soldier in level.units.get_children():
		if not unit.is_in_group("march_attack_formation"):
			continue
		var p := unit.global_position
		var foot := Vector2(p.x,p.z)
		var i := int(absf(p.z)>19.4)*2+int(p.z>0.)
		var front: Vector2 = FRONTS[i]
		var cell := (foot-front)/pitch+Vector2(0,3.5)
		var slot := Vector3i(roundi(cell.x),roundi(cell.y),i)
		if slots.has(slot) or slot.x not in range(6) or slot.y not in range(8) or cell.distance_to(cell.round())>EPS:
			errors.append("阵位重叠或偏移 %s" % p)
		slots[slot] = true
		if not unit.body.is_visible_in_tree() or unit.facing!=-1. or absf(p.y-level.terrain.surface_y(p.x,p.z))>EPS:
			errors.append("士兵朝向、显示或落脚错误 %s" % p)
		var box: Rect2 = bounds.get(front,Rect2(foot,Vector2.ZERO))
		bounds[front] = box.expand(foot)
	for front: Vector2 in bounds:
		var box := bounds[front].grow(radius)
		if not box.size.is_equal_approx(Vector2(6,8)*pitch):
			errors.append("编队实际占地不符 %s" % box)
		_reserve("步兵%s" % front,box)
	if bounds.size()!=4:
		return false
	for i in 2:
		var inner := bounds[FRONTS[i]].grow(radius)
		var outer := bounds[FRONTS[i+2]].grow(radius)
		var gap := maxf(inner.position.y-outer.end.y,outer.position.y-inner.end.y)
		print("同翼净空=",gap," 队宽=",inner.size.y)
	print("进攻阵位=",slots.size())
	return slots.size()==192

func _engines() -> bool:
	var train := level.get_node_or_null("SiegeTrain")
	if not train:
		return false
	var radius: float = level.units.raider.stats.march_radius/PX
	var crew: Array[Vector2] = []
	for unit: Guard.Soldier in level.units.get_children():
		if not unit.is_in_group("march_attack_crew"):
			continue
		var foot := Vector2(unit.global_position.x,unit.global_position.z)
		for other in crew:
			if foot.distance_to(other)<2.*radius-EPS:
				errors.append("机组人员重叠 %s" % foot)
		crew.append(foot)
	if crew.size()!=16:
		return false
	var vacant := stations.duplicate()
	for child: Node in train.get_children():
		var engine := child as MeshInstance3D
		if not engine or not engine.mesh or not engine.is_visible_in_tree():
			return false
		var p := engine.global_position
		var at := Vector2.INF
		for center: Vector2 in vacant:
			if center.distance_to(Vector2(p.x,p.z))<=EPS:
				at = center
				break
		if at==Vector2.INF or not String(engine.name).begins_with(vacant[at]):
			errors.append("机位重复或偏移 %s %s" % [engine.name,p])
			continue
		vacant.erase(at)
		var box := engine.global_transform*engine.mesh.get_aabb()
		var footprint := Rect2(box.position.x,box.position.z,box.size.x,box.size.z)
		var label := str(at) if stations[at]=="Trebuchet" else ("冲车" if at.y==0 else "梯车%d" % signf(at.y))
		var attendants := 0
		for foot in crew:
			if footprint.grow(radius-EPS).has_point(foot):
				errors.append("机组人员进入器械占地 %s %s" % [engine.name,foot])
			if reserves[label].grow(-radius).has_point(foot):
				attendants += 1
		if attendants!=(4 if at.y==0. else 2):
			errors.append("机组越界 %s" % engine.name)
		if stations[at]!="Trebuchet" and (box.size.x>11.+EPS or box.size.z>5.4+EPS):
			errors.append("推进器械过大 %s %s" % [engine.name,footprint.size])
		if not footprint.has_area() or not reserves[label].grow(EPS).encloses(footprint):
			errors.append("器械越界 %s %s" % [engine.name,footprint])
		if absf(box.position.y-level.terrain.surface_y(p.x,p.z))>.09:
			errors.append("器械离地或下陷 %s" % engine.name)
	print("器械=",train.get_child_count()," 空机位=",vacant.keys())
	return vacant.is_empty()

# 按实测宽度把四队的正面延伸至墙前横移带。缓坡可走，断崖不行。
func _approaches() -> bool:
	for front: Vector2 in FRONTS:
		var group := reserves["步兵%s" % front]
		var lane := Rect2(10.,group.position.y,group.position.x-10.,group.size.y)
		_reserve("前进%s" % front,lane)
		for i in ceili(lane.size.x*2):
			for j in ceili(lane.size.y*2)+1:
				var p := (lane.position+Vector2(i,j)*.5).min(lane.end)
				var h := level.terrain.surface_y(p.x,p.y)
				for v: Vector2 in [Vector2(.5,0.),Vector2(0.,.5)]:
					if absf(level.terrain.surface_y(p.x+v.x,p.y+v.y)-h)>.125:
						errors.append("前进带有陡坎 %s" % p)
						return false
	return true

# 逐三角形看车道最靠墙的一截，包含门柱、塔基和扶壁。
func _wall_clearance() -> bool:
	var wall := level.get_node("EastWall/Ramparts") as MeshInstance3D
	var faces := wall.global_transform*wall.mesh.get_faces()
	var lanes: Array[AABB] = []
	for name: String in ["登墙-1","登墙1","梯车-1","梯车1","冲车"]:
		var rect := reserves[name].grow(-EPS)
		lanes.append(AABB(Vector3(rect.position.x,.1,rect.position.y),Vector3(rect.size.x,10.5,rect.size.y)))
	for i in range(0,faces.size(),3):
		var face := AABB(faces[i],Vector3.ZERO).expand(faces[i+1]).expand(faces[i+2])
		if face.end.x<3.:
			continue
		for lane in lanes:
			if lane.intersects(face):
				errors.append("城防突出车道 %s" % face)
				return false
	return true

func _terrain() -> bool:
	for key: String in reserves:
		var area := reserves[key]
		var lo := INF
		var hi := -INF
		for i in ceili(area.size.x*2)+1:
			for j in ceili(area.size.y*2)+1:
				var p := (area.position+Vector2(i,j)*.5).min(area.end)
				var y := level.terrain.surface_y(p.x,p.y)
				lo = minf(lo,y)
				hi = maxf(hi,y)
		if maxf(absf(hi),absf(lo))>(.1 if key.begins_with("桥头") else .03):
			errors.append("%s 地面高差 %.3f 至 %.3f" % [key,lo,hi])
	return level.terrain.CROSSING==Vector2(104,-4)

func _obstacles() -> bool:
	var grove := Groves.new()
	level._seed_plants()
	var count := 0
	var polygons: Dictionary[String,PackedVector2Array] = {}
	for label: String in reserves:
		var box := reserves[label].grow(-EPS)
		polygons[label] = PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),
				box.end,Vector2(box.position.x,box.end.y)])
	for tex: Texture2D in level._batch:
		if tex in level.grasses:
			continue
		var points := PackedVector2Array()
		for v: Vector3 in grove.make(tex).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			points.append(Vector2(v.x,v.z))
		var hull := Geometry2D.convex_hull(points)
		for instance: Array in level._batch[tex]:
			var tr: Transform3D = instance[0]
			var poly := PackedVector2Array()
			for q: Vector2 in hull:
				var v := tr*Vector3(q.x,0,q.y)
				poly.append(Vector2(v.x,v.z))
			count += 1
			for label: String in polygons:
				if not Geometry2D.intersect_polygons(poly,polygons[label]).is_empty():
					errors.append("%s 受阻 %s %s" % [label,tex.resource_path.get_file(),tr.origin])
	level._batch.clear()
	print("净空区域=",reserves.size()," 检查实体=",count)
	return count>0

func _run() -> void:
	level = Scene.instantiate() as March
	root.add_child(level)
	current_scene = level
	level.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	_plan()
	for test: Callable in [_formations,_engines,_terrain,_approaches,_obstacles,_wall_clearance]:
		if test.call()!=true:
			errors.append("%s 未通过" % test.get_method())
	for error: String in errors.slice(0,12):
		printerr(error)
	print("March approach failures=",errors.size())
	quit(0 if errors.is_empty() else 1)
